# Paso 1 — SSH permanente (root, por clave, sobrevive reboots)

El Q14 sale de fábrica con **dropbear apagado** (`connection refused` en el 22) y sin
ruta `start_sshd` (esa es del Q11). Pero el OEM dejó una **puerta de técnico oculta**:
la página de fábrica `/#/auth/login-factory`, que hace *login + habilitar SSH permanente*
en un solo clic.

> ⚠️ **Uno a la vez.** Los 3 nodos salen con `192.168.1.1`. Habilitá SSH en el master
> primero; cada satélite se habilita después, Separado de los demás en la red.

## 1.1 Conectar la PC a la red del router

- Por cable al master (lo ideal), o
- Por WiFi a la red `q14-<últimos 4 de la MAC>` (password = la PSK de la etiqueta).

La PC debe quedar en `192.168.1.x` ( DHCP del router). Verificar:

```bash
ping -c 2 192.168.1.1
```

## 1.2 La página oculta de fábrica

En el navegador (aceptá el aviso del certificado autofirmado):

```
https://192.168.1.1/#/auth/login-factory
```

- **Account:** `root`
- **Password:** la **PSK WiFi de la etiqueta** (el firmware de fábrica hace `passwd root`
  con ese mismo PSK — verificado en el equipment).

Click **Login** → debe aparecer "**SSH Enable**".

> ⚠️ **Si dice "Login Deny": PARÁ.** El contrato de login tiene contador de bloqueo
> (`TryItAgain`). No reintentes con otras contraseñas a ciegas — podés dejar el login
> bloqueado. Verificá que estés usando la PSK exacta de la etiqueta.

### Alternativa: consola del navegador (F12 → Console)

Si preferís ver los JSON exactos (o la página no renderiza), pegá esto en la consola de
`https://192.168.1.1` (reemplazá `<PSK_ETIQUETA>`; **un solo intento**):

```javascript
const T="https://192.168.1.1", PW="<PSK_ETIQUETA>", Z="0".repeat(32);
const rpc=async(sid,obj,policy,input)=>{
  const body=JSON.stringify({jsonrpc:"2.0",id:1,method:"call",params:[sid,obj,policy,input]});
  const r=await fetch(T+"/zoui",{method:"POST",headers:{"Content-Type":"application/json"},body});
  const txt=await r.text(); console.log(`RPC ${obj}.${policy} -> ${r.status}:`,txt.slice(0,700));
  try{return JSON.parse(txt);}catch(e){return null;}
};
(async()=>{
  // 1) API sin auth (CVE-2022-4001): el device responde a llamadas con sesión cero
  await rpc(Z,"zoui.uiconfig","getWebConfig",{});
  // 2) login root (UN solo intento — ver TryItAgain)
  const lg=await rpc(Z,"zoui.account","login",{Optional:["from"],from:"webpage",username:"root",zincode:PW});
  let sid=null;
  try{
    const r1=lg && lg.result && lg.result[1];
    if(r1 && r1.statusCode===9000){ sid=r1.result.session_id; console.log("LOGIN OK session:",sid); }
    else { console.log("LOGIN FAIL:",JSON.stringify(r1).slice(0,400)); console.log("== PARAR: no reintentar =="); return; }
  }catch(e){ console.log("parse fail",e); return; }
  // 3) SSH permanente
  await rpc(sid,"zoui.system","enableSSHPermanent",{});
  console.log("== ahora: ssh root@192.168.1.1 ==");
})();
```

Qué hace `enableSSHPermanent`: pone `zoui.ubootenv.ssh_enable=1` **y** `zoui.system.SSHEn=1`
(los dos; si uno queda en 0, `zservice.sh` mata dropbear en cada arranque) y escribe la
config de dropbear en la flash → **sobrevive reboots y traslados**.

## 1.3 Primera conexión SSH

```bash
ssh -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa root@192.168.1.1
```

- Password: la PSK de la etiqueta.
- Las opciones `+ssh-rsa` son necesarias: el dropbear viejo solo ofrece `ssh-rsa` y los
  OpenSSH modernos lo desactivan por defecto.
- Vas a ver el banner BusyBox y `root@Q14-<xxxx>:~#`.

> **Trampa con automatización de password:** `sshpass` y los scripts `SSH_ASKPASS` que
  usan `echo` **fallan** (rechazan la password): `echo` agrega un `\n` final y este
  dropbear lo compara tal cual. Si tenés que automatizar, el truco es
  `printf '%s' "$PW"` (sin newline). Lo interactivo funciona siempre. Por eso el paso
  siguiente instala clave pública y listo.

## 1.4 Instalar tu clave pública (acceso sin password)

Desde la PC (si ya tenés `~/.ssh/id_rsa.pub`; si no, `ssh-keygen -t ed25519 -N ""`):

```bash
cat ~/.ssh/id_rsa.pub | ssh -oHostKeyAlgorithms=+ssh-rsa \
  -oPubkeyAcceptedAlgorithms=+ssh-rsa root@192.168.1.1 \
  'mkdir -p /etc/dropbear; touch /etc/dropbear/authorized_keys; \
   grep -qF "$(cat -)" /etc/dropbear/authorized_keys 2>/dev/null || true; \
   cat >> /etc/dropbear/authorized_keys; \
   chmod 700 /etc/dropbear; chmod 600 /etc/dropbear/authorized_keys; echo KEY_ADDED'
```

(Si te pide password una última vez: la de la etiqueta. Versión short-and-sweet: entrar
interactivamente y pegar la clave en `vi /etc/dropbear/authorized_keys`.)

Verificar acceso por clave (no debe pedir password):

```bash
ssh -i ~/.ssh/id_rsa -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa \
  -oBatchMode=yes root@192.168.1.1 'echo KEY_AUTH_OK'
```

> Las claves viven en `/etc/dropbear/` (overlay, persistente). El directorio debe ser
> `700` y el archivo `600` o dropbear las ignora.

## 1.5 Verificar persistencia

```bash
ssh ... root@192.168.1.1 'uci get zoui.system.SSHEn; uci get zoui.ubootenv.ssh_enable; uci show dropbear | head'
```

Ambos valores deben ser `1`. Con eso, SSH sobrevive cualquier reinicio (verificado: el
acceso por clave sigue después de reboots y apagones).

## 1.6 Repetir en los satélites (más adelante)

Cada satélite: encenderlo **separado** de los demás → conectar a su WiFi `q14-<xxxx>` →
`/#/auth/login-factory` → root + PSK de **su** etiqueta → instalar la misma clave pública.
(El master los va a necesitar por SSH para armar la malla — ver docs/06.)

## Rollback de este paso

```bash
ssh ... root@192.168.1.1 'uci set zoui.system.SSHEn=0; uci set zoui.ubootenv.ssh_enable=0; uci commit; rm -f /etc/dropbear/authorized_keys'
```

(Deja SSH otra vez como de fábrica: apagado.)