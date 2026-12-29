#!/usr/bin/env bash
# descargar-musica.sh — Descarga canciones de YouTube o Spotify como archivos de audio.
#
# Uso rápido:
#   ./descargar-musica.sh                (menú: origen YouTube/Spotify y modo)
#   ./descargar-musica.sh "https://www.youtube.com/watch?v=..."
#   ./descargar-musica.sh -p "https://www.youtube.com/playlist?list=..."   (playlist completa)
#   ./descargar-musica.sh "https://open.spotify.com/track/..."             (Spotify)
#   ./descargar-musica.sh -p "https://open.spotify.com/playlist/..."       (playlist de Spotify)
#
# Por defecto se descarga SOLO la canción del link, aunque el link venga dentro de
# una lista, radio o mix (&list=...). Con -p se descarga la playlist completa.
#
# Spotify no entrega el audio directamente: se leen los datos de Spotify y el audio
# se busca y descarga desde YouTube (con spotdl).
#
# La primera vez descarga sus propias herramientas (yt-dlp, ffmpeg, Deno y, si se
# usa Spotify, spotdl) dentro de ./bin junto a este script. No necesita sudo.
# Las canciones se guardan por defecto en ./canciones, en la carpeta desde donde
# se ejecuta el script.

set -u
set -o pipefail

DIR_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_EJECUCION="$PWD"
DIR_BIN="$DIR_SCRIPT/bin"
YTDLP="$DIR_BIN/yt-dlp"
FFMPEG="$DIR_BIN/ffmpeg"
FFPROBE="$DIR_BIN/ffprobe"
DENO="$DIR_BIN/deno"
SPOTDL_VENV="$DIR_BIN/spotdl-venv"
SPOTDL_PY="$SPOTDL_VENV/bin/python"
SPOTDL_BIN="$SPOTDL_VENV/bin/spotdl"
SPOTDL_PATCH="$DIR_BIN/spotdl-patch"
ARQUITECTURA="$(uname -m)"
TMP=""
DIR_PREVIA=""

# Que yt-dlp encuentre Deno y ffmpeg locales
export PATH="$DIR_BIN:$PATH"

# ---------- Colores y mensajes ----------
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_AZUL=$'\033[1;34m'
  C_VERDE=$'\033[1;32m'
  C_AMARILLO=$'\033[1;33m'
  C_ROJO=$'\033[1;31m'
  C_FIN=$'\033[0m'
else
  C_AZUL=""
  C_VERDE=""
  C_AMARILLO=""
  C_ROJO=""
  C_FIN=""
fi

info()  { printf '%s==>%s %s\n' "$C_AZUL" "$C_FIN" "$*"; }
ok()    { printf '%sOK%s  %s\n' "$C_VERDE" "$C_FIN" "$*"; }
aviso() { printf '%s!%s   %s\n' "$C_AMARILLO" "$C_FIN" "$*" >&2; }
error() { printf '%sERROR:%s %s\n' "$C_ROJO" "$C_FIN" "$*" >&2; }

limpiar() {
  if [[ -n "$TMP" && -d "$TMP" ]]; then
    rm -rf -- "$TMP"
  fi
  if [[ -n "$DIR_PREVIA" && -d "$DIR_PREVIA" ]]; then
    rm -rf -- "$DIR_PREVIA"
  fi
}
trap limpiar EXIT

mostrar_ayuda() {
  cat <<'AYUDA'
Descarga canciones de YouTube y Spotify como archivos de audio.

USO
  ./descargar-musica.sh                    (abre el menú: origen y modo)
  ./descargar-musica.sh <link> [más links...] [opciones]
  ./descargar-musica.sh -l links.txt [opciones]

EJEMPLOS
  ./descargar-musica.sh
  ./descargar-musica.sh "https://www.youtube.com/watch?v=XXXXXXXXXXX"
  ./descargar-musica.sh "https://youtu.be/XXXXXXXXXXX"
  ./descargar-musica.sh "https://open.spotify.com/track/XXXXXXXXXXX"
  ./descargar-musica.sh -o ~/Musica -f m4a "https://youtu.be/XXXXXXXXXXX"
  ./descargar-musica.sh -p "https://www.youtube.com/playlist?list=XXXXXXXX"
  ./descargar-musica.sh -p "https://open.spotify.com/playlist/XXXXXXXXXXX"
  ./descargar-musica.sh -l links.txt -o ~/Musica

OPCIONES
  -o, --carpeta DIR       Carpeta donde guardar (por defecto: ./canciones en la
                          carpeta desde donde ejecutas el script)
  -f, --formato FMT       mp3 (por defecto), m4a, aac, opus, vorbis, flac, wav, alac o best
                          (en Spotify: mp3, m4a, opus, vorbis/ogg, flac o wav)
  -c, --calidad CALIDAD   Calidad del audio (por defecto: 320K; p. ej. 192K o 128K)
  -l, --lista ARCHIVO     Archivo de texto con un link por línea ('#' = comentario)
  -p, --playlist          Descargar TODA la playlist/álbum si el link es una lista
  --youtube               Forzar origen YouTube (sin menú de origen)
  --spotify               Forzar origen Spotify (sin menú de origen)
  -y, --si                No pedir confirmación (descarga directa)
  -x, --forzar            Volver a descargar aunque el archivo ya exista
  -b, --navegador NAV     Usar las cookies de un navegador (firefox, chrome, chromium,
                          brave, edge...). Útil si YouTube pide iniciar sesión o dice
                          que "no eres un robot". Solo aplica a YouTube.
  -a, --actualizar        Actualizar yt-dlp (y spotdl si está instalado) y salir si
                          no diste links
  -h, --ayuda             Mostrar esta ayuda

NOTAS
  - Sin argumentos se abre un menú: primero el origen (YouTube o Spotify) y luego
    el modo (1: una canción por link, 2: playlist completa).
  - Antes de descargar siempre se muestra la lista de canciones y se pide confirmar
    (s|n). Con -y se salta la confirmación.
  - Por defecto solo se descarga LA CANCIÓN del link, aunque el link venga de una
    lista, radio o mix (&list=...). Usa -p o la opción 2 del menú para la playlist.
  - Si el link es únicamente de una playlist (o de un álbum de Spotify), usa -p o
    la opción 2 del menú.
  - Spotify no entrega el audio directamente: se leen los datos de la canción,
    playlist o álbum en Spotify y el audio se descarga desde YouTube (con spotdl).
    Puede fallar si no encuentra una coincidencia en YouTube.
  - En Spotify se admiten links de canción (track), playlist y álbum. No mezcles
    links de YouTube y Spotify en la misma ejecución.
  - Para varias canciones: pasa varios links entre comillas, usa -l ARCHIVO
    (un link por línea) o pégalos uno por línea cuando el script te los pida.
  - En playlists largas la vista previa muestra hasta las primeras 100 canciones.
  - Los MP3 se guardan con metadatos y carátula incrustados.
  - Si el archivo ya existe se omite; usa -x para reemplazarlo.
  - La primera vez se descargan yt-dlp, ffmpeg y Deno en ./bin (unos 300 MB).
    La primera vez con Spotify se instala spotdl en ./bin/spotdl-venv (unos
    200 MB; necesita Python 3 con soporte de entornos virtuales/venv).
  - Se puede copiar la carpeta del script a otro equipo Linux (x86_64 o arm64):
    si faltan las herramientas, se descargan solas. En Windows, usa WSL.
  - Pon el link entre comillas si contiene '&' o '?'.
AYUDA
}

# ---------- Valores por defecto ----------
CARPETA="$DIR_EJECUCION/canciones"
FORMATO="mp3"
CALIDAD="320K"
PLAYLIST=0
FORZAR=0
SI_SI=0
ACTUALIZAR=0
ARCHIVO_LISTA=""
NAVEGADOR=""
ORIGEN=""
LINKS=()

falta_valor() {
  error "La opción $1 necesita un valor. Mira --ayuda."
  exit 1
}

# Agrega un link a LINKS sin repetirlo
agregar_link() {
  local nuevo="$1" existente
  [[ -z "$nuevo" ]] && return 0
  for existente in ${LINKS[@]+"${LINKS[@]}"}; do
    [[ "$existente" == "$nuevo" ]] && return 0
  done
  LINKS+=("$nuevo")
}

# Lee links pegados por teclado: uno o varios, en una o varias líneas.
# La primera línea se espera sin prisa; después se siguen leyendo líneas
# mientras sigan llegando pegadas (0.6 s de margen), para que una lista
# pegada de golpe no se quede pendiente y zsh intente ejecutarla.
leer_links_pegados() {
  local primera=1 linea trozo
  local -a trozos
  while true; do
    if [[ $primera -eq 1 ]]; then
      if ! IFS= read -r linea; then
        [[ -n "$linea" ]] || break
      fi
      primera=0
    else
      if ! IFS= read -r -t 0.6 linea; then
        [[ -n "$linea" ]] || break
      fi
    fi

    linea="${linea%$'\r'}"
    # Quitar espacios al inicio y al final
    linea="${linea#"${linea%%[![:space:]]*}"}"
    linea="${linea%"${linea##*[![:space:]]}"}"
    [[ -z "$linea" ]] && continue

    trozos=()
    read -r -a trozos <<< "$linea" || true
    for trozo in ${trozos[@]+"${trozos[@]}"}; do
      agregar_link "$trozo"
    done
  done
}

# Menú de origen (se muestra al ejecutar el script sin links ni --youtube/--spotify)
mostrar_menu_origen() {
  local opcion
  while true; do
    echo
    printf '%s\n' "${C_AZUL}=====================================================${C_FIN}"
    printf '%s\n' "${C_AZUL}                 DESCARGAR MÚSICA${C_FIN}"
    printf '%s\n' "${C_AZUL}=====================================================${C_FIN}"
    echo "  ¿De dónde quieres descargar?"
    echo
    echo "  1) YouTube"
    echo "  2) Spotify    (lee la canción/playlist y baja el audio de YouTube)"
    echo "  0) Salir"
    echo "-----------------------------------------------------"
    printf 'Elige el origen [0-2]: '
    if ! IFS= read -r opcion; then
      echo
      exit 0
    fi
    opcion="${opcion//[[:space:]]/}"
    case "$opcion" in
      1|y|Y|youtube|YouTube)
        ORIGEN="youtube"
        return 0
        ;;
      2|s|S|spotify|Spotify)
        ORIGEN="spotify"
        return 0
        ;;
      0|q|Q|salir|Salir)
        echo "Hasta luego."
        exit 0
        ;;
      "")
        ;;
      *)
        echo "Opción no válida: '$opcion'. Escribe 1, 2 o 0."
        ;;
    esac
  done
}

# Menú de modo (una canción por link o playlist completa)
mostrar_menu_modo() {
  local opcion origen_txt
  if [[ "$ORIGEN" == "spotify" ]]; then
    origen_txt="Spotify"
  else
    origen_txt="YouTube"
  fi
  while true; do
    echo
    printf '%s\n' "${C_AZUL}=====================================================${C_FIN}"
    printf '%s\n' "${C_AZUL}            DESCARGAR MÚSICA — ${origen_txt}${C_FIN}"
    printf '%s\n' "${C_AZUL}=====================================================${C_FIN}"
    if [[ "$ORIGEN" == "spotify" ]]; then
      echo "  1) Una sola canción por link   (links de canciones o temas de Spotify)"
      echo "  2) Playlist o álbum completo    (descarga todas las canciones)"
    else
      echo "  1) Una sola canción por link   (ignora listas, mixes y radios)"
      echo "  2) Playlist completa            (descarga todas las canciones)"
    fi
    echo "  0) Salir"
    echo "-----------------------------------------------------"
    printf 'Elige una opción [0-2]: '
    if ! IFS= read -r opcion; then
      echo
      exit 0
    fi
    opcion="${opcion//[[:space:]]/}"
    case "$opcion" in
      1)
        PLAYLIST=0
        return 0
        ;;
      2)
        PLAYLIST=1
        return 0
        ;;
      0|q|Q|salir|Salir)
        echo "Hasta luego."
        exit 0
        ;;
      "")
        ;;
      *)
        echo "Opción no válida: '$opcion'. Escribe 1, 2 o 0."
        ;;
    esac
  done
}

# ---------- Leer argumentos ----------
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--ayuda)
      mostrar_ayuda
      exit 0
      ;;
    -a|--actualizar)
      ACTUALIZAR=1
      shift
      ;;
    -p|--playlist)
      PLAYLIST=1
      shift
      ;;
    --youtube)
      ORIGEN="youtube"
      shift
      ;;
    --spotify)
      ORIGEN="spotify"
      shift
      ;;
    -s|--solo-video)
      # Ya es el comportamiento por defecto; se acepta por compatibilidad
      PLAYLIST=0
      shift
      ;;
    -y|--si)
      SI_SI=1
      shift
      ;;
    -x|--forzar)
      FORZAR=1
      shift
      ;;
    -o|--carpeta)
      [[ $# -ge 2 ]] || falta_valor "$1"
      CARPETA="$2"
      shift 2
      ;;
    --carpeta=*)
      CARPETA="${1#*=}"
      shift
      ;;
    -f|--formato)
      [[ $# -ge 2 ]] || falta_valor "$1"
      FORMATO="$2"
      shift 2
      ;;
    --formato=*)
      FORMATO="${1#*=}"
      shift
      ;;
    -c|--calidad)
      [[ $# -ge 2 ]] || falta_valor "$1"
      CALIDAD="$2"
      shift 2
      ;;
    --calidad=*)
      CALIDAD="${1#*=}"
      shift
      ;;
    -l|--lista)
      [[ $# -ge 2 ]] || falta_valor "$1"
      ARCHIVO_LISTA="$2"
      shift 2
      ;;
    --lista=*)
      ARCHIVO_LISTA="${1#*=}"
      shift
      ;;
    -b|--navegador)
      [[ $# -ge 2 ]] || falta_valor "$1"
      NAVEGADOR="$2"
      shift 2
      ;;
    --navegador=*)
      NAVEGADOR="${1#*=}"
      shift
      ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do
        agregar_link "$1"
        shift
      done
      ;;
    -*)
      error "Opción desconocida: $1. Mira --ayuda."
      exit 1
      ;;
    *)
      agregar_link "$1"
      shift
      ;;
  esac
done

# ---------- Validar opciones ----------
FORMATO="${FORMATO,,}"
case "$FORMATO" in
  mp3|m4a|aac|opus|vorbis|flac|wav|alac|best) ;;
  *)
    error "Formato no soportado: '$FORMATO'. Usa: mp3, m4a, aac, opus, vorbis, flac, wav, alac o best."
    exit 1
    ;;
esac

if [[ ! "$CALIDAD" =~ ^[0-9]+[Kk]?$ ]]; then
  error "Calidad no válida: '$CALIDAD'. Ejemplos: 320K, 192K, 128K."
  exit 1
fi

# ---------- Descarga e instalación de herramientas ----------
descargar_archivo() {
  local url="$1" destino="$2"
  if command -v curl >/dev/null 2>&1; then
    if [[ -t 2 ]]; then
      curl -fL --retry 3 --connect-timeout 20 -# -o "$destino" "$url"
    else
      curl -fL --retry 3 --connect-timeout 20 -sS -o "$destino" "$url"
    fi
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$destino" "$url"
  else
    error "No encuentro curl ni wget para descargar las herramientas."
    return 1
  fi
}

urls_segun_arquitectura() {
  case "$ARQUITECTURA" in
    x86_64|amd64)
      URL_YTDLP="https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux"
      URL_DENO="https://github.com/denoland/deno/releases/latest/download/deno-x86_64-unknown-linux-gnu.zip"
      URL_FFMPEG="https://johnvansickle.com/ffmpeg/releases/ffmpeg-release-amd64-static.tar.xz"
      ;;
    aarch64|arm64)
      URL_YTDLP="https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux_aarch64"
      URL_DENO="https://github.com/denoland/deno/releases/latest/download/deno-aarch64-unknown-linux-gnu.zip"
      URL_FFMPEG="https://johnvansickle.com/ffmpeg/releases/ffmpeg-release-arm64-static.tar.xz"
      ;;
    *)
      error "Arquitectura no soportada: $ARQUITECTURA (solo x86_64 y arm64)."
      exit 1
      ;;
  esac
}

instalar_ytdlp() {
  info "Descargando yt-dlp..."
  descargar_archivo "$URL_YTDLP" "$TMP/yt-dlp" || return 1
  chmod +x "$TMP/yt-dlp"
  mv -f "$TMP/yt-dlp" "$YTDLP"
  "$YTDLP" --version >/dev/null 2>&1
}

instalar_ffmpeg() {
  info "Descargando ffmpeg (unos 40 MB)..."
  descargar_archivo "$URL_FFMPEG" "$TMP/ffmpeg.tar.xz" || return 1
  mkdir -p "$TMP/ffmpeg"
  if ! tar -xJf "$TMP/ffmpeg.tar.xz" -C "$TMP/ffmpeg" 2>/dev/null; then
    if command -v python3 >/dev/null 2>&1; then
      python3 - "$TMP/ffmpeg.tar.xz" "$TMP/ffmpeg" <<'PY' || return 1
import sys, tarfile
with tarfile.open(sys.argv[1], "r:xz") as t:
    t.extractall(sys.argv[2], filter="data")
PY
    else
      error "No pude descomprimir ffmpeg (falta tar con soporte xz o python3)."
      return 1
    fi
  fi

  local f_ffmpeg f_ffprobe
  f_ffmpeg="$(find "$TMP/ffmpeg" -type f -name ffmpeg | head -n 1)"
  f_ffprobe="$(find "$TMP/ffmpeg" -type f -name ffprobe | head -n 1)"
  if [[ -z "$f_ffmpeg" || -z "$f_ffprobe" ]]; then
    error "No encontré ffmpeg/ffprobe dentro del paquete descargado."
    return 1
  fi
  chmod +x "$f_ffmpeg" "$f_ffprobe"
  mv -f "$f_ffmpeg" "$FFMPEG"
  mv -f "$f_ffprobe" "$FFPROBE"
  "$FFMPEG" -version >/dev/null 2>&1
}

instalar_deno() {
  info "Descargando Deno (motor JavaScript que YouTube necesita)..."
  descargar_archivo "$URL_DENO" "$TMP/deno.zip" || return 1
  mkdir -p "$TMP/deno"
  if command -v unzip >/dev/null 2>&1; then
    unzip -q -o "$TMP/deno.zip" -d "$TMP/deno" || return 1
  elif command -v python3 >/dev/null 2>&1; then
    python3 - "$TMP/deno.zip" "$TMP/deno" <<'PY' || return 1
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    z.extractall(sys.argv[2])
PY
  else
    error "No pude descomprimir Deno (falta unzip o python3)."
    return 1
  fi
  chmod +x "$TMP/deno/deno"
  mv -f "$TMP/deno/deno" "$DENO"
  "$DENO" --version >/dev/null 2>&1
}

preparar_herramientas() {
  local faltan=()
  # No basta con que existan: si el script se copió de otro equipo/arquitectura,
  # los binarios pueden no funcionar. Se comprueba que arranquen de verdad.
  [[ -x "$YTDLP" ]] && "$YTDLP" --version >/dev/null 2>&1 || faltan+=("yt-dlp")
  [[ -x "$FFMPEG" && -x "$FFPROBE" ]] && "$FFMPEG" -version >/dev/null 2>&1 && "$FFPROBE" -version >/dev/null 2>&1 || faltan+=("ffmpeg")
  [[ -x "$DENO" ]] && "$DENO" --version >/dev/null 2>&1 || faltan+=("Deno")

  if [[ ${#faltan[@]} -eq 0 ]]; then
    return 0
  fi

  urls_segun_arquitectura

  info "Primera vez: faltan herramientas (${faltan[*]}). Se instalarán en:"
  info "  $DIR_BIN"
  info "Puede tardar unos minutos según tu conexión a internet..."
  echo

  if ! mkdir -p "$DIR_BIN"; then
    error "No puedo crear la carpeta $DIR_BIN"
    exit 1
  fi
  TMP="$(mktemp -d "$DIR_BIN/.instalando.XXXXXX")" || {
    error "No puedo crear una carpeta temporal dentro de $DIR_BIN"
    exit 1
  }

  # Se comprueba de nuevo que funcionen (no solo que existan): si el binario
  # estaba roto o era de otra arquitectura, se reemplaza por el correcto.
  if ! { [[ -x "$YTDLP" ]] && "$YTDLP" --version >/dev/null 2>&1; }; then
    instalar_ytdlp || {
      error "Falló la descarga de yt-dlp. Revisa tu conexión a internet e inténtalo de nuevo."
      exit 1
    }
  fi

  if ! { [[ -x "$FFMPEG" && -x "$FFPROBE" ]] && "$FFMPEG" -version >/dev/null 2>&1 && "$FFPROBE" -version >/dev/null 2>&1; }; then
    instalar_ffmpeg || {
      error "Falló la descarga de ffmpeg. Revisa tu conexión a internet e inténtalo de nuevo."
      exit 1
    }
  fi

  if ! { [[ -x "$DENO" ]] && "$DENO" --version >/dev/null 2>&1; }; then
    instalar_deno || {
      error "Falló la descarga de Deno. Revisa tu conexión a internet e inténtalo de nuevo."
      exit 1
    }
  fi

  echo
  ok "Herramientas instaladas correctamente."
  echo
}

crear_parche_spotdl() {
  mkdir -p "$SPOTDL_PATCH" || return 1
  cat > "$SPOTDL_PATCH/sitecustomize.py" <<'PYSPOTPATCH'
# Evita que spotapi consulte cada vez un servidor externo de secretos TOTP (404)
# y use directamente el secreto de respaldo incluido en la librería.
try:
    import time
    import spotapi.client as _sc
    if getattr(_sc, "_FALLBACK_SECRET", None) is not None:
        _sc._secret_cache = _sc._FALLBACK_SECRET
        _sc._cache_expiry = time.time() + 86400
except Exception:
    pass
PYSPOTPATCH
}

spotdl_listo() {
  [[ -x "$SPOTDL_PY" && -x "$SPOTDL_BIN" && -f "$SPOTDL_PATCH/sitecustomize.py" ]] || return 1
  "$SPOTDL_PY" -c "import spotdl, spotapi" >/dev/null 2>&1 || return 1
  # También se comprueba el ejecutable: si la carpeta se renombró o copió,
  # su shebang puede apuntar a la ruta antigua aunque Python siga funcionando.
  "$SPOTDL_BIN" --version >/dev/null 2>&1
}

preparar_spotdl() {
  # Si el entorno virtual existe y funciona, no hay nada que hacer.
  # (Si se copió de otro equipo, la ruta del intérprete puede no existir y se rehace.)
  if [[ -x "$SPOTDL_PY" && -x "$SPOTDL_BIN" ]] && "$SPOTDL_PY" -c "import spotdl, spotapi" >/dev/null 2>&1 && "$SPOTDL_BIN" --version >/dev/null 2>&1; then
    [[ -f "$SPOTDL_PATCH/sitecustomize.py" ]] || crear_parche_spotdl
    return 0
  fi

  if ! command -v python3 >/dev/null 2>&1; then
    error "Spotify necesita Python 3 y no lo encontré en este equipo."
    exit 1
  fi

  info "Primera vez con Spotify: instalando spotdl en:"
  info "  $SPOTDL_VENV"
  info "Ocupa unos 200 MB y puede tardar unos minutos según tu conexión..."
  echo

  if ! mkdir -p "$DIR_BIN"; then
    error "No puedo crear la carpeta $DIR_BIN"
    exit 1
  fi

  # Si había una instalación rota o copiada de otro equipo, se rehace desde cero.
  rm -rf -- "$SPOTDL_VENV"
  if ! python3 -m venv "$SPOTDL_VENV"; then
    rm -rf -- "$SPOTDL_VENV"
    error "No pude crear el entorno de Python para spotdl."
    aviso "En Ubuntu/Debian suele faltar el paquete python3-venv: ejecuta 'sudo apt install python3-venv' y vuelve a intentarlo."
    exit 1
  fi

  if ! "$SPOTDL_PY" -m pip install --no-cache-dir --disable-pip-version-check -q --upgrade pip; then
    aviso "No se pudo actualizar pip; se intentará instalar spotdl igualmente."
  fi
  if ! "$SPOTDL_PY" -m pip install --no-cache-dir --disable-pip-version-check -q spotdl; then
    rm -rf -- "$SPOTDL_VENV"
    error "Falló la instalación de spotdl. Revisa tu conexión a internet e inténtalo de nuevo."
    exit 1
  fi

  if ! crear_parche_spotdl; then
    error "No pude preparar el ajuste de spotdl en $SPOTDL_PATCH"
    exit 1
  fi
  if ! "$SPOTDL_PY" -c "import spotdl, spotapi" >/dev/null 2>&1; then
    error "spotdl se instaló pero no se pudo cargar. Revisa tu instalación de Python e inténtalo de nuevo."
    exit 1
  fi

  echo
  ok "spotdl instalado correctamente."
  echo
}

actualizar_ytdlp() {
  info "Actualizando yt-dlp..."
  local estado=0
  if command -v timeout >/dev/null 2>&1; then
    timeout 120 "$YTDLP" -U || estado=$?
  else
    "$YTDLP" -U || estado=$?
  fi
  if [[ $estado -ne 0 ]]; then
    aviso "No se pudo actualizar yt-dlp; se usará la versión instalada."
  fi

  # Si spotdl ya estaba instalado, actualizarlo también (solo si funciona)
  if spotdl_listo; then
    info "Actualizando spotdl..."
    if ! "$SPOTDL_PY" -m pip install --no-cache-dir --disable-pip-version-check -q --upgrade spotdl; then
      aviso "No se pudo actualizar spotdl; se usará la versión instalada."
    fi
  fi
}

# Devuelve 0 si el link es de una playlist completa (no de una canción concreta).
es_playlist_sin_video() {
  local url="$1"
  local re_dominio='(youtube\.com|youtu\.be|youtube-nocookie\.com)'
  local re_lista='[?&]list='
  local re_video='[?&]v='
  local re_short='/(shorts|live|embed|v)/'
  # Solo aplica a links de YouTube
  [[ "$url" =~ $re_dominio ]] || return 1
  # Tiene que traer una lista
  [[ "$url" =~ $re_lista ]] || return 1
  # Si identifica una canción concreta, no es "solo playlist"
  [[ "$url" =~ $re_video ]] && return 1
  [[ "$url" =~ youtu\.be/ ]] && return 1
  [[ "$url" =~ $re_short ]] && return 1
  return 0
}

# ---------- Links de Spotify ----------
es_link_spotify() {
  local url="$1"
  local re_web='^((https?://)?([A-Za-z0-9-]+\.)*spotify\.com/)'
  local re_uri='^spotify:(track|playlist|album):'
  [[ "$url" =~ $re_web || "$url" =~ $re_uri ]]
}

# Si el link es de Spotify, deja el tipo en SPOT_TIPO (track|playlist|album)
# y el ID en SPOT_ID. Devuelve 1 si no es un link de Spotify reconocible.
parsear_link_spotify() {
  local url="$1"
  SPOT_TIPO=""
  SPOT_ID=""

  local re_uri='^spotify:(track|playlist|album):([A-Za-z0-9]+)$'
  if [[ "$url" =~ $re_uri ]]; then
    SPOT_TIPO="${BASH_REMATCH[1]}"
    SPOT_ID="${BASH_REMATCH[2]}"
    return 0
  fi

  local re_dom='^((https?://)?([A-Za-z0-9-]+\.)*spotify\.com/)(.*)$'
  if [[ "$url" =~ $re_dom ]]; then
    local resto="${BASH_REMATCH[4]}"
    resto="${resto%%\?*}"
    resto="${resto%%#*}"
    if [[ "$resto" =~ ^(intl-[a-z][a-z]/)?(.*)$ ]]; then
      resto="${BASH_REMATCH[2]}"
    fi
    if [[ "$resto" =~ (^|/)(track|playlist|album)/([A-Za-z0-9]+) ]]; then
      SPOT_TIPO="${BASH_REMATCH[2]}"
      SPOT_ID="${BASH_REMATCH[3]}"
      return 0
    fi
  fi
  return 1
}

# Detecta el origen cuando se pasan links directos o por archivo (sin menú).
detectar_origen() {
  local enlace hay_yt=0 hay_sp=0
  for enlace in "${LINKS[@]}"; do
    if es_link_spotify "$enlace"; then
      hay_sp=1
    else
      hay_yt=1
    fi
  done
  if [[ $hay_sp -eq 1 && $hay_yt -eq 1 ]]; then
    error "No mezcles links de YouTube y de Spotify en la misma ejecución. Hazlo por separado."
    exit 1
  elif [[ $hay_sp -eq 1 ]]; then
    ORIGEN="spotify"
  else
    ORIGEN="youtube"
  fi
}

# Valida formato y calidad para Spotify y prepara los valores que usa spotdl.
validar_formato_spotify() {
  case "$FORMATO" in
    mp3|m4a|opus|vorbis|flac|wav) ;;
    *)
      error "El formato '$FORMATO' no está disponible para Spotify. Usa: mp3, m4a, opus, vorbis, flac o wav."
      exit 1
      ;;
  esac

  CALIDAD_SPOTDL="${CALIDAD,,}"
  if [[ "$CALIDAD_SPOTDL" =~ ^[0-9]+$ ]]; then
    CALIDAD_SPOTDL="${CALIDAD_SPOTDL}k"
  fi
  case "$CALIDAD_SPOTDL" in
    8k|16k|24k|32k|40k|48k|64k|80k|96k|112k|128k|160k|192k|224k|256k|320k) ;;
    *)
      error "Para Spotify la calidad debe ser 320K, 256K, 192K, 160K, 128K, 96K, 64K, 48K, 32K (o menor)."
      exit 1
      ;;
  esac

  if [[ "$FORMATO" == "vorbis" ]]; then
    FORMATO_SPOTDL="ogg"
  else
    FORMATO_SPOTDL="$FORMATO"
  fi

  # FLAC y WAV son sin pérdida: no se les fuerza un bitrate concreto.
  if [[ "$FORMATO" == "flac" || "$FORMATO" == "wav" ]]; then
    CALIDAD_SPOTDL="disable"
  fi
}

# Normaliza los links de Spotify y comprueba que en modo "una canción" sean tracks.
validar_links_spotify() {
  local url tipo normalizado existente
  local -a nuevos=()
  for url in "${LINKS[@]}"; do
    if ! parsear_link_spotify "$url"; then
      if es_link_spotify "$url"; then
        error "Link de Spotify no soportado (usa canción, playlist o álbum): $url"
      else
        error "Este link no es de Spotify: $url"
      fi
      exit 1
    fi
    tipo="$SPOT_TIPO"
    if [[ $PLAYLIST -eq 0 && "$tipo" != "track" ]]; then
      error "El link es de una playlist/álbum completo de Spotify, no de una canción:"
      printf '       %s\n' "$url" >&2
      printf '%s\n' \
        "  - Para bajar TODO usa:  ./descargar-musica.sh -p \"<link>\"  (o la opción 2 del menú)" \
        "  - Para bajar solo una canción, copia el link de esa canción (open.spotify.com/track/...)." >&2
      exit 1
    fi
    normalizado="https://open.spotify.com/$tipo/$SPOT_ID"
    local repetido=0
    for existente in ${nuevos[@]+"${nuevos[@]}"}; do
      if [[ "$existente" == "$normalizado" ]]; then
        repetido=1
        break
      fi
    done
    [[ $repetido -eq 0 ]] && nuevos+=("$normalizado")
  done
  LINKS=("${nuevos[@]}")
}

# Comprueba links de YouTube y avisa de links de Spotify o playlists sin -p.
validar_links_youtube() {
  local enlace
  local -a enlaces_playlist=()

  for enlace in "${LINKS[@]}"; do
    if es_link_spotify "$enlace"; then
      error "Elegiste YouTube, pero este link es de Spotify: $enlace"
      aviso "Vuelve a ejecutar el script y elige la opción 2 (Spotify), o usa --spotify."
      exit 1
    fi
  done

  if [[ $PLAYLIST -eq 0 ]]; then
    for enlace in "${LINKS[@]}"; do
      if es_playlist_sin_video "$enlace"; then
        enlaces_playlist+=("$enlace")
      fi
    done
    if [[ ${#enlaces_playlist[@]} -gt 0 ]]; then
      error "El link es de una playlist completa, no de una canción:"
      for enlace in "${enlaces_playlist[@]}"; do
        printf '       %s\n' "$enlace" >&2
      done
      printf '%s\n' \
        "  - Para bajar TODA la playlist usa:  ./descargar-musica.sh -p \"<link>\"  (o la opción 2 del menú)" \
        "  - Para bajar solo una canción, copia el link de esa canción (youtu.be/... o watch?v=...)." >&2
      exit 1
    fi
  fi
}

# ---------- Vista previa de canciones y confirmación ----------
PLANTILLA_PREVIA='%(artist,creator,uploader|Desconocido)s - %(title)s [%(duration_string)s]'
MAX_PREVIA=100

# Escribe el ayudante de Python que lista canciones de Spotify sin descargar nada.
escribir_helper_spotify() {
  local destino="$1"
  cat > "$destino" <<'PYSPOTIFY'
import re
import sys
import time

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

# Usar el secreto TOTP de respaldo incluido en spotapi (evita esperas por un
# servidor externo que ahora responde 404). Si la librería cambia, se ignora.
try:
    import spotapi.client as _sc
    if getattr(_sc, "_FALLBACK_SECRET", None) is not None:
        _sc._secret_cache = _sc._FALLBACK_SECRET
        _sc._cache_expiry = time.time() + 86400
except Exception:
    pass

try:
    from spotapi import Public, PublicPlaylist, PublicAlbum
except Exception as e:
    print(f"!   No se pudo cargar spotapi (revisa la instalación de spotdl): {e}", file=sys.stderr)
    print("#RESUMEN total=0 mostradas=0")
    sys.exit(2)


def artistas_de(contenedor):
    if isinstance(contenedor, dict):
        items = contenedor.get("items") or []
    elif isinstance(contenedor, list):
        items = contenedor
    else:
        items = []
    nombres = []
    for a in items:
        if not isinstance(a, dict):
            continue
        perfil = a.get("profile") or {}
        nombre = perfil.get("name") or a.get("name")
        if nombre:
            nombres.append(str(nombre))
    return nombres


def formatear_duracion(ms):
    try:
        total = int(round(float(ms) / 1000.0))
    except Exception:
        return ""
    horas, resto = divmod(total, 3600)
    minutos, segundos = divmod(resto, 60)
    if horas:
        return f"{horas}:{minutos:02d}:{segundos:02d}"
    return f"{minutos}:{segundos:02d}"


def formatear_track(track):
    texto = track["name"]
    if track.get("artists"):
        texto = f"{', '.join(track['artists'])} - {texto}"
    duracion = formatear_duracion(track.get("duration"))
    if duracion:
        texto += f" [{duracion}]"
    return texto


def obtener_track(track_id):
    info = Public.song_info(track_id)
    u = ((info or {}).get("data") or {}).get("trackUnion") or {}
    artistas = artistas_de(u.get("firstArtist")) + artistas_de(u.get("otherArtists"))
    return {
        "name": (u.get("name") or "").strip() or "(sin título)",
        "artists": artistas,
        "duration": (u.get("duration") or {}).get("totalMilliseconds"),
    }


def obtener_playlist(playlist_id, maximo):
    p = PublicPlaylist(playlist_id)
    resp = p.get_playlist_info(limit=min(maximo, 343), offset=0)
    pv = ((resp or {}).get("data") or {}).get("playlistV2") or {}
    nombre = (pv.get("name") or "").strip() or "(sin nombre)"
    contenido = pv.get("content") or {}
    total = contenido.get("totalCount")
    tracks = []
    for item in contenido.get("items") or []:
        d = ((item or {}).get("itemV2") or {}).get("data") or {}
        if d.get("__typename") != "Track":
            continue
        nombre_t = (d.get("name") or "").strip()
        if not nombre_t:
            continue
        tracks.append({
            "name": nombre_t,
            "artists": artistas_de(d.get("artists")),
            "duration": (d.get("trackDuration") or {}).get("totalMilliseconds"),
        })
        if len(tracks) >= maximo:
            break
    if not isinstance(total, int) or total < len(tracks):
        total = len(tracks)
    return nombre, total, tracks


def obtener_album(album_id, maximo):
    a = PublicAlbum(album_id)
    resp = a.get_album_info(limit=min(maximo, 343), offset=0)
    au = ((resp or {}).get("data") or {}).get("albumUnion") or {}
    nombre = (au.get("name") or "").strip() or "(sin nombre)"
    tv2 = au.get("tracksV2") or {}
    total = tv2.get("totalCount")
    tracks = []
    for item in tv2.get("items") or []:
        d = (item or {}).get("track") or {}
        nombre_t = (d.get("name") or "").strip()
        if not nombre_t:
            continue
        tracks.append({
            "name": nombre_t,
            "artists": artistas_de(d.get("artists")),
            "duration": (d.get("duration") or {}).get("totalMilliseconds"),
        })
        if len(tracks) >= maximo:
            break
    if not isinstance(total, int) or total < len(tracks):
        total = len(tracks)
    return nombre, total, tracks


def main():
    maximo = int(sys.argv[1])
    modo_playlist = sys.argv[2] == "1"
    urls = sys.argv[3:]

    total_general = 0
    mostradas = 0
    alguno_ok = False

    for url in urls:
        m = re.search(r"(track|playlist|album)/([A-Za-z0-9]+)", url)
        if not m:
            print(f"!   Link de Spotify no reconocido: {url}", file=sys.stderr)
            continue
        tipo, ident = m.group(1), m.group(2)

        try:
            if tipo == "track":
                nombre, total, tracks = None, 1, [obtener_track(ident)]
            elif tipo == "playlist":
                nombre, total, tracks = obtener_playlist(ident, maximo)
            else:
                nombre, total, tracks = obtener_album(ident, maximo)
        except Exception as e:
            print(f"!   No se pudo leer el link de Spotify: {url}", file=sys.stderr)
            msg = " ".join(str(e).split())
            if len(msg) > 240:
                msg = msg[:237] + "..."
            if msg:
                print(f"       {msg}", file=sys.stderr)
            continue

        if not tracks:
            print(f"!   No se encontraron canciones en: {url}", file=sys.stderr)
            continue

        alguno_ok = True
        if tipo == "track":
            total = 1
        total_general += total

        if modo_playlist:
            if tipo == "playlist":
                print(f"Playlist: {url} ({nombre}) — {total} canciones")
            elif tipo == "album":
                print(f"Álbum: {url} ({nombre}) — {total} canciones")
            else:
                print(f"Canción: {url}")
            for i, track in enumerate(tracks, 1):
                print(f"  {i:3d}. {formatear_track(track)}")
                mostradas += 1
            if total > len(tracks):
                print(f"       ... (mostrando solo las primeras {len(tracks)} de {total} canciones)")
            print()
        else:
            for track in tracks:
                mostradas += 1
                print(f"  {mostradas:3d}. {formatear_track(track)}")

    print(f"#RESUMEN total={total_general} mostradas={mostradas}")
    sys.exit(0 if alguno_ok else 2)


if __name__ == "__main__":
    main()
PYSPOTIFY
}

# Llama al ayudante de Spotify y deja el resultado en PREVIA_TOTAL/PREVIA_MOSTRADAS.
previsualizar_spotify() {
  local helper="$DIR_PREVIA/spotify_previa.py"
  local f_salida="$DIR_PREVIA/spotify_salida.txt"
  local f_error="$DIR_PREVIA/spotify_error.txt"
  local linea resumen resto

  PREVIA_TOTAL=0
  PREVIA_MOSTRADAS=0
  PREVIA_EXACTO=1

  escribir_helper_spotify "$helper"
  PYTHONPATH="$SPOTDL_PATCH${PYTHONPATH:+:$PYTHONPATH}" \
    "$SPOTDL_PY" "$helper" "$MAX_PREVIA" "$PLAYLIST" "${LINKS[@]}" >"$f_salida" 2>"$f_error" || true

  while IFS= read -r linea; do
    [[ "$linea" == "#RESUMEN "* ]] && continue
    printf '%s\n' "$linea"
  done < "$f_salida"

  if [[ -s "$f_error" ]]; then
    cat "$f_error" >&2
  fi

  resumen="$(grep -a '^#RESUMEN ' "$f_salida" | tail -n 1 || true)"
  if [[ "$resumen" == "#RESUMEN total="* ]]; then
    resto="${resumen#*total=}"
    PREVIA_TOTAL="${resto%% *}"
    PREVIA_MOSTRADAS="${resumen##*mostradas=}"
  fi
  [[ "$PREVIA_TOTAL" =~ ^[0-9]+$ ]] || PREVIA_TOTAL=0
  [[ "$PREVIA_MOSTRADAS" =~ ^[0-9]+$ ]] || PREVIA_MOSTRADAS=0
}

# Lista las canciones de YouTube (enlaces sueltos o playlists) sin descargar.
previsualizar_youtube() {
  local f_salida="$1" f_error="$2"
  local url total=0 i=0 linea
  local hay_mas=0
  local -a opciones_previa lineas

  for url in "${LINKS[@]}"; do
    opciones_previa=(--ffmpeg-location "$DIR_BIN" --no-warnings --print "$PLANTILLA_PREVIA")
    if [[ $PLAYLIST -eq 1 ]]; then
      # Playlist: lista rápida (sin extraer cada video) y como máximo MAX_PREVIA
      opciones_previa+=(--flat-playlist --playlist-end "$MAX_PREVIA")
    else
      # Una canción: solo los datos del video de ese link
      opciones_previa+=(--no-playlist --skip-download)
    fi
    [[ -n "$NAVEGADOR" ]] && opciones_previa+=(--cookies-from-browser "$NAVEGADOR")

    "$YTDLP" "${opciones_previa[@]}" "$url" >"$f_salida" 2>"$f_error" || true

    lineas=()
    mapfile -t lineas < "$f_salida"

    if [[ $PLAYLIST -eq 1 && ${#lineas[@]} -gt 0 ]]; then
      printf 'Playlist: %s\n' "$url"
    fi

    i=0
    for linea in ${lineas[@]+"${lineas[@]}"}; do
      [[ -z "$linea" ]] && continue
      i=$((i + 1))
      total=$((total + 1))
      if [[ $PLAYLIST -eq 1 ]]; then
        printf '  %3d. %s\n' "$i" "$linea"
      else
        printf '  %3d. %s\n' "$total" "$linea"
      fi
    done

    if [[ $i -eq 0 ]]; then
      aviso "No se pudo leer ninguna canción de: $url"
      if [[ -s "$f_error" ]]; then
        grep -a "ERROR" "$f_error" | tail -n 1 | sed 's/^/       /' >&2 || true
      fi
    elif [[ $PLAYLIST -eq 1 ]]; then
      if [[ $i -ge $MAX_PREVIA ]]; then
        printf '       ... (mostrando solo las primeras %d canciones; puede haber más)\n' "$MAX_PREVIA"
        hay_mas=1
      fi
      echo
    fi
  done

  PREVIA_TOTAL=$total
  PREVIA_MOSTRADAS=$total
  PREVIA_EXACTO=1
  [[ $hay_mas -eq 1 ]] && PREVIA_EXACTO=0
}

mostrar_lista_y_confirmar() {
  local respuesta f_salida f_error

  DIR_PREVIA="$(mktemp -d "${TMPDIR:-/tmp}/descargar-musica-previa.XXXXXX")" || {
    error "No puedo crear una carpeta temporal para la lista previa."
    exit 1
  }
  f_salida="$DIR_PREVIA/salida.txt"
  f_error="$DIR_PREVIA/error.txt"

  echo
  info "Obteniendo la lista de canciones (todavía no se descarga nada)..."
  echo

  if [[ "$ORIGEN" == "spotify" ]]; then
    previsualizar_spotify
  else
    previsualizar_youtube "$f_salida" "$f_error"
  fi

  echo
  if [[ $PREVIA_TOTAL -eq 0 ]]; then
    error "No se pudo obtener ninguna canción de los links indicados."
    exit 1
  fi

  if [[ $PREVIA_EXACTO -eq 1 ]]; then
    if [[ $PREVIA_TOTAL -eq 1 ]]; then
      info "Total: 1 canción."
    elif [[ $PREVIA_MOSTRADAS -lt $PREVIA_TOTAL ]]; then
      info "Total: $PREVIA_TOTAL canciones (se listaron $PREVIA_MOSTRADAS; se muestran hasta $MAX_PREVIA por playlist)."
    else
      info "Total: $PREVIA_TOTAL canciones."
    fi
  else
    info "Se listaron $PREVIA_MOSTRADAS canciones (puede haber más; se muestra un máximo de $MAX_PREVIA por playlist)."
  fi

  if [[ $SI_SI -eq 1 ]]; then
    return 0
  fi

  echo
  printf '¿Descargar? [s/N]: '
  if ! IFS= read -r respuesta; then
    echo
    aviso "Descarga cancelada. No se descargó nada."
    exit 0
  fi
  respuesta="${respuesta//[[:space:]]/}"
  case "${respuesta,,}" in
    s|si|sí|y|yes)
      return 0
      ;;
    *)
      aviso "Descarga cancelada. No se descargó nada."
      exit 0
      ;;
  esac
}

# ---------- Preparar herramientas ----------
preparar_herramientas

if [[ $ACTUALIZAR -eq 1 ]]; then
  actualizar_ytdlp
else
  # Si yt-dlp tiene más de 30 días, intentar actualizarlo (sin interrumpir si falla)
  if [[ -z "$(find "$YTDLP" -maxdepth 0 -mtime -30 2>/dev/null)" ]]; then
    actualizar_ytdlp
  fi
fi

# Solo se pidió actualizar
if [[ $ACTUALIZAR -eq 1 && ${#LINKS[@]} -eq 0 && -z "$ARCHIVO_LISTA" ]]; then
  exit 0
fi

# ---------- Leer links desde archivo ----------
if [[ -n "$ARCHIVO_LISTA" ]]; then
  if [[ ! -f "$ARCHIVO_LISTA" ]]; then
    error "No existe el archivo de lista: $ARCHIVO_LISTA"
    exit 1
  fi
  while IFS= read -r linea || [[ -n "$linea" ]]; do
    linea="${linea%$'\r'}"
    # Quitar espacios al inicio y al final
    linea="${linea#"${linea%%[![:space:]]*}"}"
    linea="${linea%"${linea##*[![:space:]]}"}"
    [[ -z "$linea" || "$linea" == \#* ]] && continue
    agregar_link "$linea"
  done < "$ARCHIVO_LISTA"
fi

# ---------- Si no hay links: menú interactivo y pedir links ----------
if [[ ${#LINKS[@]} -eq 0 && -z "$ARCHIVO_LISTA" ]]; then
  if [[ -z "$ORIGEN" ]]; then
    mostrar_menu_origen
  fi
  mostrar_menu_modo
  echo
  if [[ "$ORIGEN" == "spotify" ]]; then
    if [[ $PLAYLIST -eq 1 ]]; then
      echo "Pega el link de la playlist o álbum de Spotify y pulsa Enter:"
      echo "(puedes pegar varios links, uno por línea; también links de canciones)"
    else
      echo "Pega el link de la canción de Spotify y pulsa Enter:"
      echo "(puedes pegar varios links, uno por línea; se descarga una canción por link)"
    fi
  else
    if [[ $PLAYLIST -eq 1 ]]; then
      echo "Pega el link de la playlist (o de un video dentro de la lista) y pulsa Enter:"
      echo "(puedes pegar varios links, uno por línea; se descargarán las playlists completas)"
    else
      echo "Pega el link de la canción y pulsa Enter:"
      echo "(puedes pegar varios links, uno por línea; se descarga una canción por link)"
    fi
  fi
  leer_links_pegados
fi

if [[ ${#LINKS[@]} -eq 0 ]]; then
  if [[ -n "$ARCHIVO_LISTA" ]]; then
    error "El archivo $ARCHIVO_LISTA no tiene links."
  else
    error "No escribiste ningún link."
  fi
  exit 1
fi

# ---------- Determinar origen y validar links ----------
if [[ -z "$ORIGEN" ]]; then
  detectar_origen
fi

if [[ "$ORIGEN" == "spotify" ]]; then
  validar_formato_spotify
  validar_links_spotify
else
  validar_links_youtube
fi

# ---------- Spotify: instalar spotdl si hace falta ----------
if [[ "$ORIGEN" == "spotify" ]]; then
  preparar_spotdl
fi

# ---------- Mostrar canciones y pedir confirmación ----------
mostrar_lista_y_confirmar

# ---------- Preparar carpeta de salida ----------
CARPETA="${CARPETA/#\~/$HOME}"
if ! mkdir -p "$CARPETA"; then
  error "No puedo crear la carpeta de salida: $CARPETA"
  exit 1
fi
CARPETA="$(cd "$CARPETA" && pwd)" || {
  error "No puedo acceder a la carpeta de salida."
  exit 1
}

# ---------- Descargar ----------
echo
info "Guardando en: $CARPETA"

if [[ "$ORIGEN" == "spotify" ]]; then
  if [[ $PLAYLIST -eq 1 ]]; then
    if [[ "$FORMATO" == "mp3" ]]; then
      info "Origen: Spotify (audio vía YouTube)  ·  Modo: playlist/álbum completo  ·  Formato: mp3 ($CALIDAD)"
    else
      info "Origen: Spotify (audio vía YouTube)  ·  Modo: playlist/álbum completo  ·  Formato: $FORMATO"
    fi
  else
    if [[ "$FORMATO" == "mp3" ]]; then
      info "Origen: Spotify (audio vía YouTube)  ·  Modo: una canción por link  ·  Formato: mp3 ($CALIDAD)"
    else
      info "Origen: Spotify (audio vía YouTube)  ·  Modo: una canción por link  ·  Formato: $FORMATO"
    fi
  fi
  echo

  # Ojo: spotdl exige los links justo después de "download"; si van al final,
  # su analizador de argumentos los rechaza.
  spot_args=(
    --format "$FORMATO_SPOTDL"
    --bitrate "$CALIDAD_SPOTDL"
    --ffmpeg "$FFMPEG"
    --output "$CARPETA/{artists} - {title}.{output-ext}"
    --threads 4
    --log-level INFO
    --print-errors
  )
  if [[ $FORZAR -eq 1 ]]; then
    spot_args+=(--overwrite force)
  else
    spot_args+=(--overwrite skip)
  fi
  [[ -n "$NAVEGADOR" ]] && aviso "La opción -b/--navegador solo se aplica a YouTube; en Spotify se ignora."

  PYTHONPATH="$SPOTDL_PATCH${PYTHONPATH:+:$PYTHONPATH}" "$SPOTDL_BIN" download "${LINKS[@]}" "${spot_args[@]}"
  estado=$?
else
  if [[ $PLAYLIST -eq 1 ]]; then
    info "Origen: YouTube  ·  Modo: playlist completa  ·  Formato: $FORMATO ($CALIDAD)  ·  Links: ${#LINKS[@]}"
  else
    info "Origen: YouTube  ·  Modo: una canción por link  ·  Formato: $FORMATO ($CALIDAD)  ·  Links: ${#LINKS[@]}"
  fi
  echo

  # ---------- Armar opciones de yt-dlp ----------
  args=(
    --ffmpeg-location "$DIR_BIN"
    --extract-audio
    --audio-format "$FORMATO"
    --audio-quality "$CALIDAD"
    --embed-metadata
    --embed-thumbnail
    --ignore-errors
    --paths "$CARPETA"
    --output "%(artist,creator,uploader|Desconocido)s - %(title)s.%(ext)s"
  )

  # Por defecto solo una canción: ignorar cualquier lista, radio o mix del link
  [[ $PLAYLIST -eq 0 ]] && args+=(--no-playlist)
  [[ $FORZAR -eq 1 ]] && args+=(--force-overwrites)
  [[ -n "$NAVEGADOR" ]] && args+=(--cookies-from-browser "$NAVEGADOR")

  "$YTDLP" "${args[@]}" "${LINKS[@]}"
  estado=$?
fi

echo
if [[ $estado -eq 0 ]]; then
  ok "¡Listo! Tus canciones están en: $CARPETA"
else
  aviso "Terminó con algunos errores (código $estado)."
  aviso "Si alguna canción no se descargó, mira los mensajes de arriba."
  if [[ "$ORIGEN" == "spotify" ]]; then
    aviso "Consejo: si Spotify falló, prueba './descargar-musica.sh --actualizar' para actualizar spotdl."
  else
    aviso "Consejo: prueba './descargar-musica.sh --actualizar' o '-b firefox' si YouTube pide iniciar sesión."
  fi
fi

exit "$estado"
