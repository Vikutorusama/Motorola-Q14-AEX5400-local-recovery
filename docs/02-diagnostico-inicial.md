# Paso 2 — Diagnóstico inicial y backup

Antes de cambiar nada: ver el estado real del equipo y guardar una copia de la
configuración. Todo lo que sigue asume que ya tenés SSH por clave (docs/01).

## 2.1 Script de estado

El script [`scripts/q14-estado.sh`](../scripts/q14-estado.sh) imprime el estado completo
en una pasada (WiFi en **ambas** tiendas, guest/onboarding, unum, SSH, mesh, WAN):

```bash
ssh -i ~/.ssh/id_rsa -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa \
  root@192.168.1.1 'sh -s' < scripts/q14-estado.sh
```

## 2.2 Cómo leer la salida

| Sección | Qué mirar |
|---------|-----------|
| `WIFI main (zwifi)` | Tienda **uci `zwifi`**: wifi0/1/2 = radios principales. `SSID`, `PresharedKey`, `RadioEn`, `Channel`. |
| `WIFI main (wireless ath)` | Tienda **uci `wireless`**: ath0/1/2 = las mismas radios (ssid/key/sae_password). **Ambas tiendas deben coincidir** — el firmware lee de las dos y si divergen, las radios levantan con configs mezcladas. |
| `guest / otras VAPs` | wifi3/5/7/8: `role` 0=main, 1=guest, 2=client/BH, 3=onboarding. |
| `onboarding minim-*` | El AP de la app muerta (`minim-<mac>`): `RadioEn` debería terminar en 0 (docs/04). |
| `unum init (rc.d)` | Links `S*unum*` en `/etc/rc.d`: si existen, el agente de nube está habilitado (docs/04). |
| `SSH / mesh / opmode` | `SSHEn` y `ssh_enable` (=1 tras docs/01), `MeshRole` (Master en el principal), `OPMode` (0=router). |
| `WAN / internet` | `eth1` sin IP = normal si no está conectado el módem. |
| `rol mesh actual` | `/etc/device_is_agent` existe → el nodo es agente (satélite). |

## 2.3 Backup de la configuración (OBLIGATORIO antes de tocar)

```bash
ssh ... root@192.168.1.1 'mkdir -p /root/cfg-backup-01 && cp -a /etc/config/. /root/cfg-backup-01/ && echo BACKUP_OK'
```

**Rollback total** (si algo se rompe — ej. el bug del `$`, docs/03):

```bash
ssh ... root@192.168.1.1 'cp -a /root/cfg-backup-01/. /etc/config/ && sync && sync && reboot'
```

Verificado: con este restore todas las VAPs vuelven (incluido el backhaul BH0).

> El backup vive en `/root/` (overlay, persistente). Sobrevive reboots; se pierde solo
> con factory reset (en cuyo caso el equipo vuelve a su config de fábrica igualmente).

## 2.4 Hecho histórico de este equipo (referencia)

En el master real se verificó:

- `zwifi` y `wireless` con SSID `Sirceland` + PSK propia (tras docs/03).
- `wifi7` (onboarding `minim-*`) con `RadioEn=0` (tras docs/04).
- Sin links `unum` en rc.d (tras docs/04).
- `SSHEn=1`, `ssh_enable=1`, `MeshRole=Master`, `OPMode=0`.
- WAN sin IP (módem no conectado en el momento del trabajo).
- Backhaul `BH0` intacto (SSID/clave = MAC de la radio, `…:FD:7F` en el master real —
  no tocarlo).