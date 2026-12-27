# Mon Fébus — Version iOS (v4.2.5)

Portage iOS (SwiftUI, iOS 17+) aligné sur la version Android `4.2.5` (build `22`) pour le réseau de transport **Idelis** (Pau Béarn Pyrénées).

## Identité visuelle & fonctionnalités

- **Design system aligné sur Android** :
  - Polices officielles **Exo 2** (titres, badges, temps d'attente) et **Ubuntu** (textes, destinations, sous-titres).
  - Palette claire (`#FFFFFF`, `#8C935D`, `#EFF1E6`) et sombre (`#0C1017`, `#141B26`, `#1C2636`).
  - **Barre supérieure épurée (`IdelisSketchTopBar`)** : nom de l'arrêt + chevron à gauche, tuiles **Info** (avec pastille d'alertes non lues) et **Paramètres** à droite.
  - **Lignes de passage harmonisées (`IdelisDepartureRow`)** : badge squircle `46×46`, `Ligne • Quai X` en haut, destination seule en bas, colonne droite sur 3 lignes (attente, horaire prévu/estimé, ponctualité colorée ou « Écart inconnu » sans match GTFS).
  - **Lignes spéciales reconnues** : **Fébus**, **Coxitis** et **Ovaligne** (badge officiel embarqué fond blanc, couleur `#005A2B`, alias `OVALIGNE`/`OVALIG` partout).
- **Prochains passages en temps réel** : requêtes directes vers `https://www.idelis.fr/?type=777` (`stop_monitoring` via `SwiftSoup`) avec fallback automatique vers l'API SOAP SIRI.
- **Horaires théoriques (GTFS) & avance/retard** :
  - Support de l'export JSON OpenDataSoft (extraction automatique de l'URL `gtfs.zip`) et des URLs ZIP directes.
  - Validation stricte avant remplacement du cache (fichiers requis, `trips`, `stop_times`, index non vide), support de `frequencies.txt`, invalidation quotidienne et gestion de minuit.
  - Sans correspondance GTFS fiable, l'application affiche **« Écart inconnu »** et n'inclut pas ces passages comme ponctuels dans le Wrapped.
- **Recherche d'arrêts & géolocalisation** : autocomplétion en direct `idelis.fr` persistante, mise en favori directe depuis les résultats, suggestions par défaut, récents et arrêt le plus proche via `CoreLocation`.
- **Itinéraire complet de la ligne (`RouteStopsSheet`)** : plein écran avec en-tête dégradé couleur ligne, bandeau temps réel rafraîchi, affichage `vehicleRef` si fourni par SIRI, tracé vertical continu ordonné via GTFS (`stop_sequence`), recherche rapide dépliable et navigation au clic sur n'importe quel arrêt.
- **Info trafic & klaxon bus** : badge période active (Orange/Bleue/Grise/Verte/Blanche), perturbations en direct (`requete=infostrafic`), pictos officiels, liens vers les plans/déviations et bouton **Klaxon bus** (lecture continue préchargée tant qu'on maintient appuyé, arrêt au relâchement / fermeture / arrière-plan).
- **Récap annuel façon Stories (« Mes Récaps »)** :
  - Suivi 100 % local (ouvertures, arrêts les plus consultés, ligne favorite, créneau horaire, retards cumulés et max, comparatif depuis les snapshots compactés avec retards comparatifs).
  - Bannière d'accès rapide en décembre (masquée dès l'ouverture du récap), écran Stories plein écran animé avec carte de partage (`ImageRenderer` + `ShareLink`).
  - Export/import JSON versionné incluant les snapshots compactés fusionnés par année.
- **Paramètres catégorisés** : Apparence (clair/sombre/système), Actualisation et horaires (GTFS respectant la fréquence configurée), Mes Récaps, Avancé (sauvegarde/restauration JSON, configuration des URLs, confidentialité/télémétrie, à propos avec logo officiel et texte complet de la licence MIT).
- **Projet simplifié** : sans WidgetKit, notifications ni Background Modes pour une compilation et signature Xcode sans friction.

## Télémétrie & confidentialité

L'application inclut un **compteur d'utilisateurs anonyme** (désactivable à tout moment dans *Paramètres → Avancé → Confidentialité & télémétrie*) :
- Envoi d'au maximum **1 requête POST par jour** à l'ouverture de l'application vers le Worker Cloudflare stats.
- Paramètres envoyés uniquement : `app_v` (préfixé `ios-`, ex. `ios-4.2.5`) et `os_v` (version d'iOS).
- Aucun cookie, identifiant personnel ni donnée de trajet n'est transmis.

## Générer le projet Xcode (sur macOS)

```bash
brew install xcodegen
cd MonFebus-iOS
xcodegen generate
open MonFebus.xcodeproj
```

## Licence

Ce projet est distribué sous [licence MIT](LICENSE) (`© 2026 kanooob, Galaxie_s9`). Les mentions tierces (polices, logo, icône Ovaligne, effet sonore, bibliothèques Swift et données Idelis) figurent dans le fichier `LICENSE`.
