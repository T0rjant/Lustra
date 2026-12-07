#!/bin/bash
# Supprime Lustra et son reçu d'installation.
# L'historique (~/Library/Application Support/Lustra) est conservé.
set -euo pipefail
if [[ "$EUID" -ne 0 ]]; then
    exec sudo "$0" "$@"
fi
rm -rf /Applications/Lustra.app
pkgutil --forget fr.lustra.pkg > /dev/null 2>&1 || true
echo "Lustra a été désinstallé."
