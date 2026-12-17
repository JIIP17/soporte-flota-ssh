#!/usr/bin/env python3
"""Lanzador GTK3 para el soporte remoto de una flota de equipos Linux embebidos.

Cada botón abre una terminal y ejecuta uno de los scripts de ./scripts con el
número de equipo (o varios, separados por espacios) y, si hace falta, el rango
de tiempo AAAA_MM_DD-HH_MM.
"""
import os
import re
import shlex
import shutil
import subprocess
from datetime import datetime

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, Gtk, Pango  # noqa: E402

# etiqueta: (script, argumentos que recibe, icono)
#   "id"       -> script ID
#   "rango"    -> script ID INICIO FIN
#   "ninguno"  -> script (no usa equipo)
ACCIONES = {
    "Reiniciar":            ("reiniciar.bash", "id", "view-refresh-symbolic"),
    "Detener tarea":        ("detener_tarea.bash", "id", "process-stop-symbolic"),
    "Descargar log CAN":    ("descargar_can.bash", "rango", "drive-harddisk-symbolic"),
    "Snapshot diagnóstico": ("snapshot_diagnostico.bash", "rango", "camera-photo-symbolic"),
    "Log principal":        ("descargar_logs.bash principal", "id", "document-save-symbolic"),
    "Log secundario":       ("descargar_logs.bash secundario", "id", "document-save-symbolic"),
    "Consola del servidor": ("consola_servidor.bash", "ninguno", "network-server-symbolic"),
}

TERMINALES = ["gnome-terminal", "konsole", "xfce4-terminal", "xterm"]
ID_VALIDO = re.compile(r"^[A-Za-z0-9_-]+$")
MARCA_VALIDA = re.compile(r"^\d{4}_\d{2}_\d{2}-\d{2}_\d{2}$")

CSS = """
window { background-color: #1e272e; color: #dcdde1; }
headerbar { background-color: #2f3640; color: #f5f6fa; border: none; }
headerbar .title { font-weight: bold; font-size: 14px; }
.firma { color: #39ff14; font-weight: bold; font-size: 11px; }
box { padding: 5px; }
frame { background-color: #2f3640; border-radius: 8px; border: 1px solid #353b48; padding: 10px; }
label { color: #f5f6fa; font-weight: bold; }
entry { background-color: #353b48; color: white; border-radius: 4px; padding: 5px;
        border: 1px solid #718093; caret-color: white; }
entry:focus { border-color: #00a8ff; }
button { background-image: none; background-color: #353b48; color: #f5f6fa;
         border: 1px solid #2f3640; border-radius: 6px; padding: 8px; margin: 2px;
         font-weight: bold; transition: all 200ms ease; }
button:hover { background-color: #3d4c53; border-color: #7f8fa6; }
button:active { background-color: #192a56; }
button.suggested-action { background-color: #0097e6; color: white; border: 1px solid #0097e6; }
button.suggested-action:hover { background-color: #00a8ff; border-color: #00a8ff; }
#cabecera { color: #00a8ff; }
"""


def detectar_terminal():
    for t in TERMINALES:
        if shutil.which(t):
            return t
    return None


def ahora():
    return datetime.now().strftime("%Y_%m_%d-%H_%M")


class Lanzador(Gtk.Window):
    def __init__(self):
        super().__init__()
        Gtk.Settings.get_default().set_property("gtk-application-prefer-dark-theme", True)
        self.set_default_size(450, 700)
        self.set_border_width(15)
        self.set_position(Gtk.WindowPosition.CENTER)

        css = Gtk.CssProvider()
        css.load_from_data(CSS.encode("utf-8"))
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

        barra = Gtk.HeaderBar()
        barra.set_show_close_button(True)
        titulo = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        lbl_titulo = Gtk.Label(label="Soporte de flota")
        lbl_titulo.get_style_context().add_class("title")
        lbl_firma = Gtk.Label(label="SSH")
        lbl_firma.get_style_context().add_class("firma")
        titulo.pack_start(lbl_titulo, False, False, 0)
        titulo.pack_start(lbl_firma, False, False, 0)
        barra.set_custom_title(titulo)
        self.set_titlebar(barra)

        self.raiz = os.path.dirname(os.path.abspath(__file__))
        self.dir_scripts = os.path.join(self.raiz, "scripts")
        icono = os.path.join(self.raiz, "icon.png")
        if os.path.exists(icono):
            self.set_icon_from_file(icono)
        else:
            self.set_icon_name("utilities-terminal")

        self.terminal = detectar_terminal()

        caja = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=15)
        self.add(caja)

        cabecera = Gtk.Label(label="PANEL DE CONTROL")
        cabecera.set_name("cabecera")
        attrs = Pango.AttrList()
        attrs.insert(Pango.attr_scale_new(1.5))
        cabecera.set_attributes(attrs)
        caja.pack_start(cabecera, False, False, 5)

        marco = Gtk.Frame()
        caja.pack_start(marco, False, False, 0)
        caja_marco = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        marco.add(caja_marco)
        lbl = Gtk.Label(label="Configuración de la tarea")
        lbl.set_halign(Gtk.Align.START)
        caja_marco.pack_start(lbl, False, False, 0)
        grilla = Gtk.Grid(column_spacing=15, row_spacing=10)
        caja_marco.pack_start(grilla, True, True, 0)

        self.e_equipo = self._fila(grilla, "Equipo(s):", 0, "")
        self.e_equipo.set_placeholder_text("p. ej. 101 o 101 102 103")
        self.e_inicio = self._fila(grilla, "Inicio:", 1, ahora())
        self.e_fin = self._fila(grilla, "Fin:", 2, ahora())

        botones = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        caja.pack_start(botones, True, True, 0)
        for etiqueta, (script, modo, icono_btn) in ACCIONES.items():
            btn = Gtk.Button()
            fila = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            fila.set_halign(Gtk.Align.CENTER)
            fila.pack_start(Gtk.Image.new_from_icon_name(icono_btn, Gtk.IconSize.BUTTON), False, False, 0)
            fila.pack_start(Gtk.Label(label=etiqueta), False, False, 0)
            btn.add(fila)
            btn.get_style_context().add_class("suggested-action")
            btn.connect("clicked", self.ejecutar, etiqueta, script, modo)
            botones.pack_start(btn, False, False, 0)

        pie = Gtk.Label()
        pie.set_markup('<span font_desc="Sans 9" foreground="#bdc3c7">soporte-flota-ssh · MIT</span>')
        caja.pack_end(pie, False, False, 0)

        if not self.terminal:
            self.aviso("No se encontró una terminal compatible.\n"
                       "Instala gnome-terminal, konsole, xfce4-terminal o xterm.")

    @staticmethod
    def _fila(grilla, texto, fila, valor):
        lbl = Gtk.Label(label=texto)
        lbl.set_halign(Gtk.Align.END)
        grilla.attach(lbl, 0, fila, 1, 1)
        entrada = Gtk.Entry()
        entrada.set_text(valor)
        entrada.set_hexpand(True)
        grilla.attach(entrada, 1, fila, 1, 1)
        return entrada

    def ejecutar(self, _boton, etiqueta, script, modo):
        if not self.terminal:
            self.aviso("No hay terminal disponible.")
            return
        partes = script.split()
        ruta = os.path.join(self.dir_scripts, partes[0])
        if not os.path.exists(ruta):
            self.aviso(f"No se encontró el script:\n{ruta}")
            return
        base = ["bash", ruta] + partes[1:]

        if modo == "ninguno":
            self.abrir_terminal(etiqueta, base)
            return

        equipos = self.e_equipo.get_text().split()
        if not equipos:
            self.aviso("Escribe al menos un número de equipo.")
            return
        invalidos = [e for e in equipos if not ID_VALIDO.match(e)]
        if invalidos:
            self.aviso(f"Identificador no válido: {' '.join(invalidos)}")
            return

        inicio = self.e_inicio.get_text().strip()
        fin = self.e_fin.get_text().strip()
        if modo == "rango" and not (MARCA_VALIDA.match(inicio) and MARCA_VALIDA.match(fin)):
            self.aviso("Inicio y fin deben tener el formato AAAA_MM_DD-HH_MM.")
            return

        for equipo in equipos:
            args = base[:2] + [equipo] + base[2:]
            if modo == "rango":
                args += [inicio, fin]
            self.abrir_terminal(f"{etiqueta} – {equipo}", args)

    def abrir_terminal(self, titulo, args):
        cmd_bash = " ".join(shlex.quote(a) for a in args)
        cmd_bash += "; echo; read -r -p 'Pulsa Enter para cerrar...' _"
        t = self.terminal
        if t == "gnome-terminal":
            cmd = [t, "--window", "--title", titulo, "--", "bash", "-c", cmd_bash]
        elif t == "konsole":
            cmd = [t, "--noclose", "-p", f"tabtitle={titulo}", "-e", "bash", "-c", cmd_bash]
        elif t == "xfce4-terminal":
            cmd = [t, "--title", titulo, "--hold", "--command", f"bash -c {shlex.quote(cmd_bash)}"]
        else:
            cmd = [t, "-T", titulo, "-e", "bash", "-c", cmd_bash]
        try:
            subprocess.Popen(cmd, cwd=self.raiz)
        except OSError as e:
            self.aviso(f"No se pudo abrir la terminal: {e}")

    def aviso(self, texto):
        d = Gtk.MessageDialog(transient_for=self, flags=0, message_type=Gtk.MessageType.INFO,
                              buttons=Gtk.ButtonsType.OK, text=texto)
        d.run()
        d.destroy()


def main():
    ventana = Lanzador()
    ventana.connect("destroy", Gtk.main_quit)
    ventana.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
