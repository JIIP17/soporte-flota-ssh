# soporte-flota-ssh

Herramienta de soporte remoto para una flota de equipos Linux embebidos (NVIDIA
Jetson o similares): un lanzador gráfico y un conjunto de scripts que, por SSH,
reinician equipos, detienen procesos, descargan registros CAN y logs, y generan
paquetes de diagnóstico de un rango de tiempo.

> **English summary.** Remote-support toolkit for a fleet of embedded Linux
> devices (NVIDIA). A GTK3 launcher (Python, plus a native C/XFCE variant) and
> a Windows Forms panel open terminals that run Bash scripts over SSH: restart
> the software stack, kill a stuck task, download CAN logs minute by minute,
> build and fetch a diagnostic snapshot for a time window, browse and download
> logs (also from a secondary computer reachable only through the device), and
> open the fleet management server console. Built and used in production to
> support a fleet of 50+ autonomous vehicles. Key-based authentication; no
> credentials in the code. MIT licensed.

## Problema

En una operación con más de 50 vehículos autónomos, cada incidencia (un equipo
que se cuelga, una tarea atascada, una falla que hay que analizar) exigía
conectarse a mano por SSH, buscar la IP del vehículo, localizar los archivos
del minuto exacto y copiarlos. Eran muchos pasos repetidos, con errores y bajo
presión de tiempo.

Esta herramienta reduce cada caso a **escribir el número de equipo, elegir el
rango de tiempo y pulsar un botón**. Admite varios equipos a la vez (uno por
terminal).

## Funciones

- **Reiniciar** la pila de software del equipo (comando configurable).
- **Detener tarea**: mata el proceso gestor de tareas cuando queda colgado.
- **Descargar log CAN** de un rango de minutos: detecta la carpeta CAN del
  equipo y copia los archivos minuto a minuto, informando qué minutos faltan.
- **Snapshot de diagnóstico**: verifica que existan las carpetas de inicio y fin,
  empaqueta en el propio equipo las carpetas del rango
  (`recolector_instantaneas.py`), muestra una barra de progreso y descarga el
  `.tar` con `rsync`.
- **Descargar logs** del computador principal o de un **computador secundario**
  de la red interna del equipo (por salto SSH a través del principal). Lista los
  logs con su tamaño, deja elegir uno y, si es una carpeta, la comprime en el
  equipo, la descarga y borra el temporal remoto.
- **Consola del servidor de gestión**: sesión interactiva con el menú de
  despliegue (mapas, parámetros, firmware, sincronización de hora).
- **Varios equipos a la vez**: `101 102 103` abre una terminal por equipo.
- **Windows**: panel equivalente que ejecuta los scripts en WSL, más un
  descargador de logs y un túnel SSH que solo usan PuTTY (plink/pscp + Pageant).
- Descargas ordenadas por día: `~/Documents/MMDD/<equipo>-.../`.

## Arquitectura

```
 ┌───────────────────────────┐
 │ lanzador_flota.py (GTK3)  │   o lanzador_flota.c (XFCE)
 │ windows/panel_flota.ps1   │   o windows/descargar_log_plink.ps1
 └─────────────┬─────────────┘
               │ abre una terminal por equipo
               ▼
 ┌───────────────────────────┐   vehiculos.txt  (id  ip  disco)
 │ scripts/*.bash            │◄─ config.env     (usuario, rutas, comandos)
 │   └─ comun.bash           │   ~/.ssh/id_ed25519
 └─────────────┬─────────────┘
               │ ssh / scp / rsync
               ▼
 ┌───────────────────────────┐   salto SSH   ┌──────────────────────┐
 │ Equipo (Linux embebido,   │──────────────►│ Computador secundario│
 │ NVIDIA): logs, CAN,       │               │ (red interna)        │
 │ carpetas de diagnóstico   │               └──────────────────────┘
 └───────────────────────────┘
               ▲
               │ ssh -t
 ┌───────────────────────────┐
 │ Servidor de gestión       │  (consola_servidor.bash)
 └───────────────────────────┘
```

## Estructura

```
soporte-flota-ssh/
├── lanzador_flota.py          lanzador GTK3 (Python)
├── lanzador_flota.c           lanzador nativo C + GTK3 + libxfce4ui
├── lanzador_flota.desktop     acceso directo de escritorio
├── config.ejemplo.env         plantilla de configuración
├── vehiculos.ejemplo.txt      plantilla de inventario (IPs de documentación)
├── scripts/
│   ├── comun.bash             configuración, inventario y envoltorios SSH
│   ├── reiniciar.bash
│   ├── detener_tarea.bash
│   ├── descargar_can.bash
│   ├── snapshot_diagnostico.bash
│   ├── recolector_instantaneas.py   se ejecuta en el equipo
│   ├── descargar_logs.bash
│   └── consola_servidor.bash
└── windows/
    ├── panel_flota.ps1        panel Windows Forms (usa WSL)
    ├── descargar_log_plink.ps1
    └── tunel_ssh.ps1
```

## La interfaz

Ventana oscura de 450 × 700 px:

- Cabecera «Soporte de flota» y el rótulo «PANEL DE CONTROL».
- Recuadro «Configuración de la tarea» con tres campos: **Equipo(s)**,
  **Inicio** y **Fin** (los dos últimos se rellenan con la hora actual en
  formato `AAAA_MM_DD-HH_MM`).
- Siete botones azules con icono: Reiniciar, Detener tarea, Descargar log CAN,
  Snapshot diagnóstico, Log principal, Log secundario y Consola del servidor.
- Cada botón abre una terminal con título «Acción – equipo» que muestra el
  avance y espera Enter antes de cerrarse.

El lanzador valida los identificadores de equipo y el formato de las fechas
antes de ejecutar nada, y pasa los argumentos entrecomillados a la terminal.

## Requisitos

**Estación Linux (lanzador):** Python 3.8+, PyGObject con GTK 3
(`sudo apt install python3-gi gir1.2-gtk-3.0`), una terminal
(gnome-terminal, konsole, xfce4-terminal o xterm), `openssh-client`, `rsync`,
`coreutils` (GNU `date`, `numfmt`). Opcional: `sshpass` (solo para flotas que
aún no aceptan claves).

**Variante en C:** `gcc`, `libgtk-3-dev`, `libxfce4ui-2-dev`.

**Equipos:** servidor SSH, `python3`, `rsync`, `tar`.

**Windows:** PowerShell 5+, y WSL (para `panel_flota.ps1`) o PuTTY con
Pageant (para `descargar_log_plink.ps1` y `tunel_ssh.ps1`).

## Configuración

1. Inventario de equipos:

   ```bash
   cp vehiculos.ejemplo.txt vehiculos.txt
   ```

   Una línea por equipo: `ID  IP  DISCO`. `vehiculos.txt` está en `.gitignore`.

2. Configuración:

   ```bash
   cp config.ejemplo.env config.env
   ```

   | Variable | Uso |
   |---|---|
   | `FLOTA_USUARIO` | usuario SSH en los equipos (obligatoria) |
   | `FLOTA_CLAVE_SSH` | clave privada (por defecto `~/.ssh/id_ed25519`) |
   | `FLOTA_INVENTARIO` | ruta del inventario |
   | `FLOTA_DESTINO` | carpeta local de descargas |
   | `FLOTA_CMD_REINICIO` | comando de reinicio en el equipo |
   | `FLOTA_PROCESO_TAREA` | proceso que detiene «Detener tarea» |
   | `FLOTA_RAIZ_DATOS`, `FLOTA_DIRS_CAN`, `FLOTA_DIR_LOGS`, `FLOTA_PATRON_LOGS` | rutas en el equipo |
   | `FLOTA_HOST_INTERNO` | computador secundario de la red interna |
   | `FLOTA_SERVIDOR`, `FLOTA_SERVIDOR_USUARIO`, `FLOTA_SERVIDOR_MENU` | servidor de gestión |

3. Credenciales: **solo claves SSH**.

   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519
   ssh-copy-id -i ~/.ssh/id_ed25519.pub operador@192.0.2.10
   ```

   Si algún equipo aún solo acepta contraseña, no la escribas en ningún
   archivo: expórtala en la sesión y los scripts usarán `sshpass -e`, que la
   lee de la variable de entorno `SSHPASS`:

   ```bash
   read -rs SSHPASS && export SSHPASS
   ```

   Las claves de host nuevas se aceptan la primera vez
   (`StrictHostKeyChecking=accept-new`); un cambio posterior se rechaza.

## Uso

Interfaz gráfica:

```bash
python3 lanzador_flota.py
```

Variante en C:

```bash
gcc lanzador_flota.c -o lanzador_flota $(pkg-config --cflags --libs libxfce4ui-2 gtk+-3.0)
./lanzador_flota            # ejecutar desde la raíz del repo
```

Scripts sueltos (también sirven sin interfaz):

```bash
scripts/reiniciar.bash 101
scripts/detener_tarea.bash 101
scripts/descargar_can.bash 101 2026_03_14-10_25 2026_03_14-10_40
scripts/snapshot_diagnostico.bash 101 2026_03_14-10_25 2026_03_14-10_40
scripts/descargar_logs.bash 101 principal
scripts/descargar_logs.bash 101 secundario
scripts/consola_servidor.bash
```

Windows:

```powershell
powershell -ExecutionPolicy Bypass -File windows\panel_flota.ps1
powershell -ExecutionPolicy Bypass -File windows\descargar_log_plink.ps1 -Usuario operador
powershell -ExecutionPolicy Bypass -File windows\tunel_ssh.ps1 -Salto operador@bastion.example.com -Equipo 192.0.2.10 -Usuario operador
```

## Seguridad

- Ninguna contraseña, IP real ni nombre de host en el repositorio: todo sale
  de `config.env` y `vehiculos.txt`, que git ignora.
- Autenticación por clave (OpenSSH o Pageant).
- Las IP de los ejemplos son de documentación (RFC 5737).

## Licencia

MIT © Jose Luis Lipa Cerna. Ver [LICENSE](LICENSE).
