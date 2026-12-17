#!/usr/bin/env bash
# descargar_logs.bash - lista los logs de un equipo y descarga el que elijas.
# Uso: descargar_logs.bash ID_EQUIPO [principal|secundario]
#
#   principal   el computador principal del equipo (IP del inventario).
#   secundario  un segundo computador en la red interna del equipo
#               (FLOTA_HOST_INTERNO), alcanzado a través del principal
#               como salto SSH.
#
# Si el elemento elegido es una carpeta, se comprime en el equipo, se descarga
# el .tar.gz y luego se borra la copia temporal remota.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/comun.bash"

ID="${1:?Uso: $0 ID [principal|secundario]}"
MODO="${2:-principal}"
DIR_LOGS="${FLOTA_DIR_LOGS:-/var/log/pila}"
PATRON="${FLOTA_PATRON_LOGS:-*}"

read -r IP _ < <(buscar_equipo "$ID")
if [[ -z "${IP:-}" ]]; then
    echo "ERROR: el equipo $ID no está en el inventario."
    exit 1
fi

EXTRA=()
case "$MODO" in
    principal)
        HOST="$IP"; SUB="principal" ;;
    secundario)
        HOST="${FLOTA_HOST_INTERNO:?Define FLOTA_HOST_INTERNO para el modo secundario}"
        SUB="secundario"
        printf -v SALTO '%q ' "${PREFIJO[@]}" ssh "${SSH_OPTS[@]}" -W %h:%p "$FLOTA_USUARIO@$IP"
        EXTRA=(-o "ProxyCommand=$SALTO") ;;
    *)
        echo "Modo desconocido: $MODO (usa principal o secundario)"; exit 1 ;;
esac

DESTINO="$FLOTA_DESTINO/$(date +%m%d)/${ID}-log/$SUB"
mkdir -p "$DESTINO"

echo "==> Equipo $ID, computador $SUB ($HOST)"
echo "==> Carpeta remota: $DIR_LOGS"
echo "==> Destino: $DESTINO"

# Paso 1: lista de archivos y carpetas con su tamaño.
LISTAR="find '$DIR_LOGS' -maxdepth 1 -mindepth 1 \( -type f -o -type d \) -name '$PATRON' -printf '%p||%s\n' | sort"
mapfile -t lineas < <(remoto "$HOST" "$LISTAR" "${EXTRA[@]}" 2>/dev/null || true)

if [[ ${#lineas[@]} -eq 0 ]]; then
    echo "No hay logs que coincidan en $HOST."
    exit 1
fi

# Paso 2: mostrar opciones.
archivos=()
echo "Logs encontrados:"
for i in "${!lineas[@]}"; do
    ruta="${lineas[$i]%%||*}"
    bytes="${lineas[$i]##*||}"
    archivos+=("$ruta")
    printf "[%d] %s (%s)\n" "$i" "$ruta" "$(numfmt --to=iec --suffix=B "$bytes" 2>/dev/null || echo "$bytes B")"
done

# Paso 3: elegir.
read -r -p "Número del log a descargar: " opcion
if ! [[ "$opcion" =~ ^[0-9]+$ ]] || (( opcion >= ${#archivos[@]} )); then
    echo "Opción no válida."
    exit 1
fi
elegido="${archivos[$opcion]}"
echo "==> Elegido: $elegido"

# Paso 4: si es carpeta, comprimirla en el equipo.
es_dir=$(remoto "$HOST" "[ -d '$elegido' ] && echo si || echo no" "${EXTRA[@]}")
if [[ "$es_dir" == "si" ]]; then
    base=$(basename "$elegido")
    padre=$(dirname "$elegido")
    tar_remoto="/tmp/${base}.tar.gz"
    echo "Es una carpeta: comprimiendo en el equipo..."
    remoto "$HOST" "tar -czf '$tar_remoto' -C '$padre' '$base'" "${EXTRA[@]}" || {
        echo "ERROR: no se pudo comprimir en el equipo."
        exit 1
    }
    elegido="$tar_remoto"
fi

# Paso 5: transferir con barra de progreso.
echo "==> Transfiriendo..."
traer "$HOST" "$elegido" "$DESTINO" "${EXTRA[@]}"

# Paso 6: limpiar el comprimido temporal remoto.
if [[ "$es_dir" == "si" ]]; then
    remoto "$HOST" "rm -f '$elegido'" "${EXTRA[@]}"
fi

echo "Listo: descargado en $DESTINO"
