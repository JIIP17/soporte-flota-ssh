#!/usr/bin/env bash
# detener_tarea.bash - detiene a la fuerza el proceso gestor de tareas de un equipo.
# Uso: detener_tarea.bash ID_EQUIPO
#
# El nombre del proceso se configura con FLOTA_PROCESO_TAREA.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/comun.bash"

ID="${1:?Uso: $0 ID_EQUIPO}"
PROCESO="${FLOTA_PROCESO_TAREA:-gestor_tareas}"
read -r IP _ < <(buscar_equipo "$ID")

if [[ -z "${IP:-}" ]]; then
    echo "ERROR: el equipo $ID no está en el inventario."
    exit 1
fi

echo "Deteniendo '$PROCESO' en $ID ($IP)..."
rc=0
remoto "$IP" "pkill -9 '$PROCESO'" || rc=$?
case $rc in
    0) echo "Proceso '$PROCESO' detenido." ;;
    1) echo "No había un proceso con ese nombre." ;;
    *) echo "ERROR: falló la conexión o el comando (código $rc)."; exit 1 ;;
esac
