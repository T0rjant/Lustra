<p align="center">
  <img src="docs/banner.svg" alt="Lustra, faites briller votre Mac" width="100%">
</p>

<p align="center"><b>by <a href="https://github.com/T0rjant">Torjant</a></b></p>

<p align="center">
  <b>Ton Mac propre, rapide et sûr. Sans abonnement, sans pistage.</b><br>
  <i>Keep your Mac clean, fast and safe. No subscription, no tracking.</i>
</p>

<p align="center">
  <a href="https://github.com/T0rjant/Lustra/releases/latest"><img src="https://img.shields.io/github/v/release/T0rjant/Lustra?label=t%C3%A9l%C3%A9charger&color=4066ED" alt="Télécharger"></a>
  <a href="https://github.com/T0rjant/Lustra/actions/workflows/build.yml"><img src="https://github.com/T0rjant/Lustra/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-natif-F05138?logo=swift&logoColor=white" alt="Swift natif">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-GPL--3.0-4066ED" alt="Licence GPL-3.0"></a>
  <img src="https://img.shields.io/badge/pistage-aucun-21C7C2" alt="Aucun pistage">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universel-6B40D9" alt="Universel">
</p>

**Lustra** est une app d'entretien pour Mac créée par [**T0rjant**](https://github.com/T0rjant), dans l'esprit de CleanMyMac : nettoyage, désinstallation complète, bilan de sécurité, mises à jour, confidentialité et optimisation. Elle est **gratuite, libre et open source**, écrite en Swift natif, sans compte, sans abonnement et sans pistage.

<p align="center"><a href="#télécharger">Télécharger</a> · <a href="#fonctions">Fonctions</a> · <a href="#sécurité">Sécurité</a> · <a href="#in-english">English</a></p>

<p align="center">
  <img src="docs/screenshots/dashboard.png" alt="Tableau de bord" width="49%">
  <img src="docs/screenshots/security.png" alt="Bilan sécurité" width="49%">
  <img src="docs/screenshots/clean.png" alt="Nettoyage" width="49%">
  <img src="docs/screenshots/privacy.png" alt="Confidentialité" width="49%">
</p>

## Télécharger

1. Récupérez le dernier `Lustra-x.y.z.pkg` dans la page [Releases](../../releases/latest).
2. Double-cliquez dessus. Le paquet n'est pas signé avec un compte développeur Apple payant, donc la première fois macOS le bloque : ouvrez **Réglages Système > Confidentialité et sécurité**, cliquez **Ouvrir quand même** en bas de la page, puis relancez le `.pkg`.
3. Conseillé : dans Lustra, **À propos > Accès complet au disque** pour que l'app puisse lire la corbeille, Mail, Safari et les éléments récents.

Vérifier le fichier téléchargé (l'empreinte est publiée à côté du `.pkg`) :

```bash
shasum -a 256 -c Lustra-3.0.1.pkg.sha256
```

## Fonctions

| Famille | Page | Ce que ça fait |
| --- | --- | --- |
| Accueil | Tableau de bord | Score de santé, processeur, mémoire, disque, batterie (santé, cycles), réseau, processus gourmands, raccourcis |
| Nettoyage | Nettoyage | Caches d'apps, journaux, navigateurs, outils de dev, caches web (Slack, Discord...), pièces jointes Mail, mises à jour iOS, corbeille, sauvegardes iOS, restes d'apps supprimées |
| | Confidentialité | Éléments récents, journal des téléchargements de macOS, presse-papiers, historique du Terminal, historique et cookies des navigateurs |
| | Projets dev | `node_modules`, `target`, `.build`, `Pods`, `venv`... (les projets touchés cette semaine ne sont pas cochés) |
| | Installeurs | `.dmg`, `.pkg`, `.iso`, `.xip` oubliés |
| Protection | Bilan sécurité | SIP, Gatekeeper, FileVault, coupe-feu, correctifs automatiques, version d'XProtect, services de démarrage suspects, apps non signées ou non notarisées |
| | Démarrage | Agents et services lancés au démarrage, signature de chaque programme, orphelins |
| | Extensions | Extensions d'apps (activer / désactiver sans rien supprimer), aperçus Quick Look, importateurs Spotlight, panneaux de réglages, pilotes audio... |
| Applications | Désinstallation | App + tous ses fichiers cachés, filtre « inutilisées depuis 3 mois », **réinitialisation** (garde l'app, efface ses réglages) |
| | Mises à jour | Apps Sparkle (site de l'éditeur), App Store, Homebrew et macOS |
| Performance | Optimisation | DNS, mémoire, Quick Look, polices, `.DS_Store`, « Ouvrir avec », Finder/Dock, Spotlight, instantanés Time Machine, simulateurs. Un seul mot de passe pour tout |
| Espace disque | Analyse, Gros fichiers, Doublons, Téléchargements | Navigation par taille, doublons vérifiés par SHA-256, vieux téléchargements |
| Lustra | Zone protégée, Historique | Vos exceptions, et tout ce que Lustra a fait avec l'espace libéré |

Il y a aussi un moniteur dans la barre des menus et une option de lancement au démarrage (**Lustra > Réglages**).

## Sécurité

Lustra a été pensé pour qu'un clic de trop ne casse rien.

- **Corbeille par défaut.** Seuls les caches et journaux sont supprimés directement, car les apps les recréent. Tout le reste (apps, restes, doublons, gros fichiers, services) va à la corbeille.
- **Garde-fou central** (`SafetyGuard`). Toute suppression passe par lui. Il refuse :
  - votre dossier personnel et ses dossiers essentiels (Documents, Bureau, Photos, iCloud Drive, trousseaux, la Bibliothèque elle-même...) ;
  - tout ce qui appartient à macOS (`/System`, `/usr`...) ;
  - les détours par lien symbolique ;
  - votre **zone protégée**.
- **Rien n'est coché d'office s'il y a un doute** : sauvegardes iOS, restes d'apps, cookies, historiques.
- **Apps ouvertes respectées** : leurs caches sont ignorés, et le navigateur doit être fermé pour nettoyer son cache.
- **Mot de passe administrateur** : il passe uniquement par la fenêtre officielle de macOS, une seule fois par action. Lustra vérifie ensuite sur le disque ce qui a vraiment été déplacé.
- **Bilan sécurité en lecture seule.** Il signale, il ne supprime rien tout seul. Lustra n'est pas un antivirus : macOS (XProtect) reste la protection de base.
- **App signée avec le runtime renforcé** (`--options runtime`), qui empêche l'injection de code. Chaque `.pkg` est publié avec son empreinte SHA-256.

Les détails sont dans [SECURITY.md](SECURITY.md) et [PRIVACY.md](PRIVACY.md).

## Vie privée

Lustra ne collecte rien : pas de compte, pas de statistiques, pas de publicité. La seule connexion réseau a lieu quand vous cliquez **Vérifier** dans Mises à jour, et Lustra contacte alors uniquement le flux de mise à jour de chaque éditeur et l'API publique de l'App Store. Voir [PRIVACY.md](PRIVACY.md).

## Construire depuis les sources

Prérequis : macOS 14 ou plus récent, et les outils en ligne de commande Xcode (`xcode-select --install`).

```bash
./scripts/build.sh 3.0.1
```

Le script produit :
- `dist/Lustra.app` (universelle, Apple Silicon et Intel) ;
- `dist/Lustra-3.0.1.pkg` et son empreinte `.sha256`.

Variables facultatives :
- `LUSTRA_REPO=https://github.com/<compte>/Lustra` affiche le lien « Code source » dans À propos.
- `LUSTRA_AUTHOR_URL=https://github.com/<compte>` change le lien de « Créé par T0rjant » (par défaut https://github.com/T0rjant).
- `SIGN_IDENTITY="Developer ID Application: ..."` signe avec votre certificat Apple.

Lancer les tests unitaires (garde-fou, désinstallation, mises à jour, doublons) :

```bash
cd App && swift test
```

Lancer en développement, avec l'auto-test du moteur (lecture seule, sauf un faux cache créé puis supprimé) :

```bash
cd App && swift build && LUSTRA_SELFTEST=1 LUSTRA_SNAPSHOT_DIR=/tmp/lustra-test .build/debug/Lustra
```

Le test écrit `selftest.txt` et une capture de chaque page dans `/tmp/lustra-test`. `LUSTRA_SELFTEST_ROOT=/chemin` choisit le dossier de projets analysé.

### Publier une version

L'intégration continue (`.github/workflows/build.yml`) lance les tests puis compile chaque push et chaque pull request. Pour publier, poussez une étiquette : le `.pkg` et son empreinte sont joints automatiquement à une Release GitHub.

```bash
git tag v3.0.1 && git push origin v3.0.1
```

## Structure

```
App/Sources/Lustra/
  Core/      FileOps (garde-fou, corbeille admin), CleanEngine, AppInventory, Finders,
             Metrics, Protection (bilan, signatures, démarrage), Updates, Extensions, Privacy
  Views/     Une vue par page, Brand (direction artistique), Components (éléments partagés)
App/Tests/   Tests unitaires (swift test)
Resources/   Info.plist et icône
pkg/         Pages de l'installeur, postinstall, script de désinstallation
scripts/     build.sh, make-icon.swift
docs/        Bannière, logo, captures, charte graphique
```

## Désinstaller Lustra

```bash
sudo /Applications/Lustra.app/Contents/Resources/uninstall-lustra.sh
```

## Feuille de route

- Traduction anglaise de l'interface
- Carte du disque en anneaux (vue « Space Lens »)
- Nettoyage planifié avec notification
- Signature Developer ID et notarisation Apple (suppression de l'avertissement Gatekeeper)

Les idées sont bienvenues dans les [Issues](../../issues).

## Contribuer

Lisez [CONTRIBUTING.md](CONTRIBUTING.md). En bref : toute nouvelle règle de nettoyage doit être sûre par défaut, passer par `SafetyGuard` et être couverte par l'auto-test. Merci de respecter le [code de conduite](CODE_OF_CONDUCT.md).

## Créateur

Lustra est conçu et maintenu par [**T0rjant**](https://github.com/T0rjant). Les contributions sont les bienvenues, voir ci-dessus.

## Licence

© 2026 T0rjant. Le code est sous [GNU GPL v3](LICENSE). Vous pouvez l'utiliser, l'étudier, le modifier et le redistribuer, à condition de garder la même licence et de publier vos modifications. Le nom, le logo et la charte graphique sont décrits dans [docs/BRAND.md](docs/BRAND.md), et les mentions sont dans [NOTICE](NOTICE).

Les catégories de nettoyage s'inspirent des idées du projet open source [Mole](https://github.com/tw93/Mole). Aucun code de Mole n'est inclus.

---

### In English

Lustra is a free, open-source maintenance app for macOS by [**T0rjant**](https://github.com/T0rjant), similar to CleanMyMac:
- cleaning, privacy, full app uninstall and reset;
- a security check-up, plus app, Homebrew and macOS updates;
- extensions, startup items and a disk analyzer.

It is written in native Swift, has no telemetry and moves files to the Trash by default. The interface is currently in French, and an English translation is on the roadmap. Download the `.pkg` from [Releases](../../releases/latest), or build it with `./scripts/build.sh`. © 2026 T0rjant, licensed under GPL-3.0.
