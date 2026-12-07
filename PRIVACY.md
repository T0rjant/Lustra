# Vie privée

Lustra ne collecte **aucune** donnée : pas de compte, pas de statistiques d'usage, pas de rapport de plantage envoyé, pas de publicité.

## Ce que Lustra lit sur votre Mac

Lustra lit uniquement ce qui est nécessaire à chaque page, et seulement quand vous l'ouvrez : tailles des caches, liste des apps et de leurs fichiers, services de démarrage, réglages de sécurité de macOS. Rien ne quitte votre Mac.

Lustra enregistre localement :

- l'historique de ses actions (`~/Library/Application Support/Lustra/history.json`) ;
- vos réglages et votre zone protégée (préférences `fr.lustra.app`).

## Connexions réseau

Lustra ne se connecte à Internet que lorsque vous cliquez **Vérifier** dans la page Mises à jour.

| Destination | Pourquoi | Ce qui est envoyé |
| --- | --- | --- |
| Flux de mise à jour de chaque app (adresse `SUFeedURL` déclarée par l'éditeur) | Connaître la dernière version | Une requête HTTPS simple, comme le fait l'app elle-même |
| `itunes.apple.com/lookup` | Versions des apps de l'App Store | L'identifiant de l'app (ex. `com.exemple.app`) et le pays |
| Homebrew (si installé, via `brew outdated`) | Paquets en retard | Géré par Homebrew, sans statistiques (`HOMEBREW_NO_ANALYTICS=1`) |
| Apple Software Update (via `softwareupdate -l`) | Mises à jour de macOS | Géré par macOS |

Aucune autre connexion n'est faite. Il n'y a pas de vérification automatique en arrière-plan.

## Supprimer les données de Lustra

```bash
rm -rf ~/Library/Application\ Support/Lustra
defaults delete fr.lustra.app
```
