#include "minitela_tray.h"

#include <ayatana-appindicator.h>

#include <cstring>
#include <string>
#include <vector>

namespace {

constexpr char kChannelName[] = "minitela/tray";
constexpr char kIndicatorId[] = "minitela";
constexpr char kMenuPath[] = "/org/ayatana/appindicator/minitela/dbusmenu";

struct TrayItem {
  std::string key;
  std::string label;
  bool separator = false;
};

struct TrayState {
  FlMethodChannel* channel = nullptr;
  AppIndicator* indicator = nullptr;
  GDBusConnection* connection = nullptr;
  guint menu_registration = 0;
  guint revision = 1;
  std::vector<TrayItem> items;
  std::string icon_dir;
};

TrayState* g_tray = nullptr;

const gchar kDbusMenuXml[] =
    "<node>"
    "  <interface name='com.canonical.dbusmenu'>"
    "    <property name='Version' type='u' access='read'/>"
    "    <property name='Status' type='s' access='read'/>"
    "    <property name='TextDirection' type='s' access='read'/>"
    "    <property name='IconThemePath' type='as' access='read'/>"
    "    <method name='GetLayout'>"
    "      <arg type='i' name='parentId' direction='in'/>"
    "      <arg type='i' name='recursionDepth' direction='in'/>"
    "      <arg type='as' name='propertyNames' direction='in'/>"
    "      <arg type='u' name='revision' direction='out'/>"
    "      <arg type='(ia{sv}av)' name='layout' direction='out'/>"
    "    </method>"
    "    <method name='GetGroupProperties'>"
    "      <arg type='ai' name='ids' direction='in'/>"
    "      <arg type='as' name='propertyNames' direction='in'/>"
    "      <arg type='a(ia{sv})' name='properties' direction='out'/>"
    "    </method>"
    "    <method name='GetProperty'>"
    "      <arg type='i' name='id' direction='in'/>"
    "      <arg type='s' name='name' direction='in'/>"
    "      <arg type='v' name='value' direction='out'/>"
    "    </method>"
    "    <method name='Event'>"
    "      <arg type='i' name='id' direction='in'/>"
    "      <arg type='s' name='eventId' direction='in'/>"
    "      <arg type='v' name='data' direction='in'/>"
    "      <arg type='u' name='timestamp' direction='in'/>"
    "    </method>"
    "    <method name='AboutToShow'>"
    "      <arg type='i' name='id' direction='in'/>"
    "      <arg type='b' name='needUpdate' direction='out'/>"
    "    </method>"
    "    <signal name='LayoutUpdated'>"
    "      <arg type='u' name='revision'/>"
    "      <arg type='i' name='parent'/>"
    "    </signal>"
    "  </interface>"
    "</node>";

void invoke_dart(const gchar* method, const gchar* key) {
  if (g_tray == nullptr || g_tray->channel == nullptr) {
    return;
  }
  g_autoptr(FlValue) args = fl_value_new_map();
  if (key != nullptr) {
    fl_value_set_string_take(args, "key", fl_value_new_string(key));
  }
  fl_method_channel_invoke_method(g_tray->channel, method, args, nullptr,
                                  nullptr, nullptr);
}

void on_activate(AppIndicator* indicator, gint x, gint y, gpointer user_data) {
  (void)indicator;
  (void)x;
  (void)y;
  (void)user_data;
  invoke_dart("onActivate", nullptr);
}

void on_action(GSimpleAction* action, GVariant* parameter, gpointer user_data) {
  (void)action;
  (void)parameter;
  const gchar* key = static_cast<const gchar*>(user_data);
  invoke_dart("onMenuItem", key);
}

void append_item_properties(GVariantBuilder* props, const TrayItem& item) {
  g_variant_builder_init(props, G_VARIANT_TYPE("a{sv}"));
  if (item.separator) {
    g_variant_builder_add(props, "{sv}", "type",
                          g_variant_new_string("separator"));
    return;
  }
  g_variant_builder_add(props, "{sv}", "label",
                        g_variant_new_string(item.label.c_str()));
  g_variant_builder_add(props, "{sv}", "enabled", g_variant_new_boolean(TRUE));
  g_variant_builder_add(props, "{sv}", "visible", g_variant_new_boolean(TRUE));
}

GVariant* layout_for(gint parent_id) {
  GVariantBuilder children;
  g_variant_builder_init(&children, G_VARIANT_TYPE("av"));
  if (parent_id == 0) {
    for (size_t i = 0; i < g_tray->items.size(); i++) {
      GVariantBuilder props;
      append_item_properties(&props, g_tray->items[i]);
      GVariantBuilder nested;
      g_variant_builder_init(&nested, G_VARIANT_TYPE("av"));
      GVariant* child = g_variant_new("(ia{sv}av)", static_cast<gint>(i + 1),
                                      &props, &nested);
      g_variant_builder_add(&children, "v", child);
    }
  }

  GVariantBuilder root_props;
  g_variant_builder_init(&root_props, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&root_props, "{sv}", "children-display",
                        g_variant_new_string("submenu"));
  return g_variant_new("(ia{sv}av)", 0, &root_props, &children);
}

void on_menu_method(GDBusConnection* connection,
                    const gchar* sender,
                    const gchar* object_path,
                    const gchar* interface_name,
                    const gchar* method_name,
                    GVariant* parameters,
                    GDBusMethodInvocation* invocation,
                    gpointer user_data) {
  (void)connection;
  (void)sender;
  (void)object_path;
  (void)interface_name;
  (void)user_data;

  if (g_strcmp0(method_name, "GetLayout") == 0) {
    gint parent_id = 0;
    gint depth = 0;
    g_autoptr(GVariant) names = nullptr;
    g_variant_get(parameters, "(ii@as)", &parent_id, &depth, &names);
    (void)depth;
    (void)names;
    g_dbus_method_invocation_return_value(
        invocation, g_variant_new("(u@(ia{sv}av))", g_tray->revision,
                                  layout_for(parent_id)));
    return;
  }

  if (g_strcmp0(method_name, "GetGroupProperties") == 0) {
    GVariantBuilder builder;
    g_variant_builder_init(&builder, G_VARIANT_TYPE("a(ia{sv})"));
    g_dbus_method_invocation_return_value(invocation,
                                          g_variant_new("(a(ia{sv}))", &builder));
    return;
  }

  if (g_strcmp0(method_name, "GetProperty") == 0) {
    g_dbus_method_invocation_return_value(
        invocation, g_variant_new("(v)", g_variant_new_string("")));
    return;
  }

  if (g_strcmp0(method_name, "Event") == 0) {
    gint id = 0;
    const gchar* event_id = nullptr;
    g_autoptr(GVariant) data = nullptr;
    guint timestamp = 0;
    g_variant_get(parameters, "(i&s@vu)", &id, &event_id, &data, &timestamp);
    (void)data;
    (void)timestamp;
    if (g_strcmp0(event_id, "clicked") == 0 && id > 0 &&
        static_cast<size_t>(id) <= g_tray->items.size()) {
      const TrayItem& item = g_tray->items[static_cast<size_t>(id - 1)];
      if (!item.separator) {
        invoke_dart("onMenuItem", item.key.c_str());
      }
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }

  if (g_strcmp0(method_name, "AboutToShow") == 0) {
    g_dbus_method_invocation_return_value(invocation,
                                          g_variant_new("(b)", FALSE));
    return;
  }

  g_dbus_method_invocation_return_error(invocation, G_DBUS_ERROR,
                                        G_DBUS_ERROR_UNKNOWN_METHOD,
                                        "Método de menu desconhecido");
}

GVariant* on_menu_property(GDBusConnection* connection,
                           const gchar* sender,
                           const gchar* object_path,
                           const gchar* interface_name,
                           const gchar* property_name,
                           GError** error,
                           gpointer user_data) {
  (void)connection;
  (void)sender;
  (void)object_path;
  (void)interface_name;
  (void)error;
  (void)user_data;
  if (g_strcmp0(property_name, "Version") == 0) {
    return g_variant_new_uint32(3);
  }
  if (g_strcmp0(property_name, "Status") == 0) {
    return g_variant_new_string("normal");
  }
  if (g_strcmp0(property_name, "TextDirection") == 0) {
    return g_variant_new_string("ltr");
  }
  if (g_strcmp0(property_name, "IconThemePath") == 0) {
    GVariantBuilder builder;
    g_variant_builder_init(&builder, G_VARIANT_TYPE("as"));
    return g_variant_builder_end(&builder);
  }
  return nullptr;
}

bool ensure_icon_theme(const gchar* icon_path) {
  if (icon_path == nullptr || !g_file_test(icon_path, G_FILE_TEST_IS_REGULAR)) {
    return false;
  }
  g_autofree gchar* runtime = g_strdup(g_get_user_runtime_dir());
  g_tray->icon_dir = std::string(runtime) + "/minitela-tray";
  g_mkdir_with_parents(g_tray->icon_dir.c_str(), 0700);
  const std::string dest = g_tray->icon_dir + "/minitela.png";
  g_autoptr(GFile) source = g_file_new_for_path(icon_path);
  g_autoptr(GFile) target = g_file_new_for_path(dest.c_str());
  g_autoptr(GError) error = nullptr;
  if (!g_file_copy(source, target, G_FILE_COPY_OVERWRITE, nullptr, nullptr,
                   nullptr, &error)) {
    g_warning("Não foi possível preparar o ícone da bandeja: %s",
              error->message);
    return false;
  }
  return true;
}

void destroy_indicator() {
  if (g_tray == nullptr) {
    return;
  }
  if (g_tray->menu_registration != 0 && g_tray->connection != nullptr) {
    g_dbus_connection_unregister_object(g_tray->connection,
                                        g_tray->menu_registration);
    g_tray->menu_registration = 0;
  }
  if (g_tray->indicator != nullptr) {
    app_indicator_set_status(g_tray->indicator, APP_INDICATOR_STATUS_PASSIVE);
    g_clear_object(&g_tray->indicator);
  }
  g_tray->items.clear();
}

bool export_menu() {
  g_autoptr(GError) error = nullptr;
  if (g_tray->connection == nullptr) {
    g_tray->connection = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
    if (g_tray->connection == nullptr) {
      g_warning("Sem barramento de sessão para o menu da bandeja: %s",
                error->message);
      return false;
    }
  }
  if (g_tray->menu_registration != 0) {
    return true;
  }

  GDBusNodeInfo* node = g_dbus_node_info_new_for_xml(kDbusMenuXml, &error);
  if (node == nullptr) {
    g_warning("Menu da bandeja inválido: %s", error->message);
    return false;
  }
  static const GDBusInterfaceVTable vtable = {
      on_menu_method, on_menu_property, nullptr, {0}};
  g_tray->menu_registration = g_dbus_connection_register_object(
      g_tray->connection, kMenuPath, node->interfaces[0], &vtable, nullptr,
      nullptr, &error);
  g_dbus_node_info_unref(node);
  if (g_tray->menu_registration == 0) {
    g_warning("Não foi possível exportar o menu da bandeja: %s", error->message);
    return false;
  }
  return true;
}

bool start_tray(const gchar* icon_path, FlValue* items) {
  destroy_indicator();
  if (!ensure_icon_theme(icon_path) || !export_menu()) {
    return false;
  }

  if (items != nullptr && fl_value_get_type(items) == FL_VALUE_TYPE_LIST) {
    for (size_t i = 0; i < fl_value_get_length(items); i++) {
      FlValue* entry = fl_value_get_list_value(items, i);
      TrayItem item;
      FlValue* type = fl_value_lookup_string(entry, "type");
      FlValue* key = fl_value_lookup_string(entry, "key");
      FlValue* label = fl_value_lookup_string(entry, "label");
      item.separator = type != nullptr &&
                       g_strcmp0(fl_value_get_string(type), "separator") == 0;
      if (key != nullptr && fl_value_get_type(key) == FL_VALUE_TYPE_STRING) {
        item.key = fl_value_get_string(key);
      }
      if (label != nullptr && fl_value_get_type(label) == FL_VALUE_TYPE_STRING) {
        item.label = fl_value_get_string(label);
      }
      g_tray->items.push_back(item);
    }
  }

  g_tray->indicator = app_indicator_new_with_path(
      kIndicatorId, "minitela", APP_INDICATOR_CATEGORY_APPLICATION_STATUS,
      g_tray->icon_dir.c_str());
  app_indicator_set_icon_theme_path(g_tray->indicator, g_tray->icon_dir.c_str());
  app_indicator_set_icon(g_tray->indicator, "minitela", "Minitela");
  app_indicator_set_label(g_tray->indicator, "", "");
  app_indicator_set_title(g_tray->indicator, "Minitela");

  GMenu* menu = g_menu_new();
  GSimpleActionGroup* actions = g_simple_action_group_new();
  for (size_t i = 0; i < g_tray->items.size(); i++) {
    const TrayItem& item = g_tray->items[i];
    if (item.separator) {
      continue;
    }
    const std::string action = "item" + std::to_string(i);
    GSimpleAction* simple = g_simple_action_new(action.c_str(), nullptr);
    g_signal_connect(simple, "activate", G_CALLBACK(on_action),
                     const_cast<gchar*>(item.key.c_str()));
    g_action_map_add_action(G_ACTION_MAP(actions), G_ACTION(simple));
    g_object_unref(simple);
    const std::string detailed = std::string("indicator.") + action;
    GMenuItem* menu_item =
        g_menu_item_new(item.label.c_str(), detailed.c_str());
    g_menu_append_item(menu, menu_item);
    g_object_unref(menu_item);
  }
  app_indicator_set_menu(g_tray->indicator, menu);
  app_indicator_set_actions(g_tray->indicator, actions);
  g_object_unref(menu);
  g_object_unref(actions);

  g_signal_connect(g_tray->indicator, "activate", G_CALLBACK(on_activate),
                   nullptr);
  app_indicator_set_status(g_tray->indicator, APP_INDICATOR_STATUS_ACTIVE);
  g_tray->revision++;
  return true;
}

FlMethodResponse* handle_start(FlValue* args) {
  FlValue* icon = fl_value_lookup_string(args, "icon");
  FlValue* items = fl_value_lookup_string(args, "items");
  if (icon == nullptr || fl_value_get_type(icon) != FL_VALUE_TYPE_STRING) {
    return FL_METHOD_RESPONSE(fl_method_error_response_new(
        "bad-args", "Ícone da bandeja ausente", nullptr));
  }
  if (!start_tray(fl_value_get_string(icon), items)) {
    return FL_METHOD_RESPONSE(fl_method_error_response_new(
        "tray", "Não foi possível criar a bandeja", nullptr));
  }
  return FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
}

void method_call_cb(FlMethodChannel* channel,
                    FlMethodCall* method_call,
                    gpointer user_data) {
  (void)channel;
  (void)user_data;
  const gchar* method = fl_method_call_get_name(method_call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(method, "start") == 0) {
    response = handle_start(fl_method_call_get_args(method_call));
  } else if (strcmp(method, "destroy") == 0) {
    destroy_indicator();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(method_call, response, nullptr);
}

}  // namespace

void minitela_tray_register(FlView* view) {
  if (g_tray != nullptr) {
    return;
  }
  g_tray = new TrayState();
  FlEngine* engine = fl_view_get_engine(view);
  FlBinaryMessenger* messenger = fl_engine_get_binary_messenger(engine);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_tray->channel =
      fl_method_channel_new(messenger, kChannelName, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(g_tray->channel, method_call_cb,
                                            nullptr, nullptr);
}
