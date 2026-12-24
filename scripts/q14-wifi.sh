#!/bin/sh
# Q14 — WiFi: setea SSID + password en las 3 radios principales, en LAS DOS tiendas
# (uci `zwifi` + uci `wireless`). Cambiar solo una tienda deja las radios con configs
# mezcladas (docs/03).
#
# Uso: editá SSID y PASS abajo (o exportá Q14_SSID / Q14_WIFI_PASS antes) y ejecutá
# en el router por SSH:
#   ssh -i ~/.ssh/id_rsa -oHostKeyAlgorithms=+ssh-rsa \
#       -oPubkeyAcceptedAlgorithms=+ssh-rsa root@192.168.1.1 'sh -s' < scripts/q14-wifi.sh
#
# ⚠️  La password NO puede contener `$` — bug del firmware que deja caídas las radios
#     2.4/5 GHz (docs/03). El script lo valida y aborta si la lleva.
#     NO toca BH0 (backhaul) ni las VAPs de guest/onboarding (role 1/2/3).
#     Después de correrlo: reboot y esperar ~4-5 min a que el WiFi estabilice.

SSID="${Q14_SSID:-CAMBIA_ESTE_SSID}"
PASS="${Q14_WIFI_PASS:-CAMBIA_ESTA_PASSWORD}"

# ---------- guardas ----------
case "$SSID" in
  ""|CAMBIA_ESTE_SSID) echo "ERROR: editá SSID al inicio del script (o export Q14_SSID)"; exit 1 ;;
esac
case "$PASS" in
  ""|CAMBIA_ESTA_PASSWORD) echo "ERROR: editá PASS al inicio del script (o export Q14_WIFI_PASS)"; exit 1 ;;
esac
case "$PASS" in
  *'$'*) echo "ERROR: la password NO puede contener \$ (bug del firmware — docs/03)"; exit 1 ;;
esac

echo "== seteando zwifi (wifi0/1/2) =="
for w in wifi0 wifi1 wifi2; do
  uci set zwifi.$w.SSID="$SSID"
  uci set zwifi.$w.PresharedKey="$PASS"
done
echo "== seteando wireless (ath0/1/2) =="
for a in ath0 ath1 ath2; do
  uci set wireless.$a.ssid="$SSID"
  uci set wireless.$a.key="$PASS"
  uci set wireless.$a.sae_password="$PASS"
done
uci commit zwifi
uci commit wireless

echo "== verificación de config (sin aplicar aún) =="
for w in wifi0 wifi1 wifi2; do echo "zwifi.$w: SSID=$(uci get zwifi.$w.SSID)"; done
for a in ath0 ath1 ath2; do echo "wireless.$a: ssid=$(uci get wireless.$a.ssid)"; done
echo "WIFI_SET — reboot aparte, y esperar ~4-5 min (WiFi estabiliza)"