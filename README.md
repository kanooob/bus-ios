# Mon Fébus — Version iOS (v1.0.0)

Portage iOS (SwiftUI, iOS 17+) inspiré de `bus-main` (`4.2.1`) pour le réseau de transport **Idelis** (Pau Béarn Pyrénées), avec une numérotation de version propre à iOS (`1.0.0`, build `1`).

## Identité visuelle & fonctionnalités

- **Design system aligné sur Android** :
  - Polices officielles **Exo 2** (titres, badges, temps d'attente) et **Ubuntu** (textes, destinations, sous-titres).
  - Palette claire (`#FFFFFF`, `#8C935D`, `#EFF1E6`) et sombre (`#0C1017`, `#141B26`, `#1C2636`).
  - **Barre supérieure épurée (`IdelisSketchTopBar`)** : nom de l'arrêt + chevron à gauche, tuiles **Info** (avec pastille d'alertes non lues) et **Paramètres** à droite.
  - **Lignes de passage harmonisées (`IdelisDepartureRow`)** : badge squircle `46×46`, `Ligne • Quai X` en haut, destination seule en bas, colonne droite sur 3 lignes (attente, horaire prévu/estimé, ponctualité colorée).
- **Prochains passages en temps réel** : requêtes directes vers `https://www.idelis.fr/?type=777` (`stop_monitoring` via `SwiftSoup`) avec fallback automatique vers l'API SOAP SIRI.
- **Recherche d'arrêts & géolocalisation** : autocomplétion en direct `idelis.fr` persistante, mise en favori directe depuis les résultats, suggestions par défaut, récents et arrêt le plus proche via `CoreLocation`.
- **Itinéraire complet de la ligne (`RouteStopsSheet`)** : plein écran avec en-tête dégradé couleur ligne, bandeau temps réel (attente, horaire, ponctualité, arrêts restants), recherche rapide dépliable insensible aux accents, tracé vertical continu, pastilles Départ/Votre arrêt/Terminus, auto-scroll et navigation au clic sur n'importe quel arrêt.
- **Info trafic & klaxon bus** : badge période active (Orange/Bleue/Grise/Verte/Blanche), perturbations en direct (`requete=infostrafic`), pictos officiels, liens vers les plans/déviations et bouton **Klaxon bus** (maintenir appuyé avec `gong_pi_ton_bus.mp3`).
- **Récap annuel façon Stories (« Mes Récaps »)** :
  - Suivi 100 % local (ouvertures, arrêts les plus consultés, ligne favorite, créneau horaire, retards cumulés et max, comparaison année N vs N-1).
  - Bannière d'accès rapide en décembre (`DecemberRecapBanner`) et écran Stories plein écran animé (navigation tap/swipe + appui long pour mettre en pause) avec carte de partage (`ImageRenderer` + `ShareLink`).
- **Paramètres catégorisés** : Apparence, Données et actualisation (GTFS / fréquence in-app / dates de dernière synchro), Mes Récaps, Avancé (sauvegarde/restauration JSON, configuration des URLs API/GTFS/SIRI, à propos avec logo officiel).
- **Retours haptiques & cycle de vie** : gestion automatique du `scenePhase` (pause en arrière-plan, rafraîchissement au retour) et conservation des horaires précédents en cas d'erreur réseau.
- **Projet simplifié** : sans WidgetKit, notifications ni Background Modes pour une compilation et signature Xcode sans friction.

## Générer le projet Xcode (sur macOS)

```bash
brew install xcodegen
cd MonFebus-iOS
xcodegen generate
open MonFebus.xcodeproj
```
