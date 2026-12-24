# Publicar este repo en GitHub

Esta carpeta **ya es un repositorio git completo** (rama `main`, con historia). Está
limpia de secretos (passwords y datos identificadores son placeholders). Para subirla a
GitHub tenés dos vías; elegí una.

> Recomendación: crealo **Privado** — el contenido incluye detalles de firmware/CVEs y
> trampas específicas de tu equipo. Si querés compartirlo con la comunidad, revisá antes
> `docs/07` y `referencias/`.

## Opción A — con `gh` CLI (la más rápida)

```bash
# 1. Instalá gh si no lo tenés (macOS):  brew install gh
gh auth login            # seguí el asistente (browser o token)

# 2. Desde esta carpeta:
cd q14-local-recovery
gh repo create q14-local-recovery --private --source . --push
```

Eso crea el repo (privado), conecta el remote y sube todo en un comando.

## Opción B — manual (git + token, sin gh)

1. En GitHub → **New repository** → nombre `q14-local-recovery` → **Private** →
   **NO** marques "Add a README" (ya existe) → Create.
2. Copiá la URL del repo (ej. `https://github.com/TU_USUARIO/q14-local-recovery.git`).
3. Desde esta carpeta:

```bash
cd q14-local-recovery
git remote add origin https://github.com/TU_USUARIO/q14-local-recovery.git
git push -u origin main
```

- Si te pide usuario/password: GitHub ya **no** acepta la password de la cuenta; usá un
  **Personal Access Token** como password (GitHub → Settings → Developer settings →
  Personal access tokens → Tokens (classic) → scope `repo`).
- Evitás tipearlo cada vez con un credential helper:
  `git config --global credential.helper osxkeychain` (macOS) o `cache --timeout=3600`.

## Detalle del autor de los commits

Los commits de este repo usan un email *noreply* de GitHub:

```
Victor Arriola Caballero <victorarriolacaballero@users.noreply.github.com>
```

Si tu usuario de GitHub es otro y querés que los commits queden "tls a tu cuenta", antes
de pushear (o después con `git commit --amend --reset-author` / `git rebase`):

```bash
git config user.name  "TU_NOMBRE"
git config user.email "TU_ID+TU_USUARIO@users.noreply.github.com"
```

## Qué adentro

- `README.md` — índice + TL;DR + reglas de oro.
- `docs/00…07` — el paso a paso detallado (contexto/seguridad, SSH, diagnóstico, WiFi +
  bug del `$`, nube muerta, panel web, mesh/pendientes, bugs + API).
- `scripts/` — `q14-estado.sh`, `q14-wifi.sh`, `q14-cloudoff.sh`, `q14-panel-deploy.sh`.
- `panel/` — `panel.html` + `q14api` (el panel web con portón).
- `referencias/` — `api-zoui.md` + `ficha-equipo.md`.

## Verificación rápida después de clonar/pushear

```bash
git log --oneline                          # debe mostrar el commit inicial
ls docs scripts panel referencias
# Revisá que no se cuele ninguna password real tuya (usá tu propia cadena, no la de ejemplo):
grep -rn "TU_PASSWORD_REAL" . && echo "↑ limpiá esto" || echo "sin secretos ✓"
```