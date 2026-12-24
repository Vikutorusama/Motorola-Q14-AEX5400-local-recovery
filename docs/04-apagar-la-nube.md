# Paso 4 — Apagar la nube muerta

El Q14 trae dos cosas que hablan con la nube muerta (minim.co) y un AP de onboarding de
la app: neither sirve ya, y consumen recursos + generan logs de error. Se apagan sin
flashear nada.

## 4.1 Qué se apaga

| Componente | Qué es | Cómo se apaga |
|------------|--------|---------------|
| `unum`, `unum-support`, `unum-updater` | Agente de nube (phone-home a minim.co, updates, telemetría) | `/etc/init.d/<s> disable && stop` |
| AP de onboarding `minim-<mac>` | VAP `zwifi.wifi7` / `wireless.ath21` (role 3) que la app usaba para emparejar | `RadioEn=0` + `disabled=1` |

> El agente unum de todos modos no corre en equipos sin aprovisionar, pero deshabilitar
> sus inits es para **permanencia** (que no intente nada tras un reboot/traslado) y para
> que el LED deje de "buscar nube".

## 4.2 Script

[`scripts/q14-cloudoff.sh`](../scripts/q14-cloudoff.sh) hace todo y verifica:

```bash
ssh -i ~/.ssh/id_rsa -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa \
  root@192.168.1.1 'sh -s' < scripts/q14-cloudoff.sh
```

Salida esperada (verificada):

```
== DESHABILITAR unum (nube muerta) ==
  unum: disable ok
  unum: stop ok
  unum-support: disable ok
  ...
rc.d unum links: (vacio=deshabilitado)
WiFi intacto: ath0.ssid=<TU_SSID> ...
CLOUD_OFF_SET
```

## 4.3 Verificación manual

```bash
ssh ... root@192.168.1.1 'ls /etc/rc.d/ | grep -i unum; ps w | grep [u]num | wc -l; uci get zwifi.wifi7.RadioEn'
```

- Sin links `S*unum*` en rc.d.
- 0 procesos unum.
- `wifi7.RadioEn` = `0` (el AP `minim-*` ya no emite).

## 4.4 Opcional: más agresivo

Si querés certeza absoluta de que unum no corre:

```bash
ssh ... root@192.168.1.1 'mv /usr/bin/unum /usr/bin/unum.disabled'
```

(Reversible con `mv` de vuelta. No es necesario para el procedimiento.)

## 4.5 Rollback

```bash
ssh ... root@192.168.1.1 'for s in unum unum-support unum-updater; do /etc/init.d/$s enable; done; uci set zwifi.wifi7.RadioEn=1; uci commit zwifi'
```