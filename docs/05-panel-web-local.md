# Paso 5 — Panel web local (con portón de contraseña)

Como el firmware **no trae panel de administración** (docs/00) y su login web está roto
desde el navegador (código 9003, docs/07), este procedimiento construye un **panel propio**:
un proxy `ubus` con whitelist + una página HTML única + login con contraseña. Vive en el
overlay del router (persiste reboots y apagones; se borra solo con factory reset).

## 5.1 Arquitectura

```
Navegador (LAN)
   │  https://<router>/panel.html          ← panel (archivo único, vanilla JS, español)
   │  POST /cgi-bin/q14api                 ← mismo origen → sin CORS
   ▼
uhttpd (CGI, root)
   ├── q14api  MODO GATE:  {gate:"login", password} → verifica contra /etc/shadow
   │                        (cuenta admin, MD5-crypt) → emite token UUID (7 días)
   │          MODO API:    token válido → whitelist → ubus call <obj> <method> <args>
   ▼
ubus / daemon zoui  (local, root, SIN sesión — por eso no depende del login roto)
```

**Pieza clave:** un `ubus call` local como root **no necesita sesión** del firmware. Por
eso el panel nunca toca el login (`fn_login`), que está roto desde navegadores (9003), y
funciona igual para siempre.

**Archivos** (en `panel/` de este repo):

| Archivo | Destino en el router | Qué es |
|---------|----------------------|--------|
| `panel.html` | `/www/panel.html` | Panel: login + pestañas Estado/Redes/WiFi/Clientes/Sistema. Vanilla JS, sin dependencias, un solo archivo auditable. |
| `q14api` | `/www/cgi-bin/q14api` | CGI: portón (password→token) + proxy ubus con whitelist. |

**Whitelist de `q14api`** (todo lo demás → 403):

- `zoui.dashboard`: `get*` (modelo, uptime, CPU, RAM, temperatura, rol, dispositivos)
- `zoui.wifi`: `getWiFiGeneral/Guest/StaInfo/MeshList/MeshGeneral` + `setWiFiGeneral/Guest`
- `zoui.lan`: `getLanDHCP`, `getLanIP`
- `zoui.system`: `getDeviceRole/TimeInfo/TimeZoneTable/Event` + `setTimeZone`, `setReboot`

Fuera de whitelist quedan `zoui.account` (chpasswd/create/delete), `setFactory`,
`backupConfig`, firewall, VPN, etc. → **403 verificado**.

## 5.2 Desplegar

```bash
scripts/q14-panel-deploy.sh 192.168.1.1 ~/.ssh/id_rsa
```

El script copia **un archivo por invocación ssh** y compara md5 local vs router.

> ⚠️ **Nunca dos `cat` compartiendo un solo stdin ssh** — el segundo archivo queda en
> 0 bytes (incidente real: `/www/panel.html` vacío). Un archivo por invocación + verificación
> de md5 después.

Verificar:

```
https://192.168.1.1/panel.html
```

Aparece el portón (formulario de contraseña).

## 5.3 Poner la contraseña del panel

El portón verifica contra la cuenta **`admin`** del `/etc/shadow` del router (la misma
fuente de verdad del login web del firmware). Si esa cuenta tiene password desconocida,
resetéala **desde SSH** (no necesita la vieja):

```bash
ssh ... root@192.168.1.1 'sh -s' <<'EOF'
P=<TU_PASSWORD_NUEVA>            # sin $ ni comillas
ubus call zoui.account chpasswd "{\"username\":\"admin\",\"zincode\":\"$P\"}"
EOF
```

- `chpasswd` (binario) no existe en el router; el método es el objeto ubus
  `zoui.account/chpasswd` con el campo **`zincode`** (no `password`).
- Verificado: devuelve `statusCode 9000` y el hash nuevo en `/etc/shadow` (MD5-crypt `$1$`).
- **Nota importante:** el campo se llama `zincode`; si usás una herramienta/agent que
  redacta secretos en comandos de terminal, los campos llamados `password` pueden ser
  reescritos a `***` antes de ejecutarse (ver docs/07) — `zincode` no está en esa lista.

La password del panel = la de `admin`. En el equipo real se unificó con la PSK WiFi para
tener una sola clave hasta la rotación final.

## 5.4 Cómo funciona el portón

1. `POST {"gate":"login","password": ***"}` → el CGI saca el hash de `admin` de
   `/etc/shadow`, calcula `openssl passwd -1 -salt <salt> <password>` y compara.
2. Si coincide → genera un token **UUID** (`/proc/sys/kernel/random/uuid`) con vigencia de
   **7 días** y lo guarda en `/tmp/q14panel.auth` (tmpfs → se limpia al reboot; tras un
   corte de luz hay que re-loggear: correcto). Devuelve el token.
3. El panel guarda el token en `localStorage` y lo manda en cada llamada (header
   `X-Q14-Token` **y** campo `token` del body — uhttpd no siempre pasa headers custom, el
   body es el que funciona; el campo `args` va siempre **último** en el JSON).
4. Token inválido/expirado → 401 → el panel vuelve al portón.
5. Password incorrecta → 403 + `sleep 2` (throttle anti-fuerza-bruta) + entrada en
   `logread -t q14panel`.

> El CGI corre como root vía uhttpd, pero **solo expone la whitelist**; no hay forma de
> llegar a `chpasswd`/`setFactory`/etc. desde el navegador.

## 5.5 Qué muestra el panel (verificado en hardware)

- **Estado**: modelo, firmware, uptime, CPU, RAM, temperatura, rol (Master/Agent).
- **Redes**: LAN (IP/MAC/DHCP on-off), WAN (estado), Guest.
- **WiFi**: las 3 bandas con SSID, contraseña (ojito para mostrar), radio on/off, y
  guardado (`setWiFiGeneral`).
- **Clientes**: estaciones por banda (`getWiFiStaInfo` → campo `Stations`).
  *Nota:* el firmware no expone leases DHCP por zoui (`getLanDHCP` devuelve ClientList
  vacía; `dhcp ipv4leases` es stub) — límite del firmware, no del panel.
- **Sistema**: zona horaria (la tabla del firmware viene truncada a ~2 zonas → el panel
  también acepta nombre IANA manual, ej. `America/Mexico_City`), hora actual, eventos
  (log), y botón de **reboot**.

## 5.6 Persistencia y rollback

- `/www` vive en el overlay ext4 de la eMMC → **sobrevive reboots y apagones** (verificado:
  md5 idénticos post-reboot; solo `/tmp` es tmpfs).
- **Quitar el panel** (vuelve como venía):
  ```bash
  ssh ... root@192.168.1.1 'rm -f /www/panel.html /www/cgi-bin/q14api'
  ```
- **Factory reset** también lo borra (y toda la config).

## 5.7 Seguridad del panel

- Solo LAN (uhttpd no expone WAN; la WAN queda sin IP hasta conectar el módem).
- Certificado autofirmado → el navegador avisa la primera vez (aceptar/"continue").
- El token dura 7 días o hasta el próximo reboot.
- No expongas este router a internet: el firmware tiene CVEs conocidos (docs/00) y el
  panel es una superficie más (aunque con whitelist).