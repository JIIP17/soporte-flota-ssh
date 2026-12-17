#!/usr/bin/env bash
# comun.bash - funciones compartidas por todos los scripts de soporte.
#
# Se carga con:  source "$(dirname "${BASH_SOURCE[0]}")/comun.bash"
#
# Configuración (variables de entorno o archivo config.env en la raíz del repo):
#   FLOTA_USUARIO        usuario SSH de los equipos (obligatorio)
#   FLOTA_CLAVE_SSH      clave privada SSH (por defecto ~/.ssh/id_ed25519)
#   FLOTA_INVENTARIO     archivo «id ip [disco]» (por defecto vehiculos.txt)
#   FLOTA_DESTINO        carpeta local de descargas (por defecto ~/Documents)
#   SSHPASS              opcional: si la flota aún usa contraseña, se toma de
#                        esta variable con «sshpass -e». Nunca en texto plano.

FLOTA_RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -f "$FLOTA_RAIZ/config.env" ]]; then
    # shellcheck disable=SC1091
    source "$FLOTA_RAIZ/config.env"
fi

FLOTA_CLAVE_SSH="${FLOTA_CLAVE_SSH:-$HOME/.ssh/id_ed25519}"
FLOTA_INVENTARIO="${FLOTA_INVENTARIO:-$FLOTA_RAIZ/vehiculos.txt}"
FLOTA_DESTINO="${FLOTA_DESTINO:-$HOME/Documents}"

if [[ -z "${FLOTA_USUARIO:-}" ]]; then
    echo "ERROR: define FLOTA_USUARIO (ver config.ejemplo.env)." >&2
    exit 1
fi

if [[ ! -f "$FLOTA_INVENTARIO" ]]; then
    echo "ERROR: no existe el inventario $FLOTA_INVENTARIO (copia vehiculos.ejemplo.txt)." >&2
    exit 1
fi

# Opciones SSH: clave privada, alta de claves de host nuevas (no desactiva la
# verificación de claves ya conocidas) y tiempo de espera corto.
SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)
if [[ -f "$FLOTA_CLAVE_SSH" ]]; then
    SSH_OPTS+=(-i "$FLOTA_CLAVE_SSH")
fi

# Prefijo opcional para flotas con contraseña: sshpass la lee de $SSHPASS.
PREFIJO=()
if [[ -n "${SSHPASS:-}" ]]; then
    if ! command -v sshpass >/dev/null 2>&1; then
        echo "ERROR: SSHPASS está definido pero sshpass no está instalado." >&2
        exit 1
    fi
    PREFIJO=(sshpass -e)
fi

# Busca un equipo en el inventario.  Uso: buscar_equipo ID  -> imprime «ip disco»
buscar_equipo() {
    awk -v id="$1" '$1==id {print $2, ($3==""?"-":$3); exit}' "$FLOTA_INVENTARIO"
}

# Ejecuta un comando remoto.  Uso: remoto IP "comando" [opciones ssh extra]
remoto() {
    local ip="$1"; shift
    local cmd="$1"; shift
    "${PREFIJO[@]}" ssh "${SSH_OPTS[@]}" "$@" "$FLOTA_USUARIO@$ip" "$cmd"
}

# Copia con rsync desde el equipo.  Uso: traer IP RUTA_REMOTA DESTINO [ssh extra]
traer() {
    local ip="$1" origen="$2" destino="$3"; shift 3
    local ssh_cmd="ssh" a
    for a in "${SSH_OPTS[@]}" "$@"; do ssh_cmd+=" '$a'"; done
    "${PREFIJO[@]}" rsync -az --info=progress2 -e "$ssh_cmd" \
        "$FLOTA_USUARIO@$ip:$origen" "$destino/"
}

# Carpeta local del día a partir de una marca AAAA_MM_DD-HH_MM -> MMDD
carpeta_dia() {
    echo "$1" | cut -d'_' -f2,3 | cut -d'-' -f1 | tr -d '_'
}
