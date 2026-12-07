# Sécurité

## Signaler une faille

Merci de **ne pas** ouvrir d'issue publique pour une faille. Utilisez l'onglet **Security > Report a vulnerability** du dépôt GitHub (signalement privé). Décrivez :

- la version de Lustra et de macOS ;
- les étapes pour reproduire ;
- l'impact (fichier supprimé à tort, élévation de privilèges, injection de commande...).

Une réponse est visée sous 7 jours. Le correctif est publié dans une nouvelle version, puis la faille est rendue publique avec votre accord et une mention dans les notes de version.

## Versions suivies

Seule la dernière version publiée reçoit des correctifs.

## Ce qui compte comme une faille

- Lustra supprime ou déplace un fichier qu'il n'aurait pas dû (document, dossier système, zone protégée).
- Un nom de fichier ou d'app permet d'injecter une commande dans une action administrateur.
- Une réponse réseau (flux de mise à jour) déclenche une action sur le Mac.
- Un contournement du garde-fou `SafetyGuard`.

## Principes de conception

| Risque | Protection |
| --- | --- |
| Suppression d'un fichier important | `SafetyGuard` vérifie chaque chemin : dossiers essentiels interdits, chemins système interdits, liens symboliques résolus, zone protégée de l'utilisateur. Tout ce qui n'est pas un cache ou un journal va à la corbeille. |
| Injection de commande (actions administrateur) | Chemins passés entre apostrophes avec échappement (`Shell.quote`). Message de la fenêtre de mot de passe nettoyé. Pas de commande construite à partir de contenu téléchargé. |
| Mot de passe | Jamais lu ni stocké par Lustra : il passe par la fenêtre officielle de macOS (`osascript ... with administrator privileges`). |
| Réseau | HTTPS uniquement, session éphémère sans cookies ni cache, réponses limitées à 4 Mo, aucune donnée personnelle envoyée. Le contenu reçu n'est jamais exécuté. |
| Modification de l'app | Signature avec runtime renforcé. Empreinte SHA-256 publiée pour chaque `.pkg`. |
| Faux positifs du bilan | Le bilan est en lecture seule. Il signale « à vérifier », la suppression demande toujours une confirmation et va à la corbeille. |
