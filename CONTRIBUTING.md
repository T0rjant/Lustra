# Contribuer à Lustra

Lustra est créé et maintenu par T0rjant.

Merci de votre intérêt ! Les corrections, idées de règles de nettoyage, traductions et retours de bugs sont bienvenus.

## Mettre en place

```bash
git clone <url-du-depot> && cd Lustra
cd App && swift build && .build/debug/Lustra
```

Prérequis : macOS 14 ou plus récent, et les outils en ligne de commande Xcode. Il n'y a aucune dépendance externe.

## Avant d'ouvrir une pull request

1. Lancez les tests unitaires :
   ```bash
   cd App && swift test
   ```
2. Lancez l'auto-test et relisez `selftest.txt` :
   ```bash
   cd App && swift build && LUSTRA_SELFTEST=1 LUSTRA_SNAPSHOT_DIR=/tmp/lustra-test .build/debug/Lustra
   ```
3. Regardez les captures dans `/tmp/lustra-test` : chaque page doit tenir dans la fenêtre (`layout.txt` affiche `hosting=(0.0, 0.0, ...)`).
4. Vérifiez que `./scripts/build.sh` passe.

## Règles d'or pour toute suppression

- Passez **toujours** par `FileOps.remove` ou `AdminTrash.move`. N'appelez jamais `removeItem` ou `rm` directement.
- Corbeille par défaut. La suppression définitive est réservée aux données que les apps recréent seules (caches, journaux).
- Une catégorie au moindre doute (données utilisateur possibles) n'est **pas cochée par défaut**.
- Ignorez les fichiers d'une app ouverte.
- Ajoutez votre nouvelle règle à l'auto-test (`DebugSnapshot.swift`) et, si elle touche au garde-fou, un test dans `App/Tests`.

## Style

- Le code suit le style existant :
  - Swift natif ;
  - un fichier par domaine dans `Core/`, une vue par page dans `Views/` ;
  - commentaires courts en français, sans accents dans les commentaires.
- L'interface est en français, avec accents et typographie française (« 1,4 Go », espace avant « % »).
- Les couleurs et formes viennent de `Theme` et `PageSection` (voir [docs/BRAND.md](docs/BRAND.md)). Pas de couleur codée en dur dans une vue.

## Signaler un bug

Ouvrez une issue avec :
- la version de Lustra et de macOS ;
- ce que vous avez fait et ce qui s'est passé ;
- si possible, la page concernée.

Pour une faille de sécurité, suivez [SECURITY.md](SECURITY.md).

## Licence

En contribuant, vous acceptez que votre code soit publié sous la licence du projet (GNU GPL v3).
