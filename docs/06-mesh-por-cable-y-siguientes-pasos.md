# Paso 6 — Mesh por cable, SSIDs extra, VPN y rotación (pendientes)

Este documento recoge lo **investigado y verificado a nivel de configuración** sobre los
siguientes frentes, y los pasos propuestos. A diferencia de docs/01–05, esto **aún no se
ejecutó en hardware** (los satélites esperaban SSH habilitado y el traslado a la ubicación
final) — cada paso está marcado con su nivel de verificación.

## 6.0 Requisito previo: SSH en los satélites

`zservice.sh` **mata dropbear si `SSHEn=0`**. Los satélites salen de fábrica así → si los
conectás a la red sin SSH habilitado, podés perder el acceso. **Habilitá SSH en cada
satélite ANTES de conectarlo al switch** (docs/01, uno a la vez y separados).

## 6.1 Mecánica de malla del Q14 (verificado leyendo `/etc/zoui/*` + `zwifi`)

| Pieza | Detalle |
|-------|---------|
| `/bin/zw_ezmesh` | `start [bh_ssid key]`, `starta6`, `restart` (controller), `restarta` (agent), `stop`, `sync` (push config a agents), `topo`, `onb` |
| Rol | `/etc/device_is_agent` existe → agente; `zoui.system.MeshRole` = Master/Agent |
| Master | `MeshRole=Master`, `OPMode=0` (router). Backhaul = VAP `BH0` en wifi2 (6 GHz), oculta, **SSID = clave = MAC de la radio2** (ej. `0C:EC:8D:D5:FD:7F`) |
| Agente | `zwifi_mesh.AgentConfig.bh_ssid/bh_password` = BH del master; `MeshRole=Agent` + `/etc/zoui/opmode.sh bridge` (crea `/etc/device_is_agent`, lan→dhcp, apaga firewall/DHCP del agente) |
| Join alternativo | repacd/WPS (WPSTimeout 180, umbrales RSSI, fallback 5G/2.4G) |
| Sync | El master empuja WiFi/config a los agentes con `zoui.wifi/setWiFiMeshGeneral` / `zw_ezmesh sync` (ver `/etc/zoui/syncMeshToZoui.sh`) |
| opmode | `opmode.sh router|bridge|repeater` ↔ `OPMode 0|1|2`; copia el ACL correspondiente a `/usr/share/rpcd/acl.d/zoui.json` |

**Backhaul por cable (lo que se quiere):** EZMesh/1905 trae soporte híbrido
(`hy-bridging` + `repacd` con `EnableEthernetMonitoring`) — **no verificado en hardware
si el join por Ethernet funciona**. El plan es intentar el join por cable y, si no,
fallback: mismo SSID/key en los 3 (AP plano, sin backhaul dedicado).

## 6.2 Procedimiento propuesto: unirse por cable

> Nivel: **propuesto** (basado en los scripts del firmware; probar en el sitio final).

1. **Master** ya tiene SSH + WiFi + nube apagada (docs/01–04). Anotar su BH:
   ```bash
   ssh ... root@<master> 'uci get zwifi_mesh.AgentConfig.bh_ssid 2>/dev/null; iw dev 2>/dev/null | grep -A1 BH0'
   ```
   (En el master real el BH es `SSID=clave=MAC-radio2`; el valor exacto por equipo.)
2. **Satélite** (SSH habilitado, separado): convertirlo en agente:
   ```bash
   ssh ... root@<satelite> 'sh -s' <<'EOF'
   uci set zoui.system.MeshRole=Agent
   uci set zwifi_mesh.AgentConfig.bh_ssid='<BH_SSID_DEL_MASTER>'
   uci set zwifi_mesh.AgentConfig.bh_password='<BH_KEY_DEL_MASTER>'
   uci commit
   /etc/zoui/opmode.sh bridge
   EOF
   ```
3. **Arrancar el agente**: `/bin/zw_ezmesh restarta` y `/bin/zw_ezmesh starta` (con
   `nohup ... &` si la sesión ssh se cierra).
4. **Conectar al switch** (junto al master) y verificar topología desde el master:
   ```bash
   ssh ... root@<master> '/bin/zw_ezmesh topo'
   ```
5. Si el join por cable no engancha: **fallback mismo-SSID** — mismo SSID/key en los 3
   nodos (el roaming lo hace las clientes) o backhaul inalámbrico 6 GHz (BH0) con los
   nodos cerca.

## 6.3 SSIDs adicionales (IoT, invitados, etc.)

Verificado a nivel de configuración (no ejecutado):

- **Guest nativo**: el Q14 ya trae una red guest (subred `192.168.2.x`, gateway
  `192.168.2.1`) — se gestiona con `zoui.wifi/setWiFiGuest` (el panel la muestra).
- **VAPs extra por banda**: estructura `zwifi` con `role=1` (guest) + secciones
  `zwifi_vap`; hay que **enumerar cuántas VAPs libres hay por radio** antes de contar
  con N SSIDs (no verificado).
- Regla: **no tocar BH0** ni las role 0/2/3 al agregar VAPs.

## 6.4 VPN (OpenVPN)

- Existe el objeto ubus `zoui.vpn.openvpn` y el directorio `/etc/zoui/openvpn/` — pero
  **no se verificó si el binario `openvpn` está instalado** (`which openvpn`).
- El proxy del panel **no** expone VPN (fuera de whitelist, a propósito).
- Pendiente: verificar binario + política `zoui.vpn` antes de prometer VPN desde el router.

## 6.5 Rotación de contraseñas (al final)

La PSK de la etiqueta se usó durante todo el proceso (y circuló por soporte/capturas) →
rotar todo:

```bash
# 1) root (system):
ssh ... root@<router> 'printf "%s\n%s\n" "<NUEVA_ROOT>" "<NUEVA_ROOT>" | passwd root'

# 2) WiFi (sin $ — docs/03): editar scripts/q14-wifi.sh y re-ejecutar + reboot.

# 3) admin web (panel): ver docs/05.3 (chpasswd vía ubus, campo zincode).
```

> Recordá: la password WiFi **sin `$`**; y si usás agentes/herramientas que redactan
> secretos, ojo con los campos `password` en comandos (docs/07).

## 6.6 Checklist de verificación tras cualquier cambio

```bash
ssh ... root@<router> 'sh -s' < scripts/q14-estado.sh   # estado completo
ssh ... root@<router> 'iw dev | grep -E "ssid|Interface"'  # radios arriba
ssh ... root@<router> 'logread | grep -iE "ssr|hostapd" | tail'  # sin errores de WiFi
```

Esperar ~4–5 min después de cada reboot (WiFi estabiliza), y verificar `/proc/uptime`
+ `logread | head` para confirmar que el reboot fue real (docs/07).