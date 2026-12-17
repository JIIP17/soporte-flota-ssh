// lanzador_flota.c
// Versión nativa (C + GTK3 + libxfce4ui) del lanzador, para escritorios XFCE
// ligeros. Ejecutar desde la raíz del repo (busca ./scripts).
//
// Compilar:
//   gcc lanzador_flota.c -o lanzador_flota `pkg-config --cflags --libs libxfce4ui-2 gtk+-3.0`

#include <gtk/gtk.h>
#include <libxfce4ui/libxfce4ui.h>
#include <glib.h>

typedef enum { SOLO_ID, CON_RANGO, SIN_EQUIPO } Modo;

typedef struct {
    const char *etiqueta;
    const char *script;
    const char *extra;   // argumento fijo tras el ID (o NULL)
    Modo modo;
} Accion;

static const Accion acciones[] = {
    {"Reiniciar",            "reiniciar.bash",            NULL,         SOLO_ID},
    {"Detener tarea",        "detener_tarea.bash",        NULL,         SOLO_ID},
    {"Descargar log CAN",    "descargar_can.bash",        NULL,         CON_RANGO},
    {"Snapshot diagnostico", "snapshot_diagnostico.bash", NULL,         CON_RANGO},
    {"Log principal",        "descargar_logs.bash",       "principal",  SOLO_ID},
    {"Log secundario",       "descargar_logs.bash",       "secundario", SOLO_ID},
    {"Consola del servidor", "consola_servidor.bash",     NULL,         SIN_EQUIPO},
};
#define N_ACCIONES (sizeof(acciones) / sizeof(acciones[0]))

static const char *terminales[] = {
    "xfce4-terminal", "gnome-terminal", "konsole", "xterm", NULL
};

typedef struct {
    GtkWidget *e_equipo;
    GtkWidget *e_inicio;
    GtkWidget *e_fin;
    gchar *dir_scripts;
    gchar *terminal;
    GtkWidget *ventana;
} App;

static App app;

static gchar *detectar_terminal(void) {
    for (int i = 0; terminales[i]; ++i) {
        gchar *ruta = g_find_program_in_path(terminales[i]);
        if (ruta) {
            g_free(ruta);
            return g_strdup(terminales[i]);
        }
    }
    return NULL;
}

static gchar *ahora(void) {
    GDateTime *t = g_date_time_new_now_local();
    gchar *s = g_date_time_format(t, "%Y_%m_%d-%H_%M");
    g_date_time_unref(t);
    return s;
}

static void aviso(GtkMessageType tipo, const gchar *texto) {
    GtkWidget *d = gtk_message_dialog_new(GTK_WINDOW(app.ventana),
        GTK_DIALOG_MODAL | GTK_DIALOG_DESTROY_WITH_PARENT, tipo, GTK_BUTTONS_OK, "%s", texto);
    gtk_dialog_run(GTK_DIALOG(d));
    gtk_widget_destroy(d);
}

static gboolean id_valido(const gchar *s) {
    if (!s || !*s) return FALSE;
    for (const gchar *p = s; *p; ++p)
        if (!g_ascii_isalnum(*p) && *p != '_' && *p != '-') return FALSE;
    return TRUE;
}

static void abrir_terminal(const gchar *titulo, GPtrArray *args) {
    // Construye «bash 'script' 'arg'...; read» con cada argumento entrecomillado.
    GString *bash_cmd = g_string_new("bash");
    for (guint i = 0; i < args->len; ++i) {
        gchar *q = g_shell_quote(g_ptr_array_index(args, i));
        g_string_append_printf(bash_cmd, " %s", q);
        g_free(q);
    }
    g_string_append(bash_cmd, "; echo; read -r -p 'Pulsa Enter para cerrar...' _");

    const gchar *argv[10];
    int n = 0;
    argv[n++] = app.terminal;
    if (g_strcmp0(app.terminal, "konsole") == 0) {
        argv[n++] = "-e";
    } else if (g_strcmp0(app.terminal, "xterm") == 0) {
        argv[n++] = "-T"; argv[n++] = titulo; argv[n++] = "-e";
    } else if (g_strcmp0(app.terminal, "xfce4-terminal") == 0) {
        argv[n++] = "--title"; argv[n++] = titulo; argv[n++] = "-x";
    } else {
        argv[n++] = "--title"; argv[n++] = titulo; argv[n++] = "--";
    }
    argv[n++] = "bash";
    argv[n++] = "-c";
    argv[n++] = bash_cmd->str;
    argv[n] = NULL;

    GError *err = NULL;
    if (!g_spawn_async(NULL, (gchar **)argv, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, &err)) {
        gchar *msg = g_strdup_printf("No se pudo abrir la terminal:\n%s", err->message);
        aviso(GTK_MESSAGE_ERROR, msg);
        g_free(msg);
        g_error_free(err);
    }
    g_string_free(bash_cmd, TRUE);
}

static void al_pulsar(GtkButton *boton, gpointer datos) {
    (void)boton;
    const Accion *a = (const Accion *)datos;

    if (!app.terminal) {
        aviso(GTK_MESSAGE_ERROR, "No hay terminal compatible instalada.");
        return;
    }

    gchar *ruta = g_build_filename(app.dir_scripts, a->script, NULL);
    if (!g_file_test(ruta, G_FILE_TEST_EXISTS)) {
        gchar *msg = g_strdup_printf("No se encontró el script:\n%s", ruta);
        aviso(GTK_MESSAGE_ERROR, msg);
        g_free(msg);
        g_free(ruta);
        return;
    }

    if (a->modo == SIN_EQUIPO) {
        GPtrArray *args = g_ptr_array_new();
        g_ptr_array_add(args, ruta);
        abrir_terminal(a->etiqueta, args);
        g_ptr_array_free(args, TRUE);
        g_free(ruta);
        return;
    }

    const gchar *texto = gtk_entry_get_text(GTK_ENTRY(app.e_equipo));
    gchar **equipos = g_strsplit_set(texto, " \t", -1);
    gboolean alguno = FALSE;

    for (int i = 0; equipos[i]; ++i) {
        if (!*equipos[i]) continue;
        if (!id_valido(equipos[i])) {
            aviso(GTK_MESSAGE_WARNING, "Identificador de equipo no válido.");
            break;
        }
        alguno = TRUE;
        GPtrArray *args = g_ptr_array_new();
        g_ptr_array_add(args, ruta);
        g_ptr_array_add(args, equipos[i]);
        if (a->extra) g_ptr_array_add(args, (gpointer)a->extra);
        if (a->modo == CON_RANGO) {
            g_ptr_array_add(args, (gpointer)gtk_entry_get_text(GTK_ENTRY(app.e_inicio)));
            g_ptr_array_add(args, (gpointer)gtk_entry_get_text(GTK_ENTRY(app.e_fin)));
        }
        gchar *titulo = g_strdup_printf("%s - %s", a->etiqueta, equipos[i]);
        abrir_terminal(titulo, args);
        g_free(titulo);
        g_ptr_array_free(args, TRUE);
    }
    if (!alguno)
        aviso(GTK_MESSAGE_WARNING, "Escribe al menos un número de equipo.");

    g_strfreev(equipos);
    g_free(ruta);
}

static GtkWidget *fila(GtkWidget *grilla, const gchar *texto, int n, gboolean con_hora) {
    gtk_grid_attach(GTK_GRID(grilla), gtk_label_new(texto), 0, n, 1, 1);
    GtkWidget *e = gtk_entry_new();
    if (con_hora) {
        gchar *t = ahora();
        gtk_entry_set_text(GTK_ENTRY(e), t);
        g_free(t);
    }
    gtk_grid_attach(GTK_GRID(grilla), e, 1, n, 2, 1);
    return e;
}

int main(int argc, char *argv[]) {
    gtk_init(&argc, &argv);

    gchar *cwd = g_get_current_dir();
    app.dir_scripts = g_build_filename(cwd, "scripts", NULL);
    g_free(cwd);
    app.terminal = detectar_terminal();

    GtkWidget *v = xfce_titled_dialog_new();
    gtk_window_set_title(GTK_WINDOW(v), "Soporte de flota");
    gtk_window_set_default_size(GTK_WINDOW(v), 480, 460);
    gtk_container_set_border_width(GTK_CONTAINER(v), 12);
    g_signal_connect(v, "destroy", G_CALLBACK(gtk_main_quit), NULL);
    app.ventana = v;

    GtkWidget *contenido = gtk_dialog_get_content_area(GTK_DIALOG(v));
    gtk_box_set_spacing(GTK_BOX(contenido), 10);

    GtkWidget *marco = gtk_frame_new("Configuración de la tarea");
    gtk_box_pack_start(GTK_BOX(contenido), marco, FALSE, FALSE, 0);
    GtkWidget *grilla = gtk_grid_new();
    gtk_grid_set_row_spacing(GTK_GRID(grilla), 8);
    gtk_grid_set_column_spacing(GTK_GRID(grilla), 10);
    gtk_container_set_border_width(GTK_CONTAINER(grilla), 8);
    gtk_container_add(GTK_CONTAINER(marco), grilla);

    app.e_equipo = fila(grilla, "Equipo(s):", 0, FALSE);
    app.e_inicio = fila(grilla, "Inicio:", 1, TRUE);
    app.e_fin    = fila(grilla, "Fin:", 2, TRUE);

    GtkWidget *bmarco = gtk_frame_new("Acciones");
    gtk_box_pack_start(GTK_BOX(contenido), bmarco, TRUE, TRUE, 0);
    GtkWidget *caja = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_container_set_border_width(GTK_CONTAINER(caja), 8);
    gtk_container_add(GTK_CONTAINER(bmarco), caja);

    for (guint i = 0; i < N_ACCIONES; ++i) {
        GtkWidget *b = gtk_button_new_with_label(acciones[i].etiqueta);
        g_signal_connect(b, "clicked", G_CALLBACK(al_pulsar), (gpointer)&acciones[i]);
        gtk_box_pack_start(GTK_BOX(caja), b, FALSE, FALSE, 0);
    }

    gtk_box_pack_start(GTK_BOX(contenido),
                       gtk_label_new("soporte-flota-ssh - MIT"), FALSE, FALSE, 0);

    gtk_widget_show_all(v);
    gtk_main();

    g_free(app.dir_scripts);
    g_free(app.terminal);
    return 0;
}
