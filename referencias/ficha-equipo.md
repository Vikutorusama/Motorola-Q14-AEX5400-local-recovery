# Ficha del equipo (plantilla — completá con los datos de tu unidad)

Los datos de fábrica salen de la **etiqueta** del master. No los subas a un repo público
si te identifica (S/N y MAC son únicos por equipo).

## Master (nodo principal)

| Campo | Valor |
|-------|-------|
| Modelo | Motorola Q14 Mesh Wi-Fi 6E (kit Q14-10-0x) |
| S/N | `2272-Q14-__-____` (etiqueta) |
| MAC eth0 | `__:__:__:__:__:__` (etiqueta) |
| SSIDWiFi de fábrica | `q14-<últimos 4 hex de la MAC>` |
| PSK WiFi de fábrica | (etiqueta) = **password de `root`** |
| Unum Version | (etiqueta) p.ej. `v2.0.0.98-20220729` |
| SW Version | (etiqueta) p.ej. `0.5.0 .7` |
| Hostname SSH | `Q14-<últimos 4 de la MAC>` |
| IP LAN | `192.168.1.1` |
| BH0 (backhaul) | SSID/clave = MAC de la radio2 (ej. `…:FD:7F`) |

## Satélites (×2)

| Campo | Satélite 1 | Satélite 2 |
|-------|------------|------------|
| S/N | | |
| MAC eth0 | | |
| SSIDWiFi de fábrica | `q14-<xxxx>` | `q14-<xxxx>` |
| PSK de fábrica | (su etiqueta) | (su etiqueta) |
| SSH habilitado (docs/01) | ☐ | ☐ |
| Rol final | Agent | Agent |

## Contraseñas (NO subir a ningún repo — usar gestor)

| Cuenta | Password | ¿Rotada? |
|--------|----------|----------|
| `root` (SSH/system) | (la de la etiqueta → rotar) | ☐ |
| WiFi (PSK) | (la de la etiqueta → rotar; **sin `$`**) | ☐ |
| `admin` (web/panel) | (reset con chpasswd, docs/05.3) | ☐ |

## Huellas / claves (referencia local,opcional)

| Campo | Valor |
|-------|-------|
| Host key SSH (RSA) | `ssh-keygen -lf /etc/ssh/ssh_host_rsa_key` en el router |
| Clave pública instalada | `~/.ssh/id_rsa.pub` (PC) en `/etc/dropbear/authorized_keys` |

## Notas del equipo real (este repo)

- Firmware afectado por CVE-2022-4001/4002/4003 (< 1.5.0.16) → no exponer a internet.
- El reloj del router arranca sin NTP (WAN sin IP hasta conectar módem) → la hora puede
  estar en 2022; poner zona horaria `America/Mexico_City` desde el panel (docs/05.5).
- Backup de config: `/root/cfg-backup-01/` (crear tras docs/01).