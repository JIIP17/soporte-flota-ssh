#!/usr/bin/env bash
# snapshot_diagnostico.bash - genera en el equipo un .tar con las carpetas de
# diagnóstico de un rango de tiempo y lo descarga.
# Uso: snapshot_diagnostico.bash ID_EQUIPO INICIO FIN   (formato AAAA_MM_DD-HH_MM)
#
# En el equipo, las carpetas de diagnóstico están en
#   $FLOTA_RAIZ_DATOS/<disco>/fallback      (una carpeta por marca de tiempo)
# y el .tar se deja en
#   $FLOTA_RAIZ_DATOS/<disco>/fallback_out
# <disco> es la tercera columna del inventario (ssd, hdd...).
# El empaquetado lo hace recolector_instantaneas.py, que se copia al equipo si falta.
set -euo pipefail
DIR_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR_SCRIPTS/comun.bash"

ID="${1:?Uso: $0 ID INICIO FIN}"
INICIO="${2:?Falta INICIO}"
FIN="${3:?Falta FIN}"
RAIZ_DATOS="${FLOTA_RAIZ_DATOS:-/data}"
RECOLECTOR_REMOTO="${FLOTA_RECOLECTOR_REMOTO:-/tmp/recolector_instantaneas.py}"

read -r IP DISCO < <(buscar_equipo "$ID")
if [[ -z "${IP:-}" ]]; then
    echo "ERROR: el equipo $ID no está en el inventario."
    exit 1
fi
[[ "$DISCO" == "-" ]] && DISCO="ssd"

ENTRADA="$RAIZ_DATOS/$DISCO/fallback"
SALIDA="$RAIZ_DATOS/$DISCO/fallback_out"
ARCHIVO="${INICIO}-${FIN}_snapshot.tar"
DESTINO="$FLOTA_DESTINO/$(carpeta_dia "$INICIO")/${ID}-bag-${INICIO}"

echo "==> Comprobando que $ID ($IP) responde..."
if ! ping -c 1 -W 1 "$IP" >/dev/null 2>&1; then
    echo "ERROR: el equipo está apagado o fuera de alcance."
    exit 1
fi

echo "==> Verificando carpetas de inicio y fin en el equipo..."
VERIFICAR="
    falta=0
    ls -d $ENTRADA/${INICIO}* >/dev/null 2>&1 || { echo \"Falta: $ENTRADA/${INICIO}*\"; falta=1; }
    ls -d $ENTRADA/${FIN}*    >/dev/null 2>&1 || { echo \"Falta: $ENTRADA/${FIN}*\"; falta=1; }
    if [ \$falta -eq 1 ]; then echo 'Carpetas disponibles:'; ls -m $ENTRADA; exit 2; fi
"
if ! remoto "$IP" "$VERIFICAR"; then
    echo "ERROR: no están las carpetas del rango pedido."
    exit 1
fi

if ! remoto "$IP" "[ -f '$RECOLECTOR_REMOTO' ]"; then
    echo "==> Copiando el recolector al equipo..."
    "${PREFIJO[@]}" scp "${SSH_OPTS[@]}" -q \
        "$DIR_SCRIPTS/recolector_instantaneas.py" "$FLOTA_USUARIO@$IP:$RECOLECTOR_REMOTO"
fi

mkdir -p "$DESTINO"
echo "==> Rango: $INICIO -> $FIN"

# Paso 1: generar el .tar en el equipo, con barra de progreso local.
remoto "$IP" "python3 '$RECOLECTOR_REMOTO' -input '$ENTRADA' -output '$SALIDA' -start '$INICIO' -end '$FIN'" &
PID=$!
barra=""
while kill -0 "$PID" 2>/dev/null; do
    barra="${barra}#"
    echo -ne "\rGenerando snapshot: [${barra: -50}]"
    sleep 1
done
echo
if ! wait "$PID"; then
    echo "ERROR: falló la generación del snapshot."
    exit 1
fi
echo "OK: snapshot generado en $SALIDA/$ARCHIVO"

# Paso 2: descargarlo.
echo "==> Descargando..."
if ! traer "$IP" "$SALIDA/$ARCHIVO" "$DESTINO"; then
    echo "ERROR: falló la transferencia de $ARCHIVO"
    exit 1
fi
echo "Listo: $DESTINO/$ARCHIVO"
