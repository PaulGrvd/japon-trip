#!/usr/bin/env bash
# Installe le carnet Japon sur un serveur Debian/Ubuntu et le relie à Hermes Agent. Re-exécutable sans risque.
#
#   deploy/deploy.sh utilisateur@serveur [--travelers alice,bob] [--domain japon.exemple.fr] [--no-hermes] [--dry-run]
#
# « utilisateur » = le compte sous lequel tourne Hermes sur le serveur (root, ou un compte avec sudo sans mot de passe).
#
# - installe python3, rsync et Caddy (HTTPS automatique) s'ils manquent
# - copie le code dans /opt/japon-trip ; data/trip.json n'est copié QUE s'il n'existe pas encore (jamais d'écrasement)
# - crée /opt/japon-trip/.env s'il manque : un jeton par voyageur + un pour Hermes, clés des liens partage et famille
# - service systemd japon-trip@<utilisateur>, bloc Caddy ajouté (<ip-tirets>.sslip.io ou --domain)
# - Hermes : skill copié dans ~/.hermes/skills/japon-trip, TRIP_TOKEN ajouté à ~/.hermes/.env
# - vérifie /api/health, affiche le lien d'installation de chaque voyageur, écrit .env ici (TRIP_URL + jeton de l'agent)
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:-}"; shift || true
DIR=/opt/japon-trip; DOMAIN=""; TRAVELERS=""; HERMES=1; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --domain) DOMAIN="$2"; shift 2 ;;
    --travelers) TRAVELERS="$2"; shift 2 ;;
    --no-hermes) HERMES=0; shift ;;
    --dry-run) DRY=1; shift ;;
    *) echo "Option inconnue : $1" >&2; exit 2 ;;
  esac
done
[ -n "$TARGET" ] || { sed -n 2,14p "$0"; exit 2; }
for t in ssh rsync; do command -v $t >/dev/null || { echo "Il manque « $t » sur cet ordinateur." >&2; exit 2; }; done
case "$TRAVELERS" in *[!A-Za-z0-9,_-]*) echo "--travelers : prénoms sans espace ni accent, séparés par des virgules (ex. alice,bob)" >&2; exit 2 ;; esac

run() { if [ "$DRY" = 1 ]; then echo "+ $*"; else "$@"; fi; }
if [ "$DRY" = 1 ]; then SUDO=sudo; RUSER=utilisateur
else
  RUSER="$(ssh -o BatchMode=yes "$TARGET" 'id -un')" || { echo "Connexion SSH impossible vers $TARGET (clé SSH installée ?)" >&2; exit 1; }
  if [ "$RUSER" = root ]; then SUDO=""; else SUDO="sudo -n"; fi
fi
remote() { if [ "$DRY" = 1 ]; then echo "+ ssh $TARGET $SUDO bash -s <<'EOF'"; cat; echo "EOF"; else ssh -o BatchMode=yes "$TARGET" $SUDO bash -s; fi; }

echo "▶ 1/6 Préparation du serveur ($TARGET, compte $RUSER)"
remote <<EOF
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq python3 python3-venv rsync curl ca-certificates openssl >/dev/null
if ! command -v caddy >/dev/null && ! command -v nginx >/dev/null; then
  apt-get install -y -qq debian-keyring debian-archive-keyring apt-transport-https gnupg >/dev/null
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' > /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -qq && apt-get install -y -qq caddy >/dev/null
fi
mkdir -p $DIR/data/files
chown -R $RUSER: $DIR
EOF

echo "▶ 2/6 Copie du code"
run rsync -az --delete --exclude '__pycache__' --exclude '.DS_Store' \
  "$HERE/server.py" "$HERE/app" "$HERE/deploy" "$HERE/hermes-skill" "$TARGET:$DIR/"
if [ "$DRY" = 1 ] || ! ssh "$TARGET" "test -f $DIR/data/trip.json"; then
  echo "   data/trip.json : première copie (l'itinéraire d'exemple)"
  run rsync -az "$HERE/data/trip.json" "$TARGET:$DIR/data/trip.json"
else
  echo "   data/trip.json : déjà présent sur le serveur, conservé"
fi

echo "▶ 3/6 Configuration (.env, venv, systemd, HTTPS)"
remote <<EOF
set -e
cd $DIR
HOST="$DOMAIN"
if [ -z "\$HOST" ]; then IP=\$(curl -4 -fsS https://api.ipify.org || curl -4 -fsS https://ifconfig.me); HOST="\$(echo "\$IP" | tr . -).sslip.io"; fi
echo "\$HOST" > .host
if [ ! -f .env ]; then
  NAMES="$TRAVELERS"
  if [ -n "\$NAMES" ]; then
    # première installation : les prénoms donnés remplacent ceux de l'exemple
    NAMES="\$NAMES" python3 - <<'PY'
import json, os
p = "data/trip.json"; d = json.load(open(p, encoding="utf-8"))
d["trip"]["travelers"] = [n.capitalize() for n in os.environ["NAMES"].split(",") if n]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
PY
  else
    NAMES="voyageur"
  fi
  TOKS=""
  for n in \$(echo "\$NAMES" | tr , ' ' | tr 'A-Z' 'a-z') hermes; do TOKS="\$TOKS\$n:\$(openssl rand -hex 16),"; done
  cat > .env <<ENV
TRIP_TOKENS=\${TOKS%,}
TRIP_HOST=127.0.0.1
TRIP_PORT=8787
TRIP_URL=https://\$HOST
TRIP_SHARE_KEY=\$(openssl rand -hex 12)
TRIP_FAMILY_KEY=\$(openssl rand -hex 12)
ENV
  chmod 600 .env
  echo "   .env créé"
else
  sed -i "s#^TRIP_URL=.*#TRIP_URL=https://\$HOST#" .env
  echo "   .env conservé"
fi
[ -d venv ] || python3 -m venv venv
venv/bin/pip install -q pywebpush py-vapid >/dev/null 2>&1 || echo "   !! pywebpush non installé : l'app marche, sans notifications push"
chown -R $RUSER: $DIR
cp deploy/japon-trip.service /etc/systemd/system/japon-trip@.service
systemctl daemon-reload
systemctl enable -q japon-trip@$RUSER
systemctl restart japon-trip@$RUSER
if command -v caddy >/dev/null; then
  touch /etc/caddy/Caddyfile
  if ! grep -q "^\$HOST" /etc/caddy/Caddyfile; then
    printf '\n%s {\n    reverse_proxy 127.0.0.1:8787 {\n        flush_interval -1\n    }\n}\n' "\$HOST" >> /etc/caddy/Caddyfile
  fi
  # images Oracle Cloud : tout est rejeté sauf SSH → ouvrir 80 et 443
  if iptables -S INPUT 2>/dev/null | grep -q REJECT; then
    for p in 80 443; do iptables -C INPUT -p tcp --dport \$p -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport \$p -j ACCEPT; done
  fi
  systemctl enable -q caddy
  systemctl reload caddy 2>/dev/null || systemctl restart caddy
else
  echo "   !! nginx détecté, Caddy non installé : ajoute deploy/nginx.conf à ton site HTTPS pour \$HOST"
fi
EOF

echo "▶ 4/6 Lien avec Hermes"
if [ "$HERMES" = 1 ]; then
  ssh_user() { if [ "$DRY" = 1 ]; then echo "+ ssh $TARGET bash -s <<'EOF'"; cat; echo "EOF"; else ssh -o BatchMode=yes "$TARGET" bash -s; fi; }
  ssh_user <<EOF
set -e
if [ ! -d "\$HOME/.hermes" ]; then
  echo "   !! ~/.hermes introuvable pour $RUSER : installe Hermes Agent sous ce compte, puis relance cette commande."
  exit 0
fi
mkdir -p "\$HOME/.hermes/skills/japon-trip"
rsync -a --delete $DIR/hermes-skill/japon-trip/ "\$HOME/.hermes/skills/japon-trip/"
TOK=\$(grep '^TRIP_TOKENS=' $DIR/.env | cut -d= -f2- | tr , '\n' | grep '^hermes:' | cut -d: -f2-)
touch "\$HOME/.hermes/.env"; chmod 600 "\$HOME/.hermes/.env"
if [ -n "\$TOK" ]; then
  grep -v '^TRIP_TOKEN=' "\$HOME/.hermes/.env" > "\$HOME/.hermes/.env.tmp" || true
  echo "TRIP_TOKEN=\$TOK" >> "\$HOME/.hermes/.env.tmp"
  mv "\$HOME/.hermes/.env.tmp" "\$HOME/.hermes/.env"; chmod 600 "\$HOME/.hermes/.env"
  echo "   skill japon-trip installé, TRIP_TOKEN posé dans ~/.hermes/.env"
  TRIP_TOKEN="\$TOK" python3 "\$HOME/.hermes/skills/japon-trip/scripts/trip.py" summary | head -1 | sed 's/^/   test du skill : /'
  echo "   Redémarre Hermes pour qu'il charge le skill et le jeton, puis demande-lui : « Résume mon voyage au Japon »."
else
  echo "   !! pas de jeton « hermes » dans $DIR/.env : ajoute hermes:<jeton> à TRIP_TOKENS, redémarre le service et relance."
fi
EOF
else
  echo "   ignoré (--no-hermes)"
fi

echo "▶ 5/6 Vérification"
if [ "$DRY" = 0 ]; then
  HOST="$(ssh "$TARGET" "cat $DIR/.host")"
  sleep 2
  ssh "$TARGET" "curl -fsS http://127.0.0.1:8787/api/health" >/dev/null && echo "   serveur : ok" \
    || { echo "   !! le serveur ne répond pas : ssh $TARGET $SUDO journalctl -u japon-trip@$RUSER -n 50"; exit 1; }
  ok=0; for i in 1 2 3 4 5 6; do curl -fsS -m 10 "https://$HOST/api/health" >/dev/null 2>&1 && { ok=1; break; }; sleep 5; done
  [ "$ok" = 1 ] && echo "   HTTPS : ok (https://$HOST)" \
    || echo "   !! https://$HOST pas encore joignable : ports 80 et 443 ouverts chez l'hébergeur ? (ssh $TARGET $SUDO journalctl -u caddy -n 30)"

  echo "▶ 6/6 Liens (à garder pour toi : chaque lien contient un jeton)"
  ENVTXT="$(ssh "$TARGET" "cat $DIR/.env")"
  echo "$ENVTXT" | grep '^TRIP_TOKENS=' | cut -d= -f2- | tr , '\n' | while IFS=: read -r n t; do
    [ "$n" = hermes ] || echo "   $n : https://$HOST/?token=$t"
  done
  # .env local : l'agent lancé depuis ce dossier (Claude Code…) parle au serveur avec le jeton « hermes »
  T="$(echo "$ENVTXT" | grep '^TRIP_TOKENS=' | cut -d= -f2- | tr , '\n' | grep '^hermes:' | cut -d: -f2- || true)"
  if [ -n "$T" ]; then ( umask 077; printf 'TRIP_URL=https://%s\nTRIP_TOKEN=%s\n' "$HOST" "$T" > "$HERE/.env" ); echo "   .env local écrit : ton agent sur cet ordinateur peut modifier le carnet du serveur"; fi
  K="$(echo "$ENVTXT" | grep '^TRIP_SHARE_KEY=' | cut -d= -f2-)";  [ -z "$K" ] || echo "   partage (amis) : https://$HOST/partage/?k=$K&nom=Prénom"
  K="$(echo "$ENVTXT" | grep '^TRIP_FAMILY_KEY=' | cut -d= -f2-)"; [ -z "$K" ] || echo "   famille (lecture seule) : https://$HOST/famille/?k=$K"
else
  echo "   (dry-run) rien n'a été exécuté"
fi
echo
echo "iPhone : ouvre ton lien dans Safari → Partager → « Sur l'écran d'accueil ». Android : Chrome → ⋮ → « Installer l'application »."
echo "Mise à jour plus tard : git pull puis relancer cette commande (trip.json et .env du serveur sont conservés)."
