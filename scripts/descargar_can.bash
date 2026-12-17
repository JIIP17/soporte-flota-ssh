#!/usr/bin/env bash
# descargar_can.bash - descarga los registros CAN de un equipo en un rango de minutos.
# Uso: descargar_can.bash ID_EQUIPO INICIO FIN     (formato AAAA_MM_DD-HH_MM)
#
# Busca la carpeta remota entre las de FLOTA_DIRS_CAN (separadas por espacios)
# y copia, minuto a minuto, los archivos cuyo nombre empieza por la marca de tiempo.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/comun.bash"

ID="${1:?Uso: $0 ID INICIO FIN}"
INICIO="${2:?Falta INICIO}"
FIN="${3:?Falta FIN}"
DIRS_CAN="${FLOTA_DIRS_CAN:-/data/ssd/can_log /data/ssd/can_data}"

read -r IP _ < <(buscar_equipo "$ID")
if [[ -z "${IP:-}" ]]; then
    echo "ERROR: el equipo $ID no está en el inventario."
    exit 1
fi

echo "==> Conectando con el equipo $ID ($IP)..."
RUTA_REMOTA=""
for d in $DIRS_CAN; do
    if remoto "$IP" "[ -d '$d' ]"; then
        RUTA_REMOTA="$d"
        break
    fi
done
if [[ -z "$RUTA_REMOTA" ]]; then
    echo "ERROR: ninguna carpeta CAN encontrada ($DIRS_CAN)."
    exit 1
fi

DESTINO="$FLOTA_DESTINO/$(carpeta_dia "$INICIO")/${ID}-CAN-${INICIO}_${FIN}"
mkdir -p "$DESTINO"

echo "==> Rango:   $INICIO -> $FIN"
echo "==> Remoto:  $RUTA_REMOTA"
echo "==> Destino: $DESTINO"
echo "---------------------------------------------------"

a_fecha() {
    local t="$1" d h
    d="${t%%-*}"; h="${t#*-}"
    echo "${d//_/-} ${h/_/:}:00"
}

actual=$(date -d "$(a_fecha "$INICIO")" +%s)
final=$(date -d "$(a_fecha "$FIN")" +%s)
copiados=0

while [[ $actual -le $final ]]; do
    ts=$(date -d "@$actual" +%Y_%m_%d-%H_%M)
    if "${PREFIJO[@]}" scp "${SSH_OPTS[@]}" -q \
        "$FLOTA_USUARIO@$IP:$RUTA_REMOTA/${ts}*" "$DESTINO/" 2>/dev/null; then
        echo "  $ts ... OK"
        copiados=$((copiados + 1))
    else
        echo "  $ts ... sin archivos"
    fi
    actual=$((actual + 60))
done

echo "---------------------------------------------------"
if [[ $copiados -eq 0 ]]; then
    echo "No se copió ningún archivo."
    rmdir "$DESTINO" 2>/dev/null || true
    exit 1
fi
echo "Listo: $copiados minutos copiados en $DESTINO"
