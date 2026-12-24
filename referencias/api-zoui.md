# Referencia: contrato de API del Q14 (zoui / ubus)

Todo verificado en hardware (dic 2026) contra firmware SW 0.5.0 / Unum v2.0.0.98.

## 1. JSON-RPC sobre HTTP — `POST /zoui`

```
{"jsonrpc":"2.0","id":1,"method":"call","params":[sessionID, object, policy, inputObj]}
```

- **Sesión cero** (sin aprovisionar): `sessionID = "0".repeat(32)` (32 ceros).
- `zoui.uiconfig/getWebConfig` responde **pre-auth** (superficie CVE-2022-4001).
- Login: `zoui.account/login` con input
  `{Optional:["from"],from:"webpage",username:"root",zincode:"<pw>"}`
  → éxito: `result[1].statusCode === 9000` + `result[1].result.session_id`.
  - El campo de password se llama **`zincode`** (no `password`).
  - `from:"webpage"` es **obligatorio** (sin eso → 9003 incluso por ubus).
  - **Desde navegador originado → siempre 9003** (bug; docs/07.1). Usar curl/ubus o el
    panel propio.
- Políticas conocidas: `getWebConfig`, `login`, `enableSSHPermanent`,
  `stopWiFiSiteSurvey`, `setFactory`, `setOPMode`, `setSysMisc`, `upgradeFirmware`,
  `setReboot`.
- OEM: Zinwell ("zintech"; mDNS `router.zintech.private`; theme "motorola";
  webpageVersion 0.0.143). Puertos: 53/80/443 (+22 tras enableSSHPermanent).

## 2. `ubus call` (local, root, SIN sesión) — lo que usa el panel

Formato de respuesta: `{statusCode:9000, statusString:"Success", result:{…}}` directo
(sin wrapper JSON-RPC). Fallos = texto plano (`Command failed: …`,
`Command failed: Method not found`).

### dashboard
| Método | Input | Salida |
|--------|-------|--------|
| `getModelName` | `{}` | `{ModelName:"Q14"}` |
| `getUpTime` | `{}` | segundos (uptime del sistema) |
| `getConnectedDevices` | `{}` | **roto** (necesita nmap, ausente) |

### wifi
| Método | Input | Salida |
|--------|-------|--------|
| `getWiFiGeneral` | `{"Index":0}` | `result.MainAPs[{Index,SSID,BroadcastSSID,interface,…}]` |
| `getWiFiGuest` | `{}` | config guest |
| `getWiFiStaInfo` | `{"Index":N}` | `result.Stations[]`, `StaNum`, `AclPolicy` |
| `getWiFiMeshList` / `getWiFiMeshGeneral` | `{}` | estado de malla |
| `setWiFiGeneral` / `setWiFiGuest` | payload | escribe config (zwifi+wireless) |

### lan / dhcp
| Método | Input | Salida |
|--------|-------|--------|
| `getLanDHCP` | `{}` | `DHCPEn, IPAddrStart:"10", IPAddrEnd:"254", LeaseTime, DefGatewayAddr, ClientList:[], ReservedAddrs:[]` |
| `getLanIP` | `{}` | IP LAN |
| `dhcp ipv4leases` | — | **stub** (`{device:{}}`) — sin leases expuestos |

### system
| Método | Input | Salida |
|--------|-------|--------|
| `getDeviceRole` | `{}` | rol (Master/Agent) |
| `getTimeInfo` | `{}` | `{ZoneName,TimeZone,SystemTimeSlot,SystemTimeOffset}` |
| `getTimeZoneTable` | `{}` | `TimeZoneTable:[{zonename,timezone}]` (**minúsculas**; tabla truncada a ~2 zonas) |
| `setTimeZone` | `{"ZoneName":"America/Mexico_City"}` | aplica (nombre IANA plano) |
| `getEvent` | `{}` | eventos/log |
| `setReboot` | `{}` | reinicia |
| `enableSSHPermanent` | `{}` (con sesión) | SSH permanente |
| `SSHEn` / `ubootenv.ssh_enable` | — | flags de persistencia SSH |

### account
| Método | Input | Salida |
|--------|-------|--------|
| `chpasswd` | `{"username":"admin","zincode":"<pw>"}` | `statusCode 9000` |
| `getusername` | `{"group":3000}` | usuarios del grupo (3000=admin, 3001=user) |
| `login` | ver §1 | sesión |
| `logout` | `{"username":…}` | **roto** (`Request timed out`) |
| `create` / `delete` / `syncAccount` | — | gestión de cuentas |

## 3. Estructuras uci relevantes

- `zwifi`: `wifi0/1/2` (main, role 0), `wifi3/5` (guest, role 1), BH (role 2),
  `wifi7/ath21` (onboarding, role 3). Claves: `SSID`, `PresharedKey`, `AuthMode`,
  `EncrypType`, `RadioEn`, `Channel`.
- `wireless`: `ath0/1/2` (`ssid`, `key`, `sae_password`, `disabled`).
- `zwifi_mesh.AgentConfig`: `bh_ssid`, `bh_password` (backhaul del master en satélites).
- `zoui.system`: `MeshRole`, `OPMode`, `OPMode_Enable`, `SSHEn`, `adminPassword`.
- `network.lan`: `ipaddr` (192.168.1.1), guest en 192.168.2.1.

## 4. Backhaul de malla (BH0)

- VAP oculta en wifi2 (6 GHz), `SSID = clave = MAC de la radio2` del master
  (ej. `0C:EC:8D:D5:FD:7F`), separada del AP de clientes `ath2` (`samessid_disable=1`).
- **No tocar** al cambiar SSIDs de clientes.
- Satélite: `MeshRole=Agent` + `zwifi_mesh.AgentConfig.bh_ssid/bh_password` +
  `/etc/zoui/opmode.sh bridge` + `zw_ezmesh restarta`/`starta`.

## 5. Comandos de malla (`/bin/zw_ezmesh`)

```
zw_ezmesh start [bh_ssid key]   # controller
zw_ezmesh starta6               # agent 6G
zw_ezmesh restart               # controller (default)
zw_ezmesh restarta              # agent (default)
zw_ezmesh stop
zw_ezmesh sync                  # push config a agents
zw_ezmesh topo                  # topología
zw_ezmesh onb                   # onboarding
```

Rol por `/etc/device_is_agent` (existe → agent). Scripts de apoyo en `/etc/zoui/`:
`opmode.sh`, `ezmesh_cmd.sh`, `syncMeshToZoui.sh`, `zservice.sh` (mata dropbear si
`SSHEn=0`), `zw_mesh_monitor` (init).