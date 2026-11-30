#!/bin/bash
# Actualitza la taula GeoIP de Comenta (país i regió) a partir de DB-IP City Lite.
# Font: https://db-ip.com/db/download/ip-to-city-lite (CC BY 4.0, atribució a DB-IP.com)
#
# Ús (com a root, perquè escriu a /usr/local/share/GeoIP):
#   sudo bash actualitzar_geoip.sh           # només si la taula té 28 dies o més
#   sudo bash actualitzar_geoip.sh --force   # actualitzar ara sigui com sigui
#
# Programació (sudo crontab -e). Diari i en arrencar: si el servidor estava
# apagat quan tocava, s'actualitza el primer dia que estigui engegat.
#   30 4 * * * /bin/bash /opt/shiny-server/samples/sample-apps/Comenta/inst/scripts/actualitzar_geoip.sh >> /var/log/comenta_geoip.log 2>&1
#   @reboot sleep 300 && /bin/bash /opt/shiny-server/samples/sample-apps/Comenta/inst/scripts/actualitzar_geoip.sh >> /var/log/comenta_geoip.log 2>&1

set -euo pipefail

DESTI="${COMENTA_GEOIP_DB:-/usr/local/share/GeoIP/comenta_geoip.rds}"
DIES_MAXIM=28

# Sortir si la taula és recent (llevat de --force)
if [ "${1:-}" != "--force" ] && [ -f "$DESTI" ]; then
  EDAT_DIES=$(( ( $(date +%s) - $(stat -c %Y "$DESTI") ) / 86400 ))
  if [ "$EDAT_DIES" -lt "$DIES_MAXIM" ]; then
    exit 0
  fi
  echo "[$(date '+%F %T')] La taula té $EDAT_DIES dies"
fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "[$(date '+%F %T')] Actualitzant GeoIP -> $DESTI"

# Fitxer del mes actual; si encara no s'ha publicat, el del mes anterior
for MES in "$(date +%Y-%m)" "$(date -d '-1 month' +%Y-%m)"; do
  URL="https://download.db-ip.com/free/dbip-city-lite-${MES}.csv.gz"
  if curl -sSf -o "$TMP/dbip.csv.gz" "$URL"; then
    echo "Descarregat: $URL"
    break
  fi
done

if [ ! -s "$TMP/dbip.csv.gz" ]; then
  echo "ERROR: no s'ha pogut descarregar la base de dades DB-IP" >&2
  exit 1
fi

# Preparar a un fitxer temporal i substituir de cop (l'app no veu mai un fitxer a mitges)
mkdir -p "$(dirname "$DESTI")"
Rscript -e "Comenta::preparar_geoip('$TMP/dbip.csv.gz', '$DESTI.tmp')"
mv "$DESTI.tmp" "$DESTI"
chmod 644 "$DESTI"

echo "[$(date '+%F %T')] Fet"
