# Mon Fébus — Version iOS

Portage iOS (SwiftUI + WidgetKit, iOS 17+) de l'application Android [kanooob/bus](https://github.com/kanooob/bus) pour le réseau de transport **Idelis** (Pau Béarn Pyrénées).

## Fonctionnalités portées

- **Prochains passages en temps réel** : requêtes directes vers `https://www.idelis.fr/?type=777` (`stop_monitoring` via `SwiftSoup`) avec fallback automatique vers l'API SOAP SIRI (`https://api.idelis.fr/siri.svc`).
- **Recherche d'arrêts & géolocalisation** : autocomplétion en direct `idelis.fr`, favoris, historiques récents et détection de l'arrêt le plus proche via `CoreLocation`.
- **Détail d'itinéraire** : liste ordonnée des arrêts par ligne et direction, avec mise en évidence de l'arrêt actuel et changement de sens.
- **Info trafic & notifications** : perturbations en direct (`requete=infostrafic`), badges par ligne, liens vers les plans/déviations et notifications locales (`UserNotifications`) avec le son `gong_pi_ton_bus.mp3`.
- **Mobilité & Parc** : stations vélos IdeCycle, parkings relais (P+R) et véhicules du parc Idelis via l'API OpenDataSoft Explore v2.1 (`data.idelis.fr`).
- **Widget écran d'accueil (WidgetKit)** : tailles Small, Medium et Large avec boutons interactifs d'actualisation et de rotation des arrêts favoris (`AppIntents`).
- **Synchronisation GTFS & Sauvegarde** : téléchargement/lecture de l'archive GTFS (`ZIPFoundation`), détection de période et export/import des préférences en JSON.

## Générer le projet Xcode (sur macOS)

Ce projet utilise [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`) :

```bash
brew install xcodegen
cd MonFebus-iOS
xcodegen generate
open MonFebus.xcodeproj
```

Xcode téléchargera automatiquement les dépendances Swift Package Manager (`SwiftSoup` et `ZIPFoundation`).
Sélectionnez votre équipe de signature (`Signing & Capabilities` -> `Team`) pour les cibles `MonFebus` et `MonFebusWidget` (App Group : `group.com.kanooob.monfebus`).
