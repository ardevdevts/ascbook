#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static FlMethodChannel* import_channel = nullptr;
static GPtrArray* pending_imports = nullptr;

static gboolean is_text_import(const gchar* lower) {
  static const gchar* text_suffixes[] = {
      ".txt",  ".text", ".md",   ".markdown", ".mdown", ".mkd",  ".mdx",
      ".rst",  ".adoc", ".org",  ".log",      ".csv",   ".tsv",  ".json",
      ".xml",  ".yaml", ".yml",  ".toml",     ".ini",   ".cfg",  ".conf",
      ".properties", ".srt", ".vtt"};
  for (guint i = 0; i < G_N_ELEMENTS(text_suffixes); i++) {
    if (g_str_has_suffix(lower, text_suffixes[i])) return TRUE;
  }
  return FALSE;
}

static gboolean is_supported_import(const gchar* path) {
  if (path == nullptr) return FALSE;
  gchar* lower = g_ascii_strdown(path, -1);
  gboolean supported = g_str_has_suffix(lower, ".epub") ||
                       g_str_has_suffix(lower, ".pdf") ||
                       is_text_import(lower);
  g_free(lower);
  return supported;
}

static void import_response_cb(FlMethodChannel* channel,
                               FlMethodResponse* response,
                               gpointer user_data) {}

static void import_method_call_cb(FlMethodChannel* channel,
                                  FlMethodCall* method_call,
                                  gpointer user_data) {
  const gchar* name = fl_method_call_get_name(method_call);
  if (g_strcmp0(name, "takePendingFiles") != 0) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  FlValue* files = fl_value_new_list();
  if (pending_imports != nullptr) {
    for (guint i = 0; i < pending_imports->len; i++) {
      fl_value_append_take(files, fl_value_new_string(
                                      static_cast<const gchar*>(
                                          g_ptr_array_index(pending_imports, i))));
    }
    g_ptr_array_set_size(pending_imports, 0);
  }
  fl_method_call_respond_success(method_call, files, nullptr);
  fl_value_unref(files);
}

static void send_import_event(const gchar* method, FlValue* args) {
  if (import_channel == nullptr) return;
  fl_method_channel_invoke_method(import_channel, method, args,
                                  import_response_cb, nullptr);
}

static gboolean import_drag_motion_cb(GtkWidget* widget,
                                      GdkDragContext* context, gint x, gint y,
                                      guint time, gpointer user_data) {
  FlValue* args = fl_value_new_null();
  send_import_event("dragEnter", args);
  fl_value_unref(args);
  gdk_drag_status(context, GDK_ACTION_COPY, time);
  return TRUE;
}

static void import_drag_leave_cb(GtkWidget* widget, GdkDragContext* context,
                                 guint time, gpointer user_data) {
  FlValue* args = fl_value_new_null();
  send_import_event("dragLeave", args);
  fl_value_unref(args);
}

static void import_drag_data_cb(GtkWidget* widget, GdkDragContext* context,
                                gint x, gint y, GtkSelectionData* data,
                                guint info, guint time, gpointer user_data) {
  gchar** uris = gtk_selection_data_get_uris(data);
  FlValue* files = fl_value_new_list();
  gboolean has_files = FALSE;
  if (uris != nullptr) {
    for (gchar** uri = uris; *uri != nullptr; uri++) {
      gchar* path = g_filename_from_uri(*uri, nullptr, nullptr);
      if (is_supported_import(path)) {
        fl_value_append_take(files, fl_value_new_string(path));
        has_files = TRUE;
      }
      g_free(path);
    }
    g_strfreev(uris);
  }
  if (has_files) {
    send_import_event("filesDropped", files);
  } else {
    send_import_event("dragLeave", files);
  }
  fl_value_unref(files);
  gtk_drag_finish(context, TRUE, FALSE, time);
}

static GtkTargetEntry import_drop_targets[] = {
    {(gchar*)"text/uri-list", 0, 0},
};

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "Mestiora");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "Mestiora");
  }

  gtk_window_set_default_size(window, 1280, 720);

  pending_imports = g_ptr_array_new_with_free_func(g_free);
  if (self->dart_entrypoint_arguments != nullptr) {
    for (gchar** arg = self->dart_entrypoint_arguments; *arg != nullptr;
         arg++) {
      if ((*arg)[0] == '-') continue;
      if (is_supported_import(*arg)) {
        g_ptr_array_add(pending_imports, g_strdup(*arg));
      }
    }
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  import_channel =
      fl_method_channel_new(messenger, "ascbook/import", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      import_channel, import_method_call_cb, nullptr, nullptr);

  gtk_drag_dest_set(GTK_WIDGET(view), GTK_DEST_DEFAULT_ALL,
                    import_drop_targets, 1, GDK_ACTION_COPY);
  g_signal_connect(view, "drag-motion", G_CALLBACK(import_drag_motion_cb),
                   nullptr);
  g_signal_connect(view, "drag-leave", G_CALLBACK(import_drag_leave_cb),
                   nullptr);
  g_signal_connect(view, "drag-data-received",
                   G_CALLBACK(import_drag_data_cb), nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
