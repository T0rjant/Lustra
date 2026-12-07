# Charte graphique de Lustra

Marque créée par **T0rjant**.

**Lustra** vient de « lustre » : l'éclat de ce qui est propre. La marque évoque une eau claire (lagon) et une étincelle.

<p><img src="logo.svg" width="96" alt="Logo Lustra"></p>

## Couleurs

| Nom | Hex | Usage |
| --- | --- | --- |
| Lagon | `#21C7C2` | Début du dégradé de marque, processeur |
| Indigo | `#4066ED` | Couleur d'accent (boutons, cases), milieu du dégradé |
| Violet | `#6B40D9` | Fin du dégradé, mémoire |
| Nuit | `#0E1220` | Fond de la bannière et des visuels sombres |
| Brume | `#A9B2C8` | Texte secondaire sur fond Nuit |

Le dégradé de marque va de Lagon à Violet, du haut à gauche vers le bas à droite (`Theme.gradient`).

Chaque famille d'outils a sa teinte (`PageSection`). Elle sert à l'icône de la page, au liseré de fond de l'en-tête et aux boutons :

| Famille | Dégradé |
| --- | --- |
| Accueil | Dégradé de marque |
| Nettoyage | `#21CCBD` vers `#1F8FE6` |
| Protection | `#42CC73` vers `#149999` |
| Applications | `#458FFF` vers `#5C4DEB` |
| Performance | `#FFA338` vers `#F55473` |
| Espace disque | `#9E66FA` vers `#525CED` |
| Lustra | `#8591B3` vers `#525C80` |

## Formes et typographie

- Coins arrondis continus : 14 pt pour les cartes, 26 % de la taille pour les pastilles d'icône.
- Titres et chiffres en **SF Pro Rounded** (`design: .rounded`), texte courant en SF Pro.
- Cartes : surface `background.secondary` et liseré très léger.
- Le tableau de bord ouvre sur un bandeau en dégradé avec des reflets lumineux, rappel du « lustre ».

## Logo et icône

- Deux étincelles à quatre branches, dessinées à la main (`SparkleShape`, `scripts/make-icon.swift`, `docs/logo.svg`), en blanc sur le dégradé de marque.
- Ne pas remplacer l'étincelle par un symbole SF Symbols : la licence d'Apple interdit leur usage dans un logo ou une icône d'app.
- Régénérer l'icône :
  ```bash
  swift scripts/make-icon.swift /tmp && iconutil -c icns /tmp/AppIcon.iconset -o Resources/AppIcon.icns
  ```

## Ton

- Français simple, direct, rassurant. On dit ce qui va se passer (« ira à la corbeille », « vous serez déconnecté des sites »).
- Pas d'alarmisme : le bilan sécurité dit « à vérifier », jamais « virus détecté ».
- Typographie française : « 1,4 Go », « 13 % ».

## Versions modifiées

Le logo et la bannière sont sous la même licence que le code (GPL-3.0). Si vous publiez une version modifiée de Lustra, merci de changer son nom et son icône pour éviter la confusion avec la version d'origine.
