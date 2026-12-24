# Paso 7 — Bugs conocidos del firmware + referencia de API

Catálogo de trampas **verificadas en hardware real** (dic 2026). Si vas a automatizar
esto (scripts, agentes, CI), leé todo: varias "bugs" son en realidad comportamientos de
las herramientas que usan los humanos/agentes.

## 7.1 Bugs del firmware Q14

### `$` en la password WiFi → radios 2.4/5 GHz caídas
Ver docs/03 (el más importante). Signature: `ath0`/`ath1` abajo permanentemente +
`ath2`/`BH0` vivas + `enable_qcawifi ... Failed to set up hostapd` + `ol_ath_wifi_ssr`
en `logread`. El conf de hostapd se ve correcto (el bug es passphrase→PMK). Solo cambia la
password; un reboot no lo arregla.

### Login web desde navegador → siempre 9003
`zoui.account/login` (fn_login) **rechaza SIEMPRE** los logines originados desde el
navegador (código `9003` "Authentication Failure"), incluso con password correcta, estado
limpio y `from:"webpage"` — verificado 6/6 desde browser (incluso cuando el ubus call
corre dentro de un CGI servido al browser) vs 9/9 Accept desde curl/ubus local. Se
descartaron: body/whitespace, headers, cookies, h2, Content-Type, rate-limit.
**Consecuencia: no rote `fn_login` por una request disparada desde el browser** — el
panel propio (docs/05) evita sesiones por completo (ubus local como root no necesita
login). Remate: `fn_login` REQUIERE `from:"webpage"` (sin eso → 9003 hasta por ubus).

### Modelo de login/sesión confuso (si algún día tocás fn_login)
- Sesión admin **única**: un login nuevo dispara `Logout User First` y corretea con el
  teardown de la sesión vieja (~50/50 Accept vs 9003). El teardown tarda ~60 s: retry
  <10 s → 9003 otra vez; ≥67 s → Accept limpio.
- Un login dentro de los ~5–10 s de un login **exitoso** → `Deny, TryItAgain:30` inmediato.
- Las sesiones **no expiran solas**; `zoui.account logout {"username":…}` → `Request
  timed out` (roto — no se puede cerrar sesión a propósito).
- Password incorrecta → `Deny, TryItAgain:30` (bloqueo; PARÁ ante Deny).

### Shutdown/reboot lento (varios minutos)
`reboot` vía ssh **sí reinicia**, pero el shutdown de este firmware tarda: ping/ssh/md5
siguen respondiendo durante la fase previa (el uptime sigue corriendo). **No concluyas
"no reinició" por un ping rápido** — verificá `/proc/uptime` reseteado + `logread | head`
("Booting Linux on physical CPU") después. El WiFi tarda ~4–5 min más en estabilizar.

### `zoui.account logout` roto
`Request timed out` — no hay cierre limpio de sesión del firmware (irrelevante si usás el
panel propio, que no usa sesiones).

### Tabla de zonas horarias truncada
`zoui.system getTimeZoneTable` devuelve ~2 zonas (`TimeZoneTable:[{zonename,timezone}]`,
claves en **minúscula**). El panel ofrece además entrada manual de nombre IANA.
`setTimeZone {"ZoneName":"America/Mexico_City"}` acepta el nombre plano.

### Leases DHCP inexistentes
`dhcp ipv4leases` es stub (`{device:{}}`); `zoui.lan getLanDHCP` devuelve ClientList /
ReservedAddrs vacías. El firmware **no expone leases** por zoui. Los clientes WiFi sí se
ven con `zoui.wifi getWiFiStaInfo {Index:N}` → campo **`Stations`** (no StaInfo/List).

### `getConnectedDevices` roto
`zoui.dashboard getConnectedDevices` necesita `nmap` (ausente en el firmware) → no
funciona. Usar `getWiFiStaInfo` por banda.

### cositas del router (busybox viejo)
- **No hay `python3`** ni `od` → parseá con `grep`/`sed` o del lado de la PC.
- **No hay binario `chpasswd`** → usar `ubus call zoui.account chpasswd` (campo `zincode`).
- busybox `passwd` necesita tty → `printf '%s\n%s\n' "$P" "$P" | passwd root` por ssh.
- `openssl` SÍ está (1.1.1o): `openssl passwd -1 -salt <salt> <pass>` para MD5-crypt.
- `/proc/sys/kernel/random/uuid` sí existe (generar tokens).
- uhttpd **no pasa headers custom** al CGI como `HTTP_X_*` confiablemente → mandá tokens
  por el body también.

## 7.2 Trampas de las herramientas (no del firmware)

### Redacción de secretos en comandos de terminal (`***`)
Algunas herramientas/agentes de terminal **reescriben a `***` los valores de campos JSON
llamados `password`** antes de ejecutar el comando — y **traen asignaciones de variables**
usadas ahí (`PW=*** + printf '...password": "%s"...' "$PW"` sale como `***`). Esto
provocó bugs fantasma reales:

- Un `chpasswd` ejecutado vía una herramienta así dejó la password de `admin` web
  literalmente `***` (crypt(`***`) = hash real — no es colisión).
- Tests de un login con `password":"<x>"` llegaban como `***` → "el login acepta cualquier
  cosa" era un espejismo.

**El campo `zincode` NO está en esa lista** → los `chpasswd` armados con variables
(`P=***; ubus call zoui.account chpasswd "{...\"zincode\":\"$P\"}"`) pasan intactos.

**Defensas:** verificar comparaciones con **booleanos** (`[ "$A" = "$B" ] && echo OK`) —
inmunes a la reescritura; probar logins por la **ruta del navegador** (JS `value=***
no se reescribe); y desconfiar de "acepta todo" en tests de auth.

### Dos `cat` con un solo stdin ssh
`ssh host 'cat > a; cat > b' < file` deja el **segundo archivo en 0 bytes** (el stdin se
agota). **Un archivo por invocación ssh** + verificar md5 después. (Incidente real:
`/www/panel.html` vacío.)

### sed greedy para extraer JSON
El proxy `q14api` extrae `args` con un sed greedy hasta la última `}` → el campo `args`
debe ir **siempre último** en el JSON del body. Si agregás campos después de `args`, el
parseo se rompe.

### Chrome throttling en tabs de fondo
Si probás el panel con un harness de browser en tabs ocultos, Chrome throttlea
`setTimeout` (~3x más lento) → los countdowns/retries se ven lentos. Usar waits basados
en deadline (`Date.now()`), no en cadenas de sleeps.

## 7.3 Referencia rápida de API

### JSON-RPC `/zoui` (HTTP)
```
POST /zoui
{"jsonrpc":"2.0","id":1,"method":"call","params":[sessionID, object, policy, inputObj]}
```
- Sin aprovisionar: sessionID = `"0".repeat(32)` (sesión cero).
- `zoui.uiconfig/getWebConfig` es pre-auth (superficie CVE-2022-4001).
- `zoui.account/login` input: `{Optional:["from"],from:"webpage",username:"root",zincode:"<pw>"}`
  → `result[1].statusCode===9000` + `result[1].result.session_id`.

### `ubus call` (local, root, sin sesión) — lo que usa el panel
Devuelve `{statusCode:9000,statusString:"Success",result:{…}}` directo (sin wrapper
JSON-RPC); los fallos son texto plano (`Command failed: …`).

| Object.Method | Input | Resultado clave |
|---------------|-------|-----------------|
| `zoui.dashboard getModelName` | `{}` | `{ModelName:"Q14"}` |
| `zoui.dashboard getUpTime` | `{}` | segundos de uptime del sistema |
| `zoui.wifi getWiFiGeneral` | `{"Index":0}` | `result.MainAPs[{SSID,BroadcastSSID,interface,…}]` |
| `zoui.wifi getWiFiStaInfo` | `{"Index":N}` | `result.Stations[]`, `StaNum` |
| `zoui.wifi setWiFiGeneral` | payload SSID/PSK/RadioEn | escribe zwifi+wireless |
| `zoui.lan getLanDHCP` | `{}` | `DHCPEn, IPAddrStart/End, LeaseTime, ClientList:[]` |
| `zoui.system getTimeInfo` | `{}` | `ZoneName, TimeZone, SystemTimeSlot, SystemTimeOffset` |
| `zoui.system setTimeZone` | `{"ZoneName":"America/Mexico_City"}` | aplica zona |
| `zoui.system getDeviceRole` | `{}` | rol Master/Agent |
| `zoui.system setReboot` | `{}` | reinicia |
| `zoui.account chpasswd` | `{"username":"admin","zincode":"<pw>"}` | `statusCode 9000` |
| `zoui.account getusername` | `{"group":3000}` | nombres de usuarios del grupo |

> Lista completa y shapes exactos: `referencias/api-zoui.md`.

## 7.4 CVEs conocidos (firmware < 1.5.0.16)

- **CVE-2022-4001**: acceso no autenticado a funciones de API (`/zoui` con sesión cero).
- **CVE-2022-4002**: injection de comandos.
- **CVE-2022-4003**: DoS.

Implicación: **no expongas este router a internet**. En LAN, esta superficie es la que
permite el procedimiento legítimo (página de fábrica, API) — usarla solo en red propia.