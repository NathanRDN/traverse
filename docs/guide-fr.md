# Traverse

Traverse est une app macOS de barre des menus. Le moteur Rust reconnaît les glissés et calcule les placements. AppKit, Quartz et les API d’accessibilité de macOS gèrent l’interface et les fenêtres. L’app fonctionne en local.

## Démarrer

[Télécharger Traverse pour Apple silicon ou Intel](https://github.com/NathanRDN/traverse/releases/latest/download/Traverse.dmg). Il faut macOS 13 ou ultérieur. L’app est prête à l’emploi, sans Rust, Xcode ni Terminal. Il contient une signature locale. Si Gatekeeper intervient au premier lancement, consulte le [guide d’Apple](https://support.apple.com/fr-fr/102445).

1. Ouvrir **Traverse.dmg**, faire glisser **Traverse** sur **Applications**, puis lancer Traverse depuis le dossier **Applications**. Dans les réglages de Traverse, cliquer sur **Autoriser** et activer l’app dans **Réglages Système › Confidentialité et sécurité › Accessibilité**. Si l’état reste sur « Accès requis », cliquer de nouveau sur **Autoriser** et suivre l’indication pour **Surveillance de l’entrée**. macOS peut demander de relancer l’app.
2. Quitter Swish pendant les essais, car les deux apps réagissent aux mêmes gestes.
3. Survoler le haut d’une fenêtre et glisser avec deux doigts. L’icône dans la barre des menus donne aussi accès aux placements et aux réglages.

Dans **Gestes**, les réglages **Inverser gauche/droite** et **Inverser haut/bas** sont indépendants.

## Général

Dans la barre des menus, ouvrir **Traverse › Réglages… › Général**.

- Décocher **Afficher l’aperçu du placement** pour masquer le cadre pendant le geste. Lever les doigts applique le placement choisi.
- Cocher **Lancer Traverse à l’ouverture de session** pour retrouver Traverse après la connexion au Mac. Si macOS demande une confirmation, cliquer sur **Autoriser dans macOS…**.
- **Vérifier les mises à jour chaque semaine** est activé par défaut. Traverse consulte automatiquement GitHub au premier lancement de cette version, puis au plus une fois tous les sept jours pendant son utilisation. Si une nouvelle version stable est disponible, une fenêtre propose d’ouvrir sa page de téléchargement.
- Cliquer sur **Vérifier maintenant** pour lancer une vérification immédiate, même si la case hebdomadaire est décochée.

## Gestes

| Geste | Action |
| --- | --- |
| ← ou → | Moitié gauche ou droite |
| ↖ ↗ ↙ ↘ | Coin correspondant |
| ↑ ou ↓ | Remplir l’écran ou minimiser |
| Pincer ou écarter | Fermer la fenêtre ou basculer le plein écran |
| ⌥ + glisser | Placer dans la grille active (2 × 2 par défaut). En 3 × 2, ← et → utilisent une colonne entière. |
| ⇧ + glisser | Déplacer vers l’écran voisin dans cette direction |
| ⌃ + glisser horizontalement | Changer de bureau |
| ⌃⇧ + glisser horizontalement | Déplacer la fenêtre vers le bureau voisin. Placer le pointeur sur une zone vide de la barre de titre. |
| Fn + geste | Utiliser le geste ailleurs dans la fenêtre |

Pour atteindre le coin supérieur gauche, glisser vers le haut puis vers la gauche dans un seul mouvement, sans lever les doigts entre les deux directions. L’ordre inverse donne le même résultat. Le placement s’applique au relâchement.

Pour changer de bureau, il faut au moins deux bureaux et les raccourcis **Contrôle + ←/→** activés dans les réglages de Mission Control. Le déplacement d’une fenêtre dépend de son comportement de glisser-déposer. Les glissés utilisent les événements de défilement continu. Le pincement dépend des événements de grossissement fournis par le périphérique et macOS. Certaines apps imposent une taille minimale à leurs fenêtres.

Sur l’icône d’une app ouverte dans le Dock, glisser vers le haut affiche ses fenêtres, vers le bas la masque et horizontalement parcourt ses fenêtres. Le pincement sur l’icône demande à l’app de quitter. Une app peut afficher une confirmation pour les modifications en cours. Les gestes de la barre des menus s’activent dans les réglages de Traverse.

## Clavier et grille

- **⌥⌘ + direction** déplace la fenêtre active. **⇧⌥⌘ + direction** l’envoie sur l’écran voisin. Les touches de direction sont les flèches par défaut.
- **⌥⌘ + 1–9** place la fenêtre dans une disposition courante. **⇧⌥⌘ + 1–9** choisit une case de la grille. Les positions se lisent de gauche à droite et de haut en bas.
- **⌥⌘F** bascule le plein écran. **⌥⌘Z** restaure le cadre d’origine d’une fenêtre placée par Traverse.
- **⌥⌘G** affiche ou masque les séparateurs. Faire glisser une poignée pour redimensionner ensemble les fenêtres placées le long du séparateur. Les séparateurs sont réglables par écran.

## Compiler (développeurs uniquement)

Xcode ou ses outils de ligne de commande et Rust 1.85+ sont requis. Le projet Rust ne déclare aucune dépendance externe.

```sh
cargo test --locked
./build.sh
```

Le script produit `dist/Traverse.app` pour l’architecture du Mac de compilation. Pour construire une app universelle, installe les cibles Rust `aarch64-apple-darwin` et `x86_64-apple-darwin`, puis lance `./build.sh --universal`.
