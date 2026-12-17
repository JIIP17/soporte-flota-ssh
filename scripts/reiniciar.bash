#!/usr/bin/env bash
# reiniciar.bash - reinicia la pila de software de un equipo de la flota.
# Uso: reiniciar.bash ID_EQUIPO
#
# El comando de reinicio se configura con FLOTA_CMD_REINICIO
# (por ejemplo «sudo systemctl restart pila-autonoma.service»).
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/comun.bash"

ID="${1:?Uso: $0 ID_EQUIPO}"
CMD="${FLOTA_CMD_REINICIO:-sudo systemctl restart pila-autonoma.service}"
read -r IP _ < <(buscar_equipo "$ID")

echo "========================================"
echo " Reiniciando equipo: $ID"
echo "========================================"

if [[ -z "${IP:-}" ]]; then
    echo " ERROR: el equipo $ID no está en el inventario."
    exit 1
fi

echo " -> IP: $IP"
echo " -> Conectando..."
if remoto "$IP" "$CMD"; then
    echo " OK: reinicio completado."
else
    echo " ERROR: falló la conexión o el comando."
    exit 1
fi
