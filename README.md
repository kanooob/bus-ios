# Mon Fébus — Version iOS (v4.2.0)

Portage iOS (SwiftUI, iOS 17+) aligné sur la dernière version de `bus-main` (`4.2.0`) pour le réseau de transport **Idelis** (Pau Béarn Pyrénées).

## Identité visuelle & fonctionnalités

- **Design system aligné sur Android** :
  - Polices officielles **Exo 2** (titres, badges, temps d'attente) et **Ubuntu** (textes, destinations, sous-titres).
  - Palette claire (`#FFFFFF`, `#8C935D`, `#EFF1E6`) et sombre (`#0C1017`, `#141B26`, `#1C2636`).
  - **Barre supérieure épurée (`IdelisSketchTopBar`)** : nom de l'arrêt + chevron à gauche, tuiles **Info** (avec pastille d'alertes non lues) et **Paramètres** à droite.
  - **Lignes de passage harmonisées (`IdelisDepartureRow`)** : badge squircle `46×46`, `Ligne • Quai X` en haut, destination seule en bas, colonne droite sur 3 lignes (attente, horaire prévu/estimé, ponctualité colorée).
- **Prochains passages en temps réel** : requêtes directes vers `https://www.idelis.fr/?type=777` (`stop_monitoring` via `SwiftSoup`) avec fallback automatique vers l'API SOAP SIRI.
- **Recherche d'arrêts & géolocalisation** : autocomplétion en direct `idelis.fr`, favoris, récents et arrêt le plus proche via `CoreLocation`.
- **Itinéraire complet de la ligne** : liste ordonnée des arrêts par sens, changement de direction et mise en évidence de l'arrêt actuel.
- **Info trafic** : perturbations en direct (`requete=infostrafic`), badges par ligne et liens vers les plans/déviations.
- **Récap annuel façon Stories (« Mes Récaps »)** :
  - Suivi 100 % local (ouvertures, arrêts les plus consultés, ligne favorite, créneau horaire, retards cumulés et max, comparaison année N vs N-1).
  - Bannière d'accès rapide en décembre (`DecemberRecapBanner`) et écran Stories plein écran animé avec carte de partage (`ImageRenderer` + `ShareLink`).
- **Paramètres catégorisés** : Apparence, Données et actualisation (GTFS / fréquence in-app), Mes Récaps, Avancé (sauvegarde/restauration JSON, à propos).
- **Projet simplifié** : sans WidgetKit, notifications ni Background Modes pour une compilation et signature Xcode sans friction.

## Générer le projet Xcode (sur macOS)

```bash
brew install xcodegen
cd MonFebus-iOS
xcodegen generate
open MonFebus.xcodeproj
```
