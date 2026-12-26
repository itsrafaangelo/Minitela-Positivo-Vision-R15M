#!/usr/bin/env python3
"""Impede o plugin tray_manager de ligar na libayatana-appindicator3 no Linux.

O Windows continua usando o plugin. No Linux a bandeja fica no runner, com a
libayatana-appindicator-glib.
"""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / "linux/flutter/ephemeral/.plugin_symlinks/tray_manager/linux"
REGISTRANT = ROOT / "linux/flutter/generated_plugin_registrant.cc"

CMAKE = """cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "tray_manager")
project(${PROJECT_NAME} LANGUAGES CXX)
set(PLUGIN_NAME "tray_manager_plugin")
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK REQUIRED IMPORTED_TARGET gtk+-3.0)
add_library(${PLUGIN_NAME} SHARED "tray_manager_plugin.cc")
apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)
target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::GTK)
set(tray_manager_bundled_libraries "" PARENT_SCOPE)
"""

PLUGIN_CC = """#include "include/tray_manager/tray_manager_plugin.h"

void tray_manager_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  (void)registrar;
}
"""


def write_if_changed(path: Path, contents: str) -> None:
    if path.is_file() and path.read_text() == contents:
        return
    path.write_text(contents)


def stub_plugin() -> None:
    if not PLUGIN.is_dir():
        return
    write_if_changed(PLUGIN / "CMakeLists.txt", CMAKE)
    write_if_changed(PLUGIN / "tray_manager_plugin.cc", PLUGIN_CC)


def stub_registrant() -> None:
    if not REGISTRANT.is_file():
        return
    lines = REGISTRANT.read_text().splitlines(keepends=True)
    kept = [line for line in lines if "tray_manager" not in line]
    write_if_changed(REGISTRANT, "".join(kept))


def main() -> None:
    stub_plugin()
    stub_registrant()


if __name__ == "__main__":
    main()
