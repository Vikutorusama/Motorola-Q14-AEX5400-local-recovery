# Paso 0 — Contexto y seguridad

## Qué es el Motorola Q14

El **Q14 Mesh Wi-Fi 6E** es un kit de malla doméstica (3 nodos típicamente: 1 master +
2 satélites) vendido bajo marca Motorola pero **fabricado por Minim/Zinwell** ("moto sync –
POWERED BY MINIM"). Datos técnicos verificados:

| Campo | Valor |
|-------|-------|
| OEM real | Zinwell ("zintech", mDNS `router.zintech.private`) |
| Plataforma | OpenWrt Chaos Calmer 15.05.1, kernel 4.4 (QSDK Qualcomm), armv7l |
| Agente de nube | `/usr/bin/unum` (config en `/etc/unum/`), llama a minim.co |
| WiFi | Tri-banda: 2.4 GHz + 5 GHz + 6 GHz (WiFi 6E), drivers QCA cerrados |
| Backhaul de malla | VAP oculta `BH0` en 6 GHz, SSID = clave = MAC de la radio |
| API | JSON-RPC en `POST /zoui` + `ubus` local (daemon `zoui`) |
| Servicios de red | uhttpd (80/443), dropbear SSH (22, **apagado de fábrica**) |
| S/N de fábrica | formato `2272-Q14-xx-xxxx` (la etiqueta lo trae) |
| Password de fábrica | **la PSK WiFi de la etiqueta** es la password de `root` |

## Qué pasó (el problema)

El cloud **MotoSync (minim.co) murió**: la app ya no se puede usar y el equipo, diseñado
para Aprovisionarse a través de ella, queda atrapado en una landing "descargá la app
MotoSync" **sin ningún panel de administración web**. El login web vestigial existe
(`/#/auth/login`) pero:

1. El tema "motorola" **esconde el formulario** (renderiza la tarjeta de descarga; el
   `<router-view>` del form tiene `v-show=false` — parcheable, ver docs/05).
2. Aunque entres, **no hay dashboard**: las rutas `/app/*` y `/admin/*` no existen en el
   bundle (la SPA es `routes: [].concat(V=[], [wildcard→login])` — literalmente no trae
   panel).
3. El login de navegador está roto además por otro bug (código 9003, ver docs/07).

Conclusión: **no hay UI oficial que rescatar**. La ruta es tomar control por los
endpoints de administración que el OEM dejó en el firmware (SSH de fábrica oculto + API
`zoui`/`ubus`) y construir un panel propio.

## Por qué NO se flashea OpenWrt (regla dura)

- Los drivers WiFi del Q14 (`qcawificfg80211`, QSDK kernel 4.4) son **cerrados** y no
  tienen puerto upstream/driver libre en OpenWrt mainline.
- No hay forma de subir las radios con un firmware alternativo → **brick irreversible**
  (ni se puede volver al stock sin desoldar la eMMC).
- Los equipos tienen CVEs conocidos (CVE-2022-4001/4002/4003, firmware < 1.5.0.16) —
  tentadores para "explotarlos", pero innecesarios: **no hace falta exploits**, los
  endpoints de administración legítimos del OEM alcanzan (y este equipo es tuyo, en tu
  LAN — la amenaza real es la nube muerta, no un atacante).

Todo el procedimiento trabaja en el **overlay** del firmware stock:

- `/etc/config/*` vía `uci` → persistente en la flash (sobrevive reboots y apagones).
- Archivos nuevos (panel, CGI) → `/www` y `/www/cgi-bin`, que son del overlay ext4 de la
  eMMC (`upperdir=/overlay/upper`, partición `mmcblk0p9`) → persistentes.
- `/tmp` es tmpfs → efímero (ahí vive el token del panel; se limpia al reboot, correcto).
- **Factory reset** → devuelve el equipo a estado de fábrica (incluye borrar el panel).

## Reglas de seguridad (leer antes de empezar)

1. **Login con bloqueo `TryItAgain`**: el contrato de login del firmware trae un contador
   de bloqueo. Si una tentativa responde `Login Deny` / `TryItAgain:30`, **PARÁ y no
   reintentes** — podés dejar el login bloqueado. Un solo intento a la vez, con la
   password correcta (la de la etiqueta para `root`).
2. **La password WiFi NUNCA con `$`**: bug del firmware que deja las radios 2.4/5 GHz
   caídas (docs/03). Alfanumérico es lo más seguro.
3. **No tocar `BH0`** (la VAP del backhaul de malla) al cambiar SSIDs de clientes.
4. **Los 3 nodos comparten `192.168.1.1` de fábrica**: habilitá SSH en **uno a la vez**,
   cada uno separado de los demás (si los encendés juntos en la misma red, se pisan las IP).
5. **Backup antes de tocar**: `cp -a /etc/config/. /root/cfg-backup-01/` (docs/02).
6. **Rotar contraseñas al final**: la PSK de la etiqueta es "pública" (viene impresa y se
   usó en todo el proceso). Al terminar, cambiá root + WiFi + web admin.
7. **Panel local = solo LAN**: uhttpd no expone WAN (y la WAN queda sin IP hasta conectar
   el módem). No expongas el router a internet con este firmware (CVEs conocidos).

## Qué vas a necesitar

- Una PC en la red del router (cable Ethernet ideal, o WiFi `q14-<xxxx>` de la etiqueta).
- Un navegador moderno.
- Un cliente SSH (OpenSSH clásico; en Windows, Git Bash o WSL funcionan).
- ~45 minutos por nodo (el primero es el más largo).
- Los datos de la etiqueta del master: S/N, MAC, **PSK WiFi** (= password de root).