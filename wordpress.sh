#!/bin/bash
# wordpress.sh - hackingyseguridad.com 2026
# Lee del fichero http.txt, los fqdn o IP y ejecuta wpscan
# solo muestra resultados si detecta WordPress

FICHERO="http.txt"
while read linea; do
    [ -z "$linea" ] && continue
    objetivo=$(echo "$linea" | tr -d ' \r')
    echo "...: $objetivo"
    salida=$(wpscan --url "https://$objetivo" --no-update --random-user-agent 2>&1)
    if echo "$salida" | grep -qiE "WordPress version|WordPress theme|WordPress is installed|XML-RPC seems to be enabled"; then
        echo "=========================================="
        echo "WORDPRESS DETECTADO en: $objetivo"
        echo "=========================================="
        echo "$salida"
        echo ""
    else
        echo "  -> No se dettecto !!!."
    fi
done < "$FICHERO"
echo ""
