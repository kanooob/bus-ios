import Foundation

final class IdelisExploreService {
    static let shared = IdelisExploreService()

    static let baseExploreUrl = "https://data.idelis.fr/api/explore/v2.1/catalog/datasets"
    static let urlExportsRoutes = "\(baseExploreUrl)/lignes-du-reseau-idelis-gtfs/exports/json"
    static let urlExportsStops = "\(baseExploreUrl)/liste-des-arrets-par-ligne-et-par-sens-du-reseau-idelis/exports/json"
    static let urlExportsIcons = "\(baseExploreUrl)/liste-des-icones-des-lignes/exports/json/?lang=fr&timezone=Europe%2FParis"
    static let urlPrExport = "\(baseExploreUrl)/liste-des-pr/exports/json"
    static let urlIdeCycleExport = "\(baseExploreUrl)/stations-velo-en-libre-service-idecycle/exports/json"
    static let urlFleetExport = "\(baseExploreUrl)/liste-des-vehicules-du-parc-idelis/exports/json"

    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 45
            self.session = URLSession(configuration: config)
        }
    }

    private func fetchJsonArray(urlString: String) async throws -> [[String: Any]] {
        guard let url = URL(string: urlString) else { throw IdelisNetworkError.invalidURL }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "4.2.2"
        request.setValue("MonFebus-iOS/\(appVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw IdelisNetworkError.httpError(http.statusCode)
        }

        let json = try JSONSerialization.jsonObject(with: data, options: [])
        if let arr = json as? [[String: Any]] {
            return arr
        }
        if let dict = json as? [String: Any], let results = dict["results"] as? [[String: Any]] {
            return results
        }
        return []
    }

    private func optString(_ dict: [String: Any], _ key: String) -> String? {
        guard let raw = dict[key], !(raw is NSNull) else { return nil }
        let str = "\(raw)".trimmingCharacters(in: .whitespacesAndNewlines)
        return (str.isEmpty || str.lowercased() == "null") ? nil : str
    }

    private func extractLatLon(_ obj: [String: Any]) -> (Double, Double) {
        var lat = (obj["latitude"] as? NSNumber)?.doubleValue
        var lon = (obj["longitude"] as? NSNumber)?.doubleValue

        if lat == nil || lon == nil {
            if let geo = obj["geo_point_2d"] as? [String: Any] {
                lat = lat ?? (geo["lat"] as? NSNumber)?.doubleValue
                lon = lon ?? (geo["lon"] as? NSNumber)?.doubleValue
            } else if let geoArr = obj["geo_point_2d"] as? [NSNumber], geoArr.count >= 2 {
                lat = lat ?? geoArr[0].doubleValue
                lon = lon ?? geoArr[1].doubleValue
            }
        }

        if lat == nil || lon == nil,
           let geom = obj["geometry"] as? [String: Any],
           let coords = geom["coordinates"] as? [NSNumber], coords.count >= 2 {
            lon = lon ?? coords[0].doubleValue
            lat = lat ?? coords[1].doubleValue
        }

        let vLat = lat.flatMap { (-90.0...90.0).contains($0) ? $0 : nil } ?? 0.0
        let vLon = lon.flatMap { (-180.0...180.0).contains($0) ? $0 : nil } ?? 0.0
        return (vLat != 0 && vLon != 0) ? (vLat, vLon) : (0.0, 0.0)
    }

    func downloadOfficialRoutesGtfs() async throws -> [OfficialRouteGtfs] {
        let items = try await fetchJsonArray(urlString: Self.urlExportsRoutes)
        return items.compactMap { obj in
            guard let lineCode = optString(obj, "ndeg_de_ligne")
                ?? optString(obj, "ligne")
                ?? optString(obj, "route_short_name") else { return nil }
            let color = optString(obj, "couleur_hexa")
                ?? optString(obj, "couleur_de_ligne")
                ?? IdelisDefaults.lineColorHex(for: lineCode)
            let sens = (obj["sens"] as? NSNumber)?.intValue ?? 1
            return OfficialRouteGtfs(
                lineCode: lineCode,
                descriptif: optString(obj, "descriptif") ?? "Ligne \(lineCode)",
                descriptifParSens: optString(obj, "descriptif_par_sens"),
                terminus1: optString(obj, "terminus_1"),
                terminus2: optString(obj, "terminus_2"),
                colorHex: color,
                sens: sens
            )
        }
    }

    func downloadStopsByLineAndDirection() async throws -> [StopServing] {
        let items = try await fetchJsonArray(urlString: Self.urlExportsStops)
        return items.compactMap { obj in
            guard let stopName = optString(obj, "libelle")
                ?? optString(obj, "nom")
                ?? optString(obj, "nom_arret"),
                  let lineRef = optString(obj, "ligne")
                ?? optString(obj, "ndeg_de_ligne")
                ?? optString(obj, "numero_ligne")
                ?? optString(obj, "line") else { return nil }
            let direction = optString(obj, "direction") ?? optString(obj, "destination") ?? ""
            let pole = optString(obj, "pole") ?? optString(obj, "nom_pole")
            let commune = optString(obj, "communes")
                ?? optString(obj, "commune")
                ?? optString(obj, "code_commune")
                ?? optString(obj, "ville")
            let timeo = (obj["timeo"] as? NSNumber)?.intValue ?? 0
            let sens = (obj["sens"] as? NSNumber)?.intValue ?? 1
            let (lat, lon) = extractLatLon(obj)
            return StopServing(
                timeo: timeo,
                stopName: stopName,
                pole: pole,
                lineRef: lineRef,
                direction: direction,
                sens: sens,
                commune: commune,
                lat: lat,
                lon: lon
            )
        }
    }

    func downloadLineIcons() async throws -> [String: String] {
        let items = try await fetchJsonArray(urlString: Self.urlExportsIcons)
        var map: [String: String] = [:]
        for obj in items {
            let rawLineCode = (optString(obj, "ligne")
                ?? optString(obj, "ndeg_de_ligne")
                ?? optString(obj, "nom_ligne")
                ?? optString(obj, "code_ligne")) ?? ""

            var rawUrl: String?
            if let fileObj = obj["fichier_png"] as? [String: Any] {
                rawUrl = optString(fileObj, "url")
            }
            if rawUrl == nil {
                rawUrl = optString(obj, "url")
                    ?? optString(obj, "icone_url")
                    ?? optString(obj, "picto_url")
            }
            if rawUrl == nil, let icone = obj["icone"] as? [String: Any] {
                rawUrl = optString(icone, "url")
            }

            let iconUrl: String? = {
                guard let u = rawUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !u.isEmpty else { return nil }
                let lower = u.lowercased()
                if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return u }
                if u.hasPrefix("//") { return "https:\(u)" }
                if u.hasPrefix("/") { return "https://data.idelis.fr\(u)" }
                return nil
            }()

            guard !rawLineCode.isEmpty, let iconUrl else { continue }
            let upperRaw = rawLineCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let cleanCode = upperRaw
                .replacingOccurrences(of: "LIGNE ", with: "")
                .replacingOccurrences(of: "CHRONOBUS ", with: "")
                .replacingOccurrences(of: "TEMPORIS ", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            map[upperRaw] = iconUrl
            if !cleanCode.isEmpty {
                map[cleanCode] = iconUrl
                if cleanCode.allSatisfy({ $0.isNumber }) {
                    let strippedZeros = cleanCode.drop(while: { $0 == "0" })
                    let normalizedNum = strippedZeros.isEmpty ? "0" : String(strippedZeros)
                    if normalizedNum != cleanCode && map[normalizedNum] == nil {
                        map[normalizedNum] = iconUrl
                    }
                }
                switch cleanCode {
                case "FÉBUS", "FEBUS":
                    if map["F"] == nil { map["F"] = iconUrl }
                case "F":
                    if map["FÉBUS"] == nil { map["FÉBUS"] = iconUrl }
                    if map["FEBUS"] == nil { map["FEBUS"] = iconUrl }
                case "COX", "COXITIS":
                    if map["COXI"] == nil { map["COXI"] = iconUrl }
                case "COXI":
                    if map["COX"] == nil { map["COX"] = iconUrl }
                    if map["COXITIS"] == nil { map["COXITIS"] = iconUrl }
                default:
                    break
                }
            }
        }

        // Forcer l'icône officielle Coxitis pour tous ses alias (parité Android)
        map["COXI"] = IdelisDefaults.coxiOfficialIconUrl
        map["COX"] = IdelisDefaults.coxiOfficialIconUrl
        map["COXITIS"] = IdelisDefaults.coxiOfficialIconUrl
        return map
    }

    func downloadParkAndRides() async throws -> [ParkAndRide] {
        let items = try await fetchJsonArray(urlString: Self.urlPrExport)
        return items.enumerated().compactMap { idx, obj in
            let name = optString(obj, "nom") ?? optString(obj, "libelle") ?? optString(obj, "nom_pr") ?? "Parking Relais \(idx + 1)"
            let commune = optString(obj, "communes")
                ?? optString(obj, "commune")
                ?? optString(obj, "code_commune")
                ?? optString(obj, "ville") ?? "Pau"
            let capacity = (obj["capacite"] as? NSNumber)?.intValue
                ?? (obj["nb_places"] as? NSNumber)?.intValue
                ?? (obj["places"] as? NSNumber)?.intValue ?? 0
            let linesRaw = optString(obj, "lignes") ?? optString(obj, "correspondances") ?? ""
            let lines = linesRaw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            return ParkAndRide(
                id: optString(obj, "id") ?? "pr_\(idx)",
                name: name,
                commune: commune,
                capacity: capacity,
                connectedLines: lines,
                address: optString(obj, "adresse"),
                isFreeWithTicket: true
            )
        }
    }

    func downloadIdeCycleStations() async throws -> [IdeCycleStation] {
        let items = try await fetchJsonArray(urlString: Self.urlIdeCycleExport)
        return items.enumerated().compactMap { idx, obj in
            let name = optString(obj, "nom") ?? optString(obj, "station") ?? optString(obj, "libelle") ?? "Station \(idx + 1)"
            let commune = optString(obj, "communes")
                ?? optString(obj, "commune")
                ?? optString(obj, "code_commune")
                ?? optString(obj, "ville") ?? "Pau"
            let total = (obj["nb_places"] as? NSNumber)?.intValue ?? (obj["capacite"] as? NSNumber)?.intValue ?? 0
            let bikes = (obj["velos_disponibles"] as? NSNumber)?.intValue ?? (obj["nb_velos"] as? NSNumber)?.intValue ?? 0
            let docks = (obj["places_disponibles"] as? NSNumber)?.intValue ?? max(0, total - bikes)
            return IdeCycleStation(
                id: optString(obj, "id") ?? "idecycle_\(idx)",
                name: name,
                commune: commune,
                totalCapacity: total,
                availableBikes: bikes,
                availableDocks: docks,
                address: optString(obj, "adresse")
            )
        }
    }

    func downloadFleetVehicles() async throws -> [BusVehicle] {
        let items = try await fetchJsonArray(urlString: Self.urlFleetExport)
        return items.enumerated().compactMap { idx, obj in
            let vehicleId = optString(obj, "numero_parc") ?? optString(obj, "id") ?? optString(obj, "immatriculation") ?? "BUS-\(idx + 1)"
            let model = optString(obj, "modele") ?? optString(obj, "marque") ?? "Bus Idelis"
            let energy = optString(obj, "energie") ?? optString(obj, "motorisation") ?? "Standard"
            let lineRef = optString(obj, "ligne") ?? ""
            return BusVehicle(
                vehicleId: vehicleId,
                lineRef: lineRef,
                lineName: lineRef.isEmpty ? "Parc Idelis" : IdelisDisplayFormatter.formatLineLabel(lineRef),
                destination: optString(obj, "affectation") ?? "Réseau Idelis",
                modelType: model,
                energyType: energy
            )
        }
    }
}
