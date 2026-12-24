#!/bin/sh
# Q14 — apaga la nube muerta: agente unum (phone-home a minim.co) + AP de onboarding
# `minim-<mac>` de la app. No flashea nada; todo uci/init (reversible — docs/04).
#
# Uso:
#   ssh -i ~/.ssh/id_rsa -oHostKeyAlgorithms=+ssh-rsa \
#       -oPubkeyAcceptedAlgorithms=+ssh-rsa root@192.168.1.1 'sh -s' < scripts/q14-cloudoff.sh

echo "== ANTES =="
echo "onboarding: wifi7.RadioEn=$(uci -q get zwifi.wifi7.RadioEn)  ath21.disabled=$(uci -q get wireless.ath21.disabled)"
echo "unum procesos corriendo: $(ps w 2>/dev/null | grep -E '[u]num' | wc -l)"
echo "rc.d unum links: $(ls /etc/rc.d/ 2>/dev/null | grep -i unum | tr '\n' ' ')"

echo "== APAGAR onboarding AP (minim-...) =="
uci set zwifi.wifi7.RadioEn=0
uci -q get wireless.ath21 >/dev/null && uci set wireless.ath21.disabled=1 && echo "  ath21.disabled=1"
uci commit zwifi
uci commit wireless

echo "== DESHABILITAR unum (nube muerta) =="
for s in unum unum-support unum-updater; do
  /etc/init.d/$s disable 2>/dev/null && echo "  $s: disable ok"
  /etc/init.d/$s stop 2>/dev/null && echo "  $s: stop ok"
done

echo "== DESPUES (uci + rc.d) =="
echo "onboarding: wifi7.RadioEn=$(uci -q get zwifi.wifi7.RadioEn)  ath21.disabled=$(uci -q get wireless.ath21.disabled)"
echo "rc.d unum links: $(ls /etc/rc.d/ 2>/dev/null | grep -i unum | tr '\n' ' ')(vacio=deshabilitado)"
echo "WiFi intacto: ath0.ssid=$(uci -q get wireless.ath0.ssid) ath1.ssid=$(uci -q get wireless.ath1.ssid) ath2.ssid=$(uci -q get wireless.ath2.ssid)"
echo "CLOUD_OFF_SET"