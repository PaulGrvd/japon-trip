#!/usr/bin/env bash
# Lance le carnet sur cet ordinateur (aucune installation, Python 3.9+). Ctrl+C pour arrêter.
#   ./start.sh            démarre et ouvre le navigateur
#   ./start.sh --no-open  démarre sans ouvrir le navigateur (pour un agent)
set -euo pipefail
cd "$(dirname "$0")"
command -v python3 >/dev/null || { echo "Il manque python3 (https://www.python.org/downloads/)." >&2; exit 1; }
# .env local : créé au premier lancement ; remplacé s'il pointait vers un serveur distant
if ! grep -q '^TRIP_URL=http://127.0.0.1' .env 2>/dev/null; then
  [ -f .env ] && mv .env .env.serveur && echo "L'ancien .env (serveur distant) est gardé dans .env.serveur"
  ( umask 077; printf 'TRIP_URL=http://127.0.0.1:8787\nTRIP_TOKEN=%s\n' "$(python3 -c 'import secrets; print(secrets.token_hex(16))')" > .env )
fi
TOKEN="$(grep '^TRIP_TOKEN=' .env | cut -d= -f2-)"
URL="http://127.0.0.1:8787/?token=$TOKEN"
echo "Carnet : $URL"
if [ "${1:-}" != "--no-open" ]; then
  ( sleep 1; if command -v open >/dev/null; then open "$URL"; elif command -v xdg-open >/dev/null; then xdg-open "$URL"; fi ) >/dev/null 2>&1 &
fi
TRIP_TOKEN="$TOKEN" TRIP_PORT=8787 exec python3 server.py
