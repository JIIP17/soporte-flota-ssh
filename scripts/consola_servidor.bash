#!/usr/bin/env bash
# consola_servidor.bash - abre una sesión interactiva en el servidor de gestión
# de la flota (despliegue de mapas, parámetros, firmware...) y lanza su menú.
# No necesita número de equipo.
#
# Configuración:
#   FLOTA_SERVIDOR        host o IP del servidor de gestión (obligatorio)
#   FLOTA_SERVIDOR_USUARIO usuario en ese servidor (obligatorio)
#   FLOTA_SERVIDOR_MENU   comando del menú (por defecto «menu.sh»)
# Autenticación: clave SSH (FLOTA_CLAVE_SSH) o, si hace falta, SSHPASS.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/comun.bash"

SERVIDOR="${FLOTA_SERVIDOR:?Define FLOTA_SERVIDOR}"
USUARIO="${FLOTA_SERVIDOR_USUARIO:?Define FLOTA_SERVIDOR_USUARIO}"
MENU="${FLOTA_SERVIDOR_MENU:-menu.sh}"

clear
echo "============================================="
echo " Consola del servidor de gestión"
echo "============================================="
echo " Opciones habituales del menú remoto:"
echo "   - Publicar paquete de software"
echo "   - Mapa vectorial / nube de puntos"
echo "   - Parámetros de calibración y del vehículo"
echo "   - Actualizar MCU, firmware de switch y lidar"
echo "   - Sincronización de hora"
echo "============================================="
echo " Conectando con $SERVIDOR ..."
sleep 1

# La sesión queda abierta (exec bash) al salir del menú.
"${PREFIJO[@]}" ssh "${SSH_OPTS[@]}" -t "$USUARIO@$SERVIDOR" "$MENU; exec bash" || true

echo
echo "Conexión cerrada."
