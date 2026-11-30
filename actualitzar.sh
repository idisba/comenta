#!/bin/bash
# Actualitza TOTES les còpies instal·lades del paquet Comenta i reinicia Shiny Server.
#
# Per què cal: el paquet existeix en dues llibreries i cadascuna l'usa algú diferent:
#   - llibreria de l'usuari (~/R/...)            -> RStudio, run_public() i companyia
#   - llibreria del sistema (site-library)        -> Shiny Server (usuari 'shiny'),
#                                                   inclosa la carpeta comenta-server
# Si només se n'actualitza una, les apps veuen versions diferents.
#
# Ús (des de qualsevol carpeta):
#   bash /opt/shiny-server/samples/sample-apps/Comenta/actualitzar.sh
# Després, a RStudio: Session -> Restart R

set -euo pipefail

PAQUET_DIR="/opt/shiny-server/samples/sample-apps/Comenta"
LIB_SISTEMA="/usr/local/lib/R/site-library"

# Usuari real: si s'executa amb sudo, el que ha cridat sudo (no root)
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
  COM_USUARI=(sudo -u "$SUDO_USER" -H)
else
  COM_USUARI=()
fi
LIB_USUARI=$("${COM_USUARI[@]}" Rscript -e 'cat(.libPaths()[1])')

cd "$PAQUET_DIR"

echo "🔄 Actualitzant el paquet Comenta"
echo ""

# 1. Llibreria de l'usuari (RStudio), amb l'usuari real
echo "📦 1/3 Llibreria de l'usuari: $LIB_USUARI"
LOG_USUARI=$(mktemp /tmp/comenta_install_usuari.XXXX.log)
chmod 666 "$LOG_USUARI"
"${COM_USUARI[@]}" R CMD INSTALL --no-multiarch -l "$LIB_USUARI" . > "$LOG_USUARI" 2>&1 \
  || { echo "❌ Error instal·lant (vegeu $LOG_USUARI)"; exit 1; }
echo "   ✅ Fet"

# 2. Llibreria del sistema (Shiny Server). Cal sudo.
echo "📦 2/3 Llibreria del sistema: $LIB_SISTEMA (demana sudo)"
sudo R CMD INSTALL --no-multiarch -l "$LIB_SISTEMA" . > /tmp/comenta_install_sistema.log 2>&1 \
  || { echo "❌ Error instal·lant (vegeu /tmp/comenta_install_sistema.log)"; exit 1; }
echo "   ✅ Fet"

# 3. Reiniciar Shiny Server perquè els processos R carreguin el paquet nou
echo "🔁 3/3 Reiniciant Shiny Server"
sudo systemctl restart shiny-server
echo "   ✅ Fet"

# Verificació: l'app de cada còpia ha de ser idèntica a la font
echo ""
echo "🔍 Verificació (inst/public vs còpies instal·lades)"
for LIB in "$LIB_USUARI" "$LIB_SISTEMA"; do
  if diff -rq --exclude=temp inst/public "$LIB/Comenta/public" > /dev/null; then
    echo "   ✅ $LIB"
  else
    echo "   ⚠️  $LIB té diferències amb inst/public"
  fi
done

echo ""
echo "✅ Tot actualitzat. Ara:"
echo "   • RStudio: Session -> Restart R"
echo "   • Navegador: recàrrega forçada (Ctrl+Shift+R) si hi ha canvis de JavaScript"
echo ""
echo "Apps:"
echo "   • library(Comenta); run_colab() / run_pdf() / run_grafics() / run_public()"
echo "   • https://<servidor>/shiny/sample-apps/comenta-server/{colab,pdf,grafics,public}/"
