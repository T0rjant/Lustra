# Historique des versions

## 3.0.1

**Sécurité**
- Désinstallation : un fichier n'est rattaché à une app que si son nom correspond exactement à l'identifiant de l'app. Avant, `com.foo` pouvait attraper le service `com.foobar.helper` d'une autre app.
- Corbeille administrateur : deux éléments du même nom (un agent et un service, par exemple) ne s'écrasent plus dans la corbeille, et l'extension est conservée (`Foo 1733580000-0.app`).
- La zone protégée est aussi vérifiée sur le chemin réel : un lien symbolique ne permet plus de la contourner.

**Corrections**
- Les agents de démarrage d'une app désinstallée sont arrêtés avant d'aller à la corbeille (ils tournaient jusqu'au redémarrage), y compris ceux de `/Library/LaunchAgents`.
- L'historique compte uniquement les éléments réellement déplacés lors d'une désinstallation.
- Doublons : regroupement par taille exacte. La recherche est plus rapide, car les fichiers qui ne peuvent pas être identiques ne sont plus hachés.

**Projet**
- Tests unitaires (`swift test`) : garde-fou, échappement des commandes, rattachement des fichiers, flux Sparkle, bilan de démarrage, doublons.
- L'intégration continue lance les tests avant chaque compilation, avec des droits en lecture seule (écriture réservée à la publication).
- L'auto-test n'utilise plus de dossier personnel codé en dur (`LUSTRA_SELFTEST_ROOT`).

## 3.0.0

**Nouvelles pages**
- Bilan sécurité :
  - SIP, Gatekeeper, FileVault, coupe-feu, mode furtif, correctifs automatiques, version d'XProtect ;
  - services de démarrage suspects ;
  - apps non signées ou non notarisées.
- Mises à jour : apps Sparkle, App Store, Homebrew (avec mise à jour en un clic) et macOS.
- Extensions : extensions d'apps à activer ou désactiver, modules Quick Look, Spotlight, panneaux de réglages, pilotes audio...
- Confidentialité : éléments récents, journal des téléchargements, presse-papiers, historique du Terminal, historique et cookies des navigateurs.
- Zone protégée : vos dossiers et fichiers que Lustra ne touchera jamais.

**Applications**
- Désinstallation : filtre « inutilisées depuis 3 mois » (date Spotlight) et réinitialisation d'une app.
- Démarrage : signature de chaque programme, niveau de risque.

**Sécurité**
- Le garde-fou résout les liens symboliques et refuse les chemins système.
- Les fichiers aux noms d'éditeur génériques (Apple, Google, Adobe...) ne sont jamais rattachés à une app.
- Les actions administrateur sont vérifiées sur le disque.
- L'app est signée avec le runtime renforcé, et chaque `.pkg` est publié avec son empreinte SHA-256.

**Direction artistique**
- Une couleur par famille d'outils.
- Nouvel en-tête de page, nouveau tableau de bord et barre latérale avec état du Mac.
- Nouvelle icône dessinée à la main.

**Projet**
- README, licences et mentions, guide de contribution, politique de sécurité et de vie privée.
- Intégration continue GitHub et publication automatique des versions.

## 2.0.0

- Moteur réécrit en Swift natif, sans aucun script externe.
- Correction de l'affichage décalé ou coupé des pages.

## 1.0.0

- Première version.
