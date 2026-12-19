#!/bin/bash
#
# Uso: ./descargarweb2.sh
# El fichero fqdn.txt debe contener líneas con el formato:
#   IP FQDN   (o solo IP, o solo FQDN)
# Ejemplo:
#   192.168.1.10 www.ejemplo.com
#   www.ejemplo.com
#   10.0.0.5
#
# Requiere: wget, sed, awk, grep, find, sort
#
# Evita binarios en dos capas:
#   1. wget no descarga extensiones binarias (imágenes, PDF, ZIP, etc.)
#      ni requisites de página que sean binarios.
#   2. Antes de pegar cada fichero en el final único se comprueba con
#      grep -I que es texto; si es binario, solo se anota que se omite.

set -u

FICHERO_IPS="fqdn.txt"
FICHERO_SALIDA="resultadodescargasweb.txt"
DIRECTORIO_DESCARGAS="./descargas"
COOKIES=""
LIMITE="100k"
MAX_JS="100000"   # bytes: .js mas grandes que esto se omiten del fichero final
# User-Agent de navegador real (Chrome en Windows) y cabeceras habituales
USER_AGENT="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

# Extensiones binarias que wget NO debe descargar
RECHAZAR="jpg,jpeg,png,gif,bmp,ico,webp,avif,heic,heif,svg,tif,tiff,mp3,m4a,aac,mp4,mpg,mpeg,avi,mov,mkv,webm,wmv,flv,wav,ogg,flac,pdf,epub,zip,rar,7z,tar,gz,bz2,xz,exe,dll,so,bin,deb,rpm,msi,apk,dmg,iso,img,woff,woff2,ttf,otf,eot,swf,jar,class,doc,docx,xls,xlsx,ppt,pptx,odt,ods,odp"

# --- Comprobaciones previas ---
if [[ ! -f "$FICHERO_IPS" ]]; then
    echo "ERROR: No existe el fichero $FICHERO_IPS" >&2
    exit 1
fi

if ! command -v wget >/dev/null 2>&1; then
    echo "ERROR: wget no está instalado" >&2
    exit 1
fi

mkdir -p "$DIRECTORIO_DESCARGAS"
: > "$FICHERO_SALIDA"   # Vaciar/crear el fichero de salida

# Total de líneas válidas (sin vacías ni comentarios) para el % de avance
TOTAL=$(grep -cvE '^[[:space:]]*(#|$)' "$FICHERO_IPS")
ACTUAL=0

# --- Procesar cada línea de fqdn.txt ---
# Se ignoran líneas vacías y comentarios (#)
while IFS= read -r linea; do
    # Saltar líneas vacías o comentarios
    [[ -z "$linea" || "$linea" =~ ^[[:space:]]*# ]] && continue

    # Extraer IP y FQDN (separados por espacio o tabulador)
    ip=$(echo "$linea" | awk '{print $1}')
    fqdn=$(echo "$linea" | awk '{print $2}')

    if [[ -z "$ip" ]]; then
        echo "AVISO: Línea mal formada, se omite: $linea" >&2
        continue
    fi

    # Si la línea solo trae la IP, se descarga directamente contra la IP
    if [[ -z "$fqdn" ]]; then
        fqdn="$ip"
    fi

    ACTUAL=$((ACTUAL + 1))
    if [[ "$TOTAL" -gt 0 ]]; then
        PORCENTAJE=$((ACTUAL * 100 / TOTAL))
    else
        PORCENTAJE=100
    fi

    echo "=============================================="
    echo "[$ACTUAL/$TOTAL - $PORCENTAJE%] Descargando: $fqdn (IP: $ip)"
    echo "=============================================="

    # Directorio de trabajo para esta descarga
    dir_trabajo="$DIRECTORIO_DESCARGAS/${ip}_${fqdn//[^A-Za-z0-9._-]/_}"
    mkdir -p "$dir_trabajo"

    # wget con las opciones solicitadas, sin binarios:
    # -e robots=off  -> ignora robots.txt
    # -U "$USER_AGENT" -> simula un Chrome real en Windows
    # --header        -> Accept y Accept-Language como un navegador
    # --no-check-certificate -> no validar certificado
    # --tries=2 --timeout=10 -> maximo 2 intentos y 10 s por operacion,
    #   para no quedarse minutos con cada IP que no responde
    # --reject       -> no descarga imágenes ni otros binarios
    # --ignore-case  -> también rechaza FOTO.JPG o doc.PDF en mayúsculas
    # Sin -p: no baja requisites de página (imágenes, etc.);
    # solo recursivo de páginas y texto enlazado.
    wget --tries=2 --timeout=10 --connect-timeout=5 \
         --limit-rate="$LIMITE" \
         --no-clobber \
         --convert-links \
         --random-wait \
         -r -E \
         --ignore-case \
         --reject "$RECHAZAR" \
         -e robots=off \
         -U "$USER_AGENT" \
         --header="Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
         --header="Accept-Language: es-ES,es;q=0.9,en;q=0.8" \
         --no-check-certificate \
         -P "$dir_trabajo" \
         "http://$fqdn/"

    if [[ $? -ne 0 ]]; then
        echo "AVISO: La descarga de $fqdn ha devuelto error, se continúa." >&2
    fi

    # --- Extraer el texto de todos los ficheros descargados y pegarlos ---
    echo "" >> "$FICHERO_SALIDA"
    echo "########## INICIO: $ip - $fqdn ##########" >> "$FICHERO_SALIDA"

    # Recorrer todos los ficheros descargados (en orden)
    find "$dir_trabajo" -type f -print0 | sort -z | while IFS= read -r -d '' f; do
        # Cabecera con la ruta del fichero
        echo "" >> "$FICHERO_SALIDA"
        echo "----- ARCHIVO: $f -----" >> "$FICHERO_SALIDA"

        # Excluir .js grandes de librerias (jquery, moment-timezone, etc.):
        # son texto ASCII empaquetado y ensucian el fichero final.
        tamano=$(wc -c < "$f")
        # Nombre en minusculas para cazar tambien .Js, .MJS y los
        # ficheros con version en la URL, tipo libreria.js?v=123
        nombre_min=$(basename "$f" | tr '[:upper:]' '[:lower:]')
        case "$nombre_min" in
            *.js|*.js\?*|*.mjs|*.mjs\?*|*.cjs|*.cjs\?*)
                if [[ "$tamano" -gt "$MAX_JS" ]]; then
                    echo "[JS grande omitido: $(basename "$f") - $tamano bytes]" >> "$FICHERO_SALIDA"
                    continue
                fi
                ;;
        esac

        # Segunda capa: grep -I ignora binarios por contenido.
        # Solo se pega si es texto; si es binario, se omite.
        if grep -Iq . "$f"; then
            # Quitar posibles bytes NUL por seguridad
            tr -d '\000' < "$f" >> "$FICHERO_SALIDA"
            echo "" >> "$FICHERO_SALIDA"
        else
            echo "[Contenido binario omitido: $(basename "$f")]" >> "$FICHERO_SALIDA"
        fi
    done

    echo "########## FIN: $ip - $fqdn ##########" >> "$FICHERO_SALIDA"

done < "$FICHERO_IPS"

echo ""
echo "=============================================="
echo "Proceso finalizado."
echo "Fichero unificado: $FICHERO_SALIDA"
echo "Descargas en:      $DIRECTORIO_DESCARGAS"
echo "=============================================="
