# Spoti-Yt-Downloader

Script para descargar música desde **YouTube** y **Spotify** como archivos de audio (MP3 por defecto), con metadatos y carátula incrustados.

- En **YouTube** descarga el audio directamente con `yt-dlp`.
- En **Spotify** lee los datos de la canción, playlist o álbum y busca/descarga el audio equivalente en YouTube con `spotdl`.
- Incluye **menú interactivo**, vista previa de canciones y confirmación antes de descargar.
- Las herramientas pesadas se descargan solas en `bin/` la primera vez. **No hace falta `sudo`** para usar el script.

## Cómo funciona

Al ejecutarlo sin argumentos abre primero el **menú de origen**:

```
=====================================================
                 DESCARGAR MÚSICA
=====================================================
  ¿De dónde quieres descargar?

  1) YouTube
  2) Spotify    (lee la canción/playlist y baja el audio de YouTube)
  0) Salir
-----------------------------------------------------
Elige el origen [0-2]:
```

Después elige el **modo**:

```
=====================================================
            DESCARGAR MÚSICA — YouTube
=====================================================
  1) Una sola canción por link   (ignora listas, mixes y radios)
  2) Playlist completa            (descarga todas las canciones)
  0) Salir
-----------------------------------------------------
Elige una opción [0-2]:
```

1. Pegas uno o varios links (uno por línea).
2. El script muestra la **lista de canciones** y el total. Todavía no descarga nada.
3. Pregunta `¿Descargar? [s/N]:`.
   - Solo descarga si escribes `s` (o `si`/`sí`/`y`/`yes`).
   - Cualquier otra cosa, o Enter, cancela sin crear la carpeta ni descargar nada.
4. Guarda los archivos en `./canciones` (en la carpeta desde donde ejecutas el script).

### Modos

- **Una sola canción por link**: descarga una canción por cada link pegado. En YouTube ignora cualquier lista, mix o radio (`&list=...`) que venga en el link. En Spotify solo acepta links de canciones (`/track/...`).
- **Playlist completa**:
  - YouTube: descarga toda la playlist si pegas el link de la lista o el de un video que esté dentro de ella.
  - Spotify: descarga toda la playlist o el álbum completo. También puedes pegar links de canciones sueltas.

En listas largas la vista previa muestra hasta las **primeras 100 canciones**. Si confirmas, se descarga la lista completa. En Spotify la vista previa indica además el total real de canciones.

### YouTube

- Por defecto descarga **solo la canción** del link, aunque el link venga dentro de una lista, radio o mix (`&list=...`).
- Para descargar una playlist completa hay que usar `-p` o la opción 2 del menú.
- Si pegas un link que es solo de una playlist en modo canción, el script avisa y no descarga nada.
- Usa `--embed-metadata` y `--embed-thumbnail`: el archivo queda con título, artista y carátula.

### Spotify: cómo funciona realmente

Spotify no permite descargar su audio directamente porque está protegido con DRM. Por eso el script funciona así:

1. Lee los datos de la canción, playlist o álbum desde Spotify (título, artistas, duración, orden y total).
2. Te muestra la lista y pide confirmación.
3. Con `spotdl`, busca el audio equivalente en YouTube y lo convierte al formato elegido, escribiendo los metadatos y la carátula de Spotify.

Detalles importantes:

- Se admiten links de **canción** (`/track/...`), **playlist** (`/playlist/...`) y **álbum** (`/album/...`). También funciona con `/intl-es/...` y con URIs `spotify:track:...`.
- En modo "una sola canción por link" solo se aceptan canciones; si pegas una playlist o un álbum, avisa.
- La coincidencia depende de lo que encuentre en YouTube. Si una canción no aparece o falla, se avisa y se continúa con las demás.
- No hace falta cuenta de Spotify para listas públicas.
- No mezcles links de YouTube y de Spotify en la misma ejecución: hazlo por separado o usa el menú.
- Formatos disponibles para Spotify: `mp3`, `m4a`, `opus`, `vorbis` (se guarda como `.ogg`), `flac` y `wav`.
- La opción `-b/--navegador` (cookies del navegador) solo aplica a YouTube.
- Es una vía no oficial: si Spotify cambia algo, ejecuta `./descargar-musica.sh --actualizar` para actualizar `spotdl`.

## Qué hay que instalar en cada computadora

El script está pensado para **Linux** (`x86_64`/`amd64` o `arm64`/`aarch64`). En **Windows** se puede usar **WSL** (Ubuntu dentro de Windows). No está probado en macOS de forma nativa.

### 1. Requisitos del sistema (una sola vez por computadora)

Necesitas:

| Requisito | Para qué | ¿Obligatorio? |
|---|---|---|
| `bash` | Ejecutar el script | Sí (viene en Linux) |
| `curl` o `wget` | Descargar las herramientas la primera vez | Sí (al menos uno) |
| `tar` | Descomprimir `ffmpeg` | Sí |
| `unzip` | Descomprimir Deno | Sí (si falta, se intenta con `python3`) |
| `python3` + `venv` | Leer Spotify e instalar `spotdl` | Solo si vas a usar Spotify |
| Conexión a internet | Descargar herramientas y música | Sí |

En **Ubuntu / Debian / Linux Mint / WSL Ubuntu**:

```bash
sudo apt update
sudo apt install -y git curl tar unzip python3 python3-venv
```

> `python3` y `python3-venv` solo son necesarios para Spotify, pero conviene instalarlos desde el principio. En otras distribuciones (Fedora, Arch, etc.) instala los paquetes equivalentes: `git`, `curl`, `tar`, `unzip`, `python3` y el paquete de `venv` de Python.

No hace falta instalar `yt-dlp`, `ffmpeg` ni `deno` a mano: el script los descarga en su propia carpeta `bin/`.

### 2. Clonar el repositorio

Se recomienda tener una carpeta padre para todos tus repositorios de GitHub, por ejemplo `~/git_tools`, y clonar cada proyecto dentro:

```bash
mkdir -p ~/git_tools
cd ~/git_tools
git clone https://github.com/Alex0205-del/Spoti-Yt-Downloader.git
cd Spoti-Yt-Downloader

# Asegurar permiso de ejecución (normalmente Git ya lo conserva)
chmod +x descargar-musica.sh
```

Así queda organizado:

```text
~/git_tools/                  # carpeta padre con todos tus clones de GitHub
└── Spoti-Yt-Downloader/      # este repositorio
    ├── descargar-musica.sh
    ├── README.md
    ├── .gitignore
    ├── bin/
    └── canciones/
```

### 3. Primera ejecución (descarga automática de herramientas)

```bash
./descargar-musica.sh
```

La primera vez descarga lo que falte dentro de `bin/` (junto al script). Según el uso:

| Herramienta | Se descarga en | Para qué sirve | Tamaño aproximado |
|---|---|---|---|
| `yt-dlp` | `bin/yt-dlp` | Descargar audio de YouTube | ~40 MB |
| `ffmpeg` y `ffprobe` | `bin/ffmpeg`, `bin/ffprobe` | Convertir formato y incrustar carátula | ~150 MB entre ambos |
| `deno` | `bin/deno` | Motor JavaScript que YouTube necesita | ~95 MB |
| `spotdl` | `bin/spotdl-venv/` | Descargar audio de Spotify vía YouTube | ~200 MB |

- Las herramientas de YouTube (`yt-dlp`, `ffmpeg`, `deno`) ocupan unos **300 MB** y se descargan la primera vez que ejecutes el script.
- `spotdl` se instala automáticamente la primera vez que elijas **Spotify** (o pases un link de Spotify). Crea un entorno virtual de Python en `bin/spotdl-venv/`.
- Todo se guarda dentro de `bin/`, sin tocar el sistema y sin `sudo`.
- Hace falta conexión a internet para la primera instalación.

### 4. Ejecutar

Desde la carpeta del proyecto:

```bash
./descargar-musica.sh
```

O desde cualquier otra carpeta usando la ruta completa:

```bash
cd ~/Musica
~/git_tools/Spoti-Yt-Downloader/descargar-musica.sh
```

Las canciones se guardan por defecto en `./canciones` **de la carpeta desde donde ejecutas el script**. En el ejemplo anterior se guardarían en `~/Musica/canciones`.

## Ejemplos de uso

```bash
# Menú interactivo (recomendado)
./descargar-musica.sh

# YouTube: una canción por link (luego pide confirmación)
./descargar-musica.sh "https://www.youtube.com/watch?v=XXXXXXXXXXX"
./descargar-musica.sh "https://youtu.be/AAA" "https://youtu.be/BBB"

# YouTube: playlist completa sin pasar por el menú
./descargar-musica.sh -p "https://www.youtube.com/playlist?list=XXXXXXXX"

# YouTube: varias canciones desde un archivo (un link por línea)
./descargar-musica.sh -l links.txt

# Spotify: detecta el origen por el link
./descargar-musica.sh "https://open.spotify.com/track/XXXXXXXXXXX"
./descargar-musica.sh -p "https://open.spotify.com/playlist/XXXXXXXXXXX"
./descargar-musica.sh -p "https://open.spotify.com/album/XXXXXXXXXXX"

# Elegir formato y calidad
./descargar-musica.sh -f m4a -c 192K "https://open.spotify.com/track/XXXXXXXXXXX"

# Guardar en otra carpeta
./descargar-musica.sh -o ~/Musica "https://youtu.be/XXXXXXXXXXX"

# Sin preguntar confirmación (para automatizar; igualmente muestra la lista)
./descargar-musica.sh -y "https://youtu.be/XXXXXXXXXXX"

# Forzar el origen sin mostrar el menú de origen
./descargar-musica.sh --spotify "https://open.spotify.com/track/XXXXXXXXXXX"
./descargar-musica.sh --youtube "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

> No pegues un link suelto en la terminal sin `./descargar-musica.sh` delante: `zsh` intentaría ejecutarlo como comando y daría `no such file or directory`. Pásalo entre comillas como argumento o pégalo cuando el script te lo pida.

## Opciones

| Opción | Qué hace |
|---|---|
| `-o, --carpeta DIR` | Cambia la carpeta de salida (por defecto `./canciones` en el directorio actual) |
| `-f, --formato FMT` | `mp3` (defecto), `m4a`, `aac`, `opus`, `vorbis`, `flac`, `wav`, `alac` o `best`. En Spotify: `mp3`, `m4a`, `opus`, `vorbis`, `flac` o `wav` |
| `-c, --calidad CALIDAD` | Calidad del audio (defecto `320K`; ej. `192K`, `128K`) |
| `-p, --playlist` | Descarga toda la playlist (o álbum en Spotify) si el link es una lista |
| `--youtube` | Fuerza el origen YouTube sin mostrar el menú de origen |
| `--spotify` | Fuerza el origen Spotify sin mostrar el menú de origen |
| `-y, --si` | No pide confirmación (muestra la lista y descarga directa) |
| `-l, --lista ARCHIVO` | Archivo de texto con un link por línea (`#` = comentario) |
| `-x, --forzar` | Vuelve a descargar aunque el archivo ya exista |
| `-b, --navegador NAV` | Usa cookies de `firefox`, `chrome`, `chromium`, `brave`, `edge`... si YouTube pide iniciar sesión o dice que "no eres un robot". Solo YouTube |
| `-a, --actualizar` | Actualiza `yt-dlp` (y `spotdl` si está instalado) |
| `-h, --ayuda` | Muestra la ayuda completa |

Detalles:

- Formato por defecto: **MP3 a 320 kbps**.
- Si el archivo ya existe, se omite; usa `-x` para reemplazarlo.
- Los links repetidos se descartan.
- En Spotify, `aac`, `alac` y `best` no están disponibles; el script te lo indica antes de descargar.
- Si YouTube bloquea la descarga, prueba con `-b firefox` (con el navegador cerrado) o actualiza con `--actualizar`.

## Archivos y carpetas

```
~/git_tools/                  # carpeta padre con todos tus clones de GitHub
└── Spoti-Yt-Downloader/      # este repositorio
    ├── descargar-musica.sh   # Script principal (esto sí se sube a GitHub)
    ├── README.md             # Esta guía
    ├── .gitignore            # Excluye bin/ y canciones/ del repositorio
    ├── bin/                  # Herramientas descargadas automáticamente (NO se sube)
    │   ├── yt-dlp
    │   ├── ffmpeg
    │   ├── ffprobe
    │   ├── deno
    │   ├── spotdl-venv/      # Python + spotdl (solo si se usa Spotify)
    │   └── spotdl-patch/
    └── canciones/            # Tus descargas (NO se sube)
```

`bin/` y `canciones/` están en `.gitignore` porque pesan mucho y son propios de cada computadora. En cada equipo nuevo se crean/descargan solos al ejecutar el script.

## Cómo se instala en otra computadora (resumen)

1. Instala los requisitos del sistema (en Ubuntu/Debian/WSL):
   ```bash
   sudo apt update && sudo apt install -y git curl tar unzip python3 python3-venv
   ```
2. Crea tu carpeta padre y clona el repositorio dentro (o copia la carpeta del proyecto sin `bin/` ni `canciones/`):
   ```bash
   mkdir -p ~/git_tools
   cd ~/git_tools
   git clone https://github.com/Alex0205-del/Spoti-Yt-Downloader.git
   cd Spoti-Yt-Downloader
   chmod +x descargar-musica.sh
   ```
3. Ejecuta:
   ```bash
   ./descargar-musica.sh
   ```
4. La primera vez espera a que se descarguen las herramientas en `bin/`. Si eliges Spotify, la primera vez instalará `spotdl` (unos 200 MB adicionales).

Si copias también la carpeta `bin/` desde otro equipo Linux de la misma arquitectura, no hay que volver a descargar nada. Si es de otra arquitectura o está rota, el script lo detecta y reinstala lo necesario. Si copias solo `descargar-musica.sh` y `README.md`, también funciona: todo se descarga solo.

## Solución de problemas

| Problema | Solución |
|---|---|
| `permiso denegado` al ejecutar `./descargar-musica.sh` | Ejecuta `chmod +x descargar-musica.sh` |
| `zsh: no such file or directory: https://...` | Pegaste el link suelto; usa `./descargar-musica.sh "LINK"` o pégalo cuando el script lo pida |
| YouTube dice "no eres un robot" o pide iniciar sesión | Usa `./descargar-musica.sh -b firefox "LINK"` (o `chrome`, `brave`...), con el navegador cerrado; o actualiza con `--actualizar` |
| Error al crear el entorno de Python para Spotify | Instala `python3-venv`: `sudo apt install python3-venv` y vuelve a intentar |
| Spotify no encuentra una canción | Puede que no haya una coincidencia válida en YouTube. Prueba de nuevo o ejecuta `./descargar-musica.sh --actualizar` |
| `spotdl` se quedó roto o copiaste `bin/` de otro equipo | El script lo detecta y lo reinstala. También puedes borrar `bin/spotdl-venv/` y volver a ejecutar |
| Quiero reinstalar todas las herramientas | Borra `bin/` dentro del proyecto y ejecuta el script de nuevo (no borres `canciones/`) |
| `yt-dlp` falla porque YouTube cambió | Ejecuta `./descargar-musica.sh --actualizar` |
| No puedo descargar desde Spotify directamente | Spotify tiene DRM; el script descarga el audio equivalente desde YouTube manteniendo los datos de Spotify |
