#!/bin/sh
# Q14 — diagnóstico: estado completo del equipo en una pasada.
#
# Uso (desde la PC, con SSH por clave habilitado — docs/01):
#   ssh -i ~/.ssh/id_rsa -oHostKeyAlgorithms=+ssh-rsa \
#       -oPubkeyAcceptedAlgorithms=+ssh-rsa root@192.168.1.1 'sh -s' < scripts/q14-estado.sh
#
# Cómo leer la salida: docs/02-diagnostico-inicial.md

echo "== WIFI main (zwifi) =="
for w in wifi0 wifi1 wifi2; do
  echo "$w: SSID=$(uci get zwifi.$w.SSID) PSK=*** $w.PresharedKey) Auth=$(uci get zwifi.$w.AuthMode) Enc=$(uci get zwifi.$w.EncrypType) RadioEn=$(uci get zwifi.$w.RadioEn) Chan=$(uci get zwifi.$w.Channel)"
done
echo "== WIFI main (wireless ath) =="
for a in ath0 ath1 ath2; do
  echo "$a: ssid=$(uci get wireless.$a.ssid) key=*** wireless.$a.key) sae=*** wireless.$a.sae_password) disabled=$(uci get wireless.$a.disabled)"
done
echo "== guest / otras VAPs =="
for w in wifi3 wifi5 wifi7 wifi8; do
  echo "$w: role=$(uci get zwifi.$w.role) SSID=$(uci get zwifi.$w.SSID) RadioEn=$(uci get zwifi.$w.RadioEn)"
done
echo "== onboarding minim-* =="
echo "wifi7.RadioEn=$(uci get zwifi.wifi7.RadioEn)"
uci -q get wireless.ath21 >/dev/null && echo "ath21.disabled=$(uci get wireless.ath21.disabled)" || echo "ath21: no existe"
echo "== unum init (rc.d) =="
ls /etc/rc.d/ 2>/dev/null | grep -i unum || echo "sin links unum (deshabilitados)"
echo "== SSH / mesh / opmode =="
echo "SSHEn=$(uci get zoui.system.SSHEn) ssh_enable=$(uci get zoui.ubootenv.ssh_enable 2>/dev/null) MeshRole=$(uci get zoui.system.MeshRole) OPMode=$(uci get zoui.system.OPMode) OPMode_Enable=$(uci get zoui.system.OPMode_Enable)"
echo "== WAN / internet =="
echo "eth1: $(ifconfig eth1 2>/dev/null | grep -E 'inet ' || echo SIN-IP)"
ping -c 2 -W 2 8.8.8.8 >/dev/null 2>&1 && echo "INTERNET OK" || echo "SIN INTERNET"
echo "LAN=$(uci get network.lan.ipaddr) gw=$(uci get network.lan.gateway 2>/dev/null)"
echo "== rol mesh actual =="
ls /etc/device_is_agent >/dev/null 2>&1 && echo "device_is_agent EXISTE (agent)" || echo "no es agent (controller/router)"
echo "bh_ssid=$(uci get zwifi_mesh.AgentConfig.bh_ssid 2>/dev/null)"