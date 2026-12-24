# Q14 — Recuperación local del mesh Motorola (sin app, sin nube)

Procedimiento documentado, paso a paso, para recuperar el control total de un sistema mesh
**Motorola Q14 Mesh Wi-Fi 6E** (fabricado por Minim/Zinwell bajo licencia Motorola) después de
la muerte del cloud **MotoSync / minim.co**: la app dejó de existir, el equipo queda en una
landing "descargá la app" y no tiene panel web de administración.

Este repositorio contiene el procedimiento **realmente ejecutado y verificado en hardware**
(diciembre 2026), con scripts, el panel web propio, y el catálogo de bugs del firmware.

> ⚠️ **REGLA DE ORO — NUNCA FLASHEES OpenWRT EN ESTOS EQUIPOS.**
> Los drivers WiFi del Q14 son cerrados (`qcawificfg80211`, kernel 4.4 QSDK) y no tienen
> puerto upstream en OpenWrt. Flashear = **brick irreversible**. Todo este procedimiento
> trabaja sobre el firmware de fábrica (overlay + `uci`): un *factory reset* devuelve el
> equipo a su estado original.

> ⚠️ **Solo para equipos que son tuyos.** Este procedimiento usa endpoints de administración
> ocultos del firmware en tu propia red local. No lo uses sobre equipos de terceros.

---

## Qué logra este procedimiento

| # | Resultado | Estado |
|---|-----------|--------|
| 1 | SSH permanente (root, por clave, sobrevive reboots) | ✅ verificado |
| 2 | WiFi funcional con SSID/password propios (3 bandas) | ✅ verificado |
| 3 | Nube muerta apagada (unum + AP de onboarding) | ✅ verificado |
| 4 | Panel web local propio (con contraseña), sin app ni nube | ✅ verificado |
| 5 | Supervivencia a reboot/apagones (overlay en eMMC) | ✅ verificado |
| 6 | Mesh por cable de los 2 satélites | 📋 pasos Known, pendiente de ejecutar |
| 7 | SSIDs adicionales (IoT/invitados) y VPN | 📋 investigado, pendiente |
| 8 | Rotación de contraseñas (la de etiqueta circuló) | 📋 pendiente |

## Índice del procedimiento

| Paso | Documento | Contenido |
|------|-----------|-----------|
| 0 | [docs/00-contexto-y-seguridad.md](docs/00-contexto-y-seguridad.md) | Qué es el Q14, qué pasó, reglas de seguridad |
| 1 | [docs/01-ssh-permanente.md](docs/01-ssh-permanente.md) | Página de fábrica oculta → SSH root permanente + clave |
| 2 | [docs/02-diagnostico-inicial.md](docs/02-diagnostico-inicial.md) | Script de estado, backup de config, cómo leerlo |
| 3 | [docs/03-wifi-y-bug-del-dollar.md](docs/03-wifi-y-bug-del-dollar.md) | Cambiar SSID/password + el bug del `$` que tira las radios |
| 4 | [docs/04-apagar-la-nube.md](docs/04-apagar-la-nube.md) | Deshabilitar unum (phone-home) y el AP de onboarding |
| 5 | [docs/05-panel-web-local.md](docs/05-panel-web-local.md) | Panel web propio con portón de contraseña |
| 6 | [docs/06-mesh-por-cable-y-siguientes-pasos.md](docs/06-mesh-por-cable-y-siguientes-pasos.md) | Unir satélites por cable, SSIDs extra, VPN, rotación |
| 7 | [docs/07-bugs-conocidos-y-api.md](docs/07-bugs-conocidos-y-api.md) | Catálogo de bugs + referencia de la API zoui/ubus |

## Estructura del repositorio

```
├── README.md                  ← este archivo
├── docs/                      ← el paso a paso detallado (00–07)
├── scripts/
│   ├── q14-estado.sh          ← diagnóstico: estado completo del equipo
│   ├── q14-wifi.sh            ← WiFi: SSID+password en las 2 tiendas (con guardas)
│   ├── q14-cloudoff.sh        ← apagar nube muerta + AP onboarding
│   └── q14-panel-deploy.sh    ← desplegar el panel web en el router
├── panel/
│   ├── panel.html             ← panel web (archivo único, vanilla JS, español)
│   └── q14api                 ← proxy ubus con whitelist + portón con contraseña
└── referencias/
    ├── api-zoui.md            ← contrato de la API (JSON-RPC /zoui + ubus)
    └── ficha-equipo.md        ← plantilla para anotar los datos de tu equipo
```

## Resumen ultra-rápido (TL;DR)

```text
1. PC a la red del router (cable o WiFi q14-xxxx de la etiqueta).
2. Navegador → https://192.168.1.1/#/auth/login-factory
   → usuario root, password = la PSK WiFi de la etiqueta → "Enable SSH".
3. ssh -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa root@192.168.1.1
   (password de la etiqueta; si la automatizás, ojo con el newline — ver paso 1).
4. Instalá tu clave pública en /etc/dropbear/authorized_keys.
5. Corré scripts/q14-estado.sh (diagnóstico) y hacé backup de /etc/config.
6. Corré scripts/q14-wifi.sh (SSID+password SIN `$`, en ambas tiendas) → reboot.
7. Corré scripts/q14-cloudoff.sh (nube muerta fuera).
8. Corré scripts/q14-panel-deploy.sh → panel en https://<ip>/panel.html con contraseña.
9. (Pendiente) Unir satélites, SSIDs extra, rotar contraseñas.
```

## Principios de diseño

- **Overlay-only**: todo cambio vive en `/etc/config` (uci) o archivos nuevos en el
  filesystem overlay (ext4 en la eMMC, `upperdir=/overlay/upper`). Nada se flashea.
  Un factory reset deja el equipo como salio de fábrica.
- **Reversible**: cada paso tiene rollback documentado.
- **Verificado en hardware real**: cada comando de estos docs se ejecutó contra un Q14
  (S/N `2272-Q14-…`, firmware SW 0.5.0, Unum v2.0.0.98) y funcionó.
- **Sin secretos en el repo**: ninguna password real aparece aquí. Los scripts piden
  valores propios; la PSK de la etiqueta es pública por diseño (está en la etiqueta) pero
  **debe rotarse** después (la de este equipo circuló por soporte y debe cambiarse).

## Advertencias importantes

1. **El login del firmware tiene bloqueo anti-fuerza-bruta** (`TryItAgain`): si dice
   "Login Deny", PARÁ. No reintentes a ciegas (ver docs/00).
2. **La password WiFi no puede contener `$`** — bug del firmware que deja 2 de 3 radios
   caídas (ver docs/03). Los scripts lo validan automáticamente.
3. **Los 3 nodos salen de fábrica con la misma IP (192.168.1.1)**: habilitá SSH en uno
   a la vez, separados de los demás.
4. **El reinicio de este firmware tarda varios minutos en ser real** (shutdown lento):
   no concluyas nada por un ping rápido (ver docs/07).

## Licencia y créditos

- **Licencia: [MIT](LICENSE)** — podés usar, modificar y compartir libremente (incluso
  con uso comercial), manteniendo el aviso de copyright.
- Procedimiento y scripts: hecho a mano, verificando cada paso en el equipo.
- Fuente oficial del fabricante (plataforma): `github.com/MinimSecure/unum-sdk` (Apache-2.0).
- Proyectos comunidad que inspiraron el enfoque (solo Q11, los scripts no transfieren):
  `ramirezjhulian7/motorola-q11-freedom`, `jabeg/motorola-q11-openwrt`, `energy-x/Motorola-MH7601`.