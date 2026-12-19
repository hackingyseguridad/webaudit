#!/bin/bash
#
# Uso: ./descargarweb2.sh
# El fichero ip.txt debe contener líneas con el formato:
#   IP FQDN dominio
# Ejemplo:
#   192.168.1.10 www.ejemplo.com
#   10.0.0.5    otra.web.org
#
# Requiere: wget, sed, awk

set -u

FICHERO_IPS="ip.txt"
FICHERO_SALIDA="paginas_unidas.txt"
DIRECTORIO_DESCARGAS="./descargas"
COOKIES=""
LIMITE="100k"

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

# --- Procesar cada línea de ip.txt ---
# Se ignoran líneas vacías y comentarios (#)
while IFS= read -r linea; do
    # Saltar líneas vacías o comentarios
    [[ -z "$linea" || "$linea" =~ ^[[:space:]]*# ]] && continue

    # Extraer IP y FQDN (separados por espacio o tabulador)
    ip=$(echo "$linea" | awk '{print $1}')
    fqdn=$(echo "$linea" | awk '{print $2}')

    if [[ -z "$ip" || -z "$fqdn" ]]; then
        echo "AVISO: Línea mal formada, se omite: $linea" >&2
        continue
    fi

    echo "=============================================="
    echo "Descargando: $fqdn (IP: $ip)"
    echo "=============================================="

    # Directorio de trabajo para esta descarga
    dir_trabajo="$DIRECTORIO_DESCARGAS/${ip}_${fqdn//[^A-Za-z0-9._-]/_}"
    mkdir -p "$dir_trabajo"

    # wget con las opciones solicitadas
    # -e robots=off  -> ignora robots.txt
    # -U mozilla     -> User-Agent
    # --no-check-certificate -> no validar certificado
    wget --limit-rate="$LIMITE" \
         --no-clobber \
         --convert-links \
         --random-wait \
         -r -p -E \
         -e robots=off \
         -U mozilla \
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

        # Heurística: si es HTML/PHP/JS/CSS/texto, se pega tal cual;
        # si es binario, se omite.
        if file "$f" | grep -qiE 'text|html|xml|json|javascript|css|empty'; then
            # Convertir entidades HTML / saltos básicos opcionalmente
            # Aquí se pega el contenido tal cual (con estructura HTML).
            cat "$f" >> "$FICHERO_SALIDA"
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
