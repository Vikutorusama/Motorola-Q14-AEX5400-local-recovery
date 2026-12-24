# Paso 3 — WiFi: cambiar SSID/password (y el bug del `$`)

## 3.1 Las DOS tiendas de WiFi

El firmware guarda la config WiFi en **dos lugares** y lee de ambos. Si cambiás solo uno,
las radios levantan con configs mezcladas (síntoma: SSID viejo en una banda, nuevo en
otra, o radios que no levantan):

| Tienda | Claves | Quién la usa |
|--------|--------|--------------|
| `zwifi` | `wifi0/1/2.SSID`, `.PresharedKey`, `.AuthMode`, `.EncrypType`, `.RadioEn`, `.Channel` | daemon zoui / gestionado por la app |
| `wireless` | `ath0/1/2.ssid`, `.key`, `.sae_password` (WPA3) | hostapd / drivers QCA |

**Regla: cambiar SIEMPRE las dos y hacer `uci commit` de las dos.**

## 3.2 ⚠️ EL BUG DEL `$` (leer antes de poner una password)

**Bug verificado en hardware (dic 2026):** si la PSK (`PresharedKey` / `key` /
`sae_password`) contiene un **`$`**, el Q14 deja caer las radios 2.4 y 5 GHz en el
arranque:

- `ath0`/`ath1` (WPA2/WPA3 mixto, generadas por `wpa_passphrase`) **no levantan nunca**.
- `logread` se inunda con:
  ```
  enable_qcawifi(wifi0/wifi1): Failed to set up hostapd for interface ath0/ath1
  wpa_ctrl_open: No such file
  ol_ath_wifi_ssr: SSR event N
  ```
- La radio 6 GHz (`ath2`, SAE puro) y el backhaul `BH0` **NO** se ven afectados.
- El archivo generado `/var/run/hostapd-athX.conf` muestra la passphrase **correcta** —
  el bug está en el manejo passphrase→PMK del firmware, NO en la generación de config.
  **No te dejes engañar por un conf que se ve bien.**
- **Un reboot completo NO lo arregla** — solo cambiar la password (sacar el `$`) lo
  rescata.

**Diagnóstico diferencial:** tras cambiar PSK, `ath0`/`ath1` caídas + `ath2`/`BH0` vivas +
esos logs → sospechá `$` (u otro metacarácter especial; alfanumérico es lo probado seguro).
Ojo: un burst de SSR en el arranque (~94–126 s) también pasa en arranques **sanos** y se
recupera solo; el bug es cuando ath0/ath1 quedan *permanentemente* abajo con esos logs.

## 3.3 Cambiar SSID + password (script)

Editá [`scripts/q14-wifi.sh`](../scripts/q14-wifi.sh) (SSID y PASS al inicio) y ejecutalo:

```bash
ssh -i ~/.ssh/id_rsa -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa \
  root@192.168.1.1 'sh -s' < scripts/q14-wifi.sh
```

El script:

1. **Valida que la password no lleve `$`** (y avisa si la lleva — sale sin cambiar nada).
2. Setea `zwifi.wifi0/1/2` (SSID + PresharedKey).
3. Setea `wireless.ath0/1/2` (ssid + key + sae_password).
4. `uci commit zwifi && uci commit wireless`.
5. Imprime lo seteado para verificación.

> El script NO toca `BH0` ni las VAPs de guest/onboarding (role 1/2/3).

## 3.4 Reboot y verificación

```bash
ssh ... root@192.168.1.1 'reboot'
```

> ⚠️ **El shutdown de este firmware tarda varios minutos en ser real.** Ping/SSH/md5
> siguen respondiendo durante la fase previa. No concluyas "no reinició" por un ping
> rápido: verificá `/proc/uptime` reseteado y `logread | head` ("Booting Linux") —
> ver docs/07.

Esperar ~4–5 minutos (el WiFi tarda en estabilizar) y verificar:

```bash
ssh ... root@192.168.1.1 'iw dev 2>/dev/null | grep -E "ssid|Interface" | head -20'
```

Las tres interfaces `ath0/ath1/ath2` deben listar el SSID nuevo. Y desde una client:
el WiFi nuevo debe estar visible y dejar conectar.

## 3.5 Si se rompió (rollback)

```bash
ssh ... root@192.168.1.1 'cp -a /root/cfg-backup-01/. /etc/config/ && sync && sync && reboot'
```

(Verificado: todas las VAPs vuelven, incluido BH0.)

## 3.6 Passwords recomendadas

- **Sin `$`** (bug 3.2). Alfanumérico, ≥12 caracteres.
- Evitar metacaracteres de shell en general (`$`, comillas, backslash, `!` en histórico)
  por las dudas — el firmware los pasa por varias capas.
- Como la PSK de la etiqueta se usó durante todo el proceso, **esta es la momento de
  poner una propia** (y rotar root al final, docs/06).