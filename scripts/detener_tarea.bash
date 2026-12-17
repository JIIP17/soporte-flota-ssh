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
remoto "$IP" "pkill -9 '$PROCESO'" || echo "(no había un proceso con ese nombre)"
echo "Proceso '$PROCESO' detenido."
