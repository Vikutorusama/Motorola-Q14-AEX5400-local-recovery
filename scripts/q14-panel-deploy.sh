#!/bin/sh
# Q14 — despliega el panel web local (panel.html + proxy q14api) en el router.
#
# Uso:  scripts/q14-panel-deploy.sh [router-ip] [ssh-key]
#       defaults: 192.168.1.1  y  ~/.ssh/id_rsa
#
# ⚠️ Copia UN archivo por invocación ssh: dos `cat` compartiendo un solo stdin dejan
#    el segundo archivo en 0 bytes (incidente real). Compara md5 local vs router al final.
#
# Requiere SSH por clave habilitado (docs/01). El panel queda en:
#    https://<router>/panel.html   (password = cuenta `admin` del router — docs/05.3)
set -e
R="${1:-192.168.1.1}"
KEY="${2:-$HOME/.ssh/id_rsa}"
OPTS="-i $KEY -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa -oStrictHostKeyChecking=no -oConnectTimeout=8 -oBatchMode=yes"
HERE=$(cd "$(dirname "$0")/../panel" && pwd)

echo "== copiando q14api (CGI) → /www/cgi-bin/q14api =="
ssh $OPTS root@"$R" 'cat > /www/cgi-bin/q14api && chmod 755 /www/cgi-bin/q14api' < "$HERE/q14api"

echo "== copiando panel.html → /www/panel.html =="
ssh $OPTS root@"$R" 'cat > /www/panel.html' < "$HERE/panel.html"

echo "== md5 local =="
if command -v md5sum >/dev/null 2>&1; then
  md5sum "$HERE/q14api" "$HERE/panel.html"
else
  md5 -r "$HERE/q14api" "$HERE/panel.html"   # macOS
fi
echo "== md5 router =="
ssh $OPTS root@"$R" 'md5sum /www/cgi-bin/q14api /www/panel.html'

echo ""
echo "Panel:      https://$R/panel.html"
echo "Password:   cuenta admin del router (para ponerla: docs/05.3 — chpasswd vía ubus, campo zincode)"
echo "Quitarlo:   ssh ... root@$R 'rm -f /www/panel.html /www/cgi-bin/q14api'"