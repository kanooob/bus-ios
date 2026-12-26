import Foundation

final class IdelisSiriService {
    static let shared = IdelisSiriService()
    static let defaultEndpoint = "https://api.idelis.fr/siri.svc"
    static let defaultRequestorRef = "IDELIS_MOBILE_CLIENT"

    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 6
            config.timeoutIntervalForResource = 10
            self.session = URLSession(configuration: config)
        }
    }

    var effectiveEndpoint: String {
        let custom = PreferencesManager.shared.siriSoapUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? Self.defaultEndpoint : custom
    }

    func buildStopMonitoringEnvelope(stopId: String, requestorRef: String = defaultRequestorRef) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "Europe/Paris")
        let timestamp = formatter.string(from: Date())

        return """
        <?xml version="1.0" encoding="utf-8"?>
        <soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:siri="http://www.siri.org.uk/siri">
            <soapenv:Header/>
            <soapenv:Body>
                <siri:GetStopMonitoring>
                    <siri:ServiceRequestContext>
                        <siri:CheckStatus>true</siri:CheckStatus>
                    </siri:ServiceRequestContext>
                    <siri:RequestTimestamp>\(timestamp)</siri:RequestTimestamp>
                    <siri:RequestorRef>\(requestorRef)</siri:RequestorRef>
                    <siri:MonitoringRef>\(stopId)</siri:MonitoringRef>
                </siri:GetStopMonitoring>
            </soapenv:Body>
        </soapenv:Envelope>
        """
    }

    func getStopMonitoring(stopId: String, requestorRef: String = defaultRequestorRef) async throws -> [SiriMonitoredStopVisit] {
        guard let url = URL(string: effectiveEndpoint) else { throw IdelisNetworkError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("\"GetStopMonitoring\"", forHTTPHeaderField: "SOAPAction")
        request.setValue("text/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = buildStopMonitoringEnvelope(stopId: stopId, requestorRef: requestorRef).data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw IdelisNetworkError.httpError(http.statusCode)
        }
        guard !data.isEmpty else { throw IdelisNetworkError.emptyResponse }

        let parser = SiriStopMonitoringXMLParser()
        return parser.parse(data: data)
    }
}

private final class SiriStopMonitoringXMLParser: NSObject, XMLParserDelegate {
    private var visits: [SiriMonitoredStopVisit] = []
    private var inVisit = false
    private var currentElement = ""
    private var currentText = ""

    private var lineRef = ""
    private var publishedLineName = ""
    private var destinationName = ""
    private var aimedDepartureTime = ""
    private var expectedDepartureTime = ""
    private var departureStatus = ""
    private var stopPointRef: String?
    private var vehicleRef: String?

    func parse(data: Data) -> [SiriMonitoredStopVisit] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return visits
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let localName = elementName.split(separator: ":").last.map(String.init) ?? elementName
        currentElement = localName
        currentText = ""

        if localName == "MonitoredStopVisit" {
            inVisit = true
            lineRef = ""
            publishedLineName = ""
            destinationName = ""
            aimedDepartureTime = ""
            expectedDepartureTime = ""
            departureStatus = "onTime"
            stopPointRef = nil
            vehicleRef = nil
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let localName = elementName.split(separator: ":").last.map(String.init) ?? elementName
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if inVisit {
            switch localName {
            case "LineRef": lineRef = trimmed
            case "PublishedLineName": publishedLineName = trimmed
            case "DestinationName": destinationName = trimmed
            case "AimedDepartureTime": aimedDepartureTime = trimmed
            case "ExpectedDepartureTime": expectedDepartureTime = trimmed
            case "DepartureStatus": departureStatus = trimmed
            case "StopPointRef": stopPointRef = trimmed
            case "VehicleRef": vehicleRef = trimmed
            case "MonitoredStopVisit":
                visits.append(SiriMonitoredStopVisit(
                    lineRef: lineRef,
                    publishedLineName: publishedLineName.isEmpty ? lineRef : publishedLineName,
                    destinationName: destinationName,
                    aimedDepartureTime: aimedDepartureTime,
                    expectedDepartureTime: expectedDepartureTime.isEmpty ? aimedDepartureTime : expectedDepartureTime,
                    departureStatus: departureStatus,
                    stopPointRef: stopPointRef,
                    vehicleRef: vehicleRef
                ))
                inVisit = false
            default: break
            }
        }
    }
}
