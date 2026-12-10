# Third-party notices

MailDaemon desktop is licensed under the GNU General Public License, version 3 (see [LICENSE](LICENSE)).
It uses the open-source software listed below. Each component keeps its own license and
copyright; the license links lead to the full terms. Thank you to all of these projects
and their authors.

Covered: what is bundled into the Linux, macOS and Windows builds of this app, and the system libraries the Linux build loads.

This list was compiled on 2026-12-10 from the dependency information of this repository and
the registries named below. It is a best-effort credit list, not legal advice. If you notice
a mistake or a missing project, please open an issue.

## Framework and runtime

| Component | Credit | License |
| --- | --- | --- |
| [Flutter](https://flutter.dev) framework and engine | The Flutter Authors | [BSD-3-Clause](https://github.com/flutter/flutter/blob/main/LICENSE) |
| [Dart](https://dart.dev) SDK and runtime | The Dart project authors | [BSD-3-Clause](https://github.com/dart-lang/sdk/blob/main/LICENSE) |
| [Material Icons](https://github.com/google/material-design-icons) font (shipped with Flutter's Material library) | Google | [Apache-2.0](https://github.com/google/material-design-icons/blob/master/LICENSE) |

The Flutter engine also contains further third-party components (for example Skia, HarfBuzz,
ICU and FreeType). Flutter collects their notices in its
[license registry](https://api.flutter.dev/flutter/foundation/LicenseRegistry-class.html).

## Windows build: Microsoft Visual C++ runtime

The Windows zip includes `msvcp140.dll`, `vcruntime140.dll` and `vcruntime140_1.dll` from the
Microsoft Visual C++ Redistributable, so that the app starts on a PC without it. They are
Microsoft software, redistributed under Microsoft's redistribution terms; see
[Redistribute Visual C++ files](https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files).

## Linux build: system libraries

These are loaded from the user's system when the app runs. They are not part of the download.

| Library | License |
| --- | --- |
| [GTK 3](https://www.gtk.org) | [LGPL-2.0-or-later](https://www.gnu.org/licenses/old-licenses/lgpl-2.0.html) |
| [libsecret](https://gitlab.gnome.org/GNOME/libsecret) | [LGPL-2.1](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html) |
| [libnotify](https://gitlab.gnome.org/GNOME/libnotify) | [LGPL-2.1](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html) |
| [libayatana-appindicator](https://github.com/AyatanaIndicators/libayatana-appindicator) | LGPL-3.0 or LGPL-2.1, see the [project](https://github.com/AyatanaIndicators/libayatana-appindicator) |

## Dart packages

Versions are those in `pubspec.lock`. The license link opens the package's own license file, which
carries its copyright notice. "Credit" names the copyright holder or maintainers.
The table lists the packages that can end up in the desktop builds, including the platform
packages for Linux, macOS and Windows. Packages used only for development or testing, and the
Android, iOS and web variants, are not listed.

| Package | Version | Credit | License |
| --- | --- | --- | --- |
| [async](https://pub.dev/packages/async) | 2.13.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/async/license) |
| [characters](https://pub.dev/packages/characters) | 1.4.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/characters/license) |
| [cnativeapi](https://pub.dev/packages/cnativeapi) | 0.6.3 | LiJianying | [MIT](https://pub.dev/packages/cnativeapi/license) |
| [code_assets](https://pub.dev/packages/code_assets) | 2.2.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/code_assets/license) |
| [collection](https://pub.dev/packages/collection) | 1.19.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/collection/license) |
| [cross_file](https://pub.dev/packages/cross_file) | 0.3.5+2 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/cross_file/license) |
| [crypto](https://pub.dev/packages/crypto) | 3.0.8 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/crypto/license) |
| [csslib](https://pub.dev/packages/csslib) | 1.0.2 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/csslib/license) |
| [ffi](https://pub.dev/packages/ffi) | 2.2.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/ffi/license) |
| [ffi_leak_tracker](https://pub.dev/packages/ffi_leak_tracker) | 0.1.2 | Halil Durmus | [BSD-3-Clause](https://pub.dev/packages/ffi_leak_tracker/license) |
| [file](https://pub.dev/packages/file) | 7.0.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/file/license) |
| [file_selector](https://pub.dev/packages/file_selector) | 1.0.4 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/file_selector/license) |
| [file_selector_linux](https://pub.dev/packages/file_selector_linux) | 0.9.4 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/file_selector_linux/license) |
| [file_selector_macos](https://pub.dev/packages/file_selector_macos) | 0.9.4+4 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/file_selector_macos/license) |
| [file_selector_platform_interface](https://pub.dev/packages/file_selector_platform_interface) | 2.7.0 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/file_selector_platform_interface/license) |
| [file_selector_windows](https://pub.dev/packages/file_selector_windows) | 0.9.3+5 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/file_selector_windows/license) |
| [fixnum](https://pub.dev/packages/fixnum) | 1.1.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/fixnum/license) |
| [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage) | 11.2.0 | German Saprykin and contributors | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage/license) |
| [flutter_secure_storage_darwin](https://pub.dev/packages/flutter_secure_storage_darwin) | 0.4.3 | Julian Steenbakker and contributors | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_darwin/license) |
| [flutter_secure_storage_linux](https://pub.dev/packages/flutter_secure_storage_linux) | 3.0.3 | German Saprykin and contributors | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_linux/license) |
| [flutter_secure_storage_platform_interface](https://pub.dev/packages/flutter_secure_storage_platform_interface) | 2.1.1 | German Saprykin and contributors | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_platform_interface/license) |
| [flutter_secure_storage_windows](https://pub.dev/packages/flutter_secure_storage_windows) | 4.2.2 | German Saprykin and contributors | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_windows/license) |
| [glob](https://pub.dev/packages/glob) | 2.2.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/glob/license) |
| [hooks](https://pub.dev/packages/hooks) | 2.2.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/hooks/license) |
| [html](https://pub.dev/packages/html) | 0.15.7 | The html5lib authors and contributors; Google LLC (Dart port) | [MIT](https://pub.dev/packages/html/license) |
| [http](https://pub.dev/packages/http) | 1.6.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/http/license) |
| [http_parser](https://pub.dev/packages/http_parser) | 4.1.2 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/http_parser/license) |
| [local_notifier](https://pub.dev/packages/local_notifier) | 0.1.6 | LiJianying | [MIT](https://pub.dev/packages/local_notifier/license) |
| [logging](https://pub.dev/packages/logging) | 1.3.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/logging/license) |
| [material_color_utilities](https://pub.dev/packages/material_color_utilities) | 0.13.0 | Google LLC / Material Foundation | [Apache-2.0](https://pub.dev/packages/material_color_utilities/license) |
| [meta](https://pub.dev/packages/meta) | 1.19.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/meta/license) |
| [native_toolchain_c](https://pub.dev/packages/native_toolchain_c) | 0.19.6 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/native_toolchain_c/license) |
| [nativeapi](https://pub.dev/packages/nativeapi) | 0.6.3 | LiJianying | [MIT](https://pub.dev/packages/nativeapi/license) |
| [nativeapi_flutter](https://pub.dev/packages/nativeapi_flutter) | 0.6.3 | LiJianying | [MIT](https://pub.dev/packages/nativeapi_flutter/license) |
| [path](https://pub.dev/packages/path) | 1.9.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/path/license) |
| [path_provider](https://pub.dev/packages/path_provider) | 2.1.5 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/path_provider/license) |
| [path_provider_foundation](https://pub.dev/packages/path_provider_foundation) | 2.4.2 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/path_provider_foundation/license) |
| [path_provider_linux](https://pub.dev/packages/path_provider_linux) | 2.2.1 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/path_provider_linux/license) |
| [path_provider_platform_interface](https://pub.dev/packages/path_provider_platform_interface) | 2.1.2 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/path_provider_platform_interface/license) |
| [path_provider_windows](https://pub.dev/packages/path_provider_windows) | 2.3.0 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/path_provider_windows/license) |
| [platform](https://pub.dev/packages/platform) | 3.1.6 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/platform/license) |
| [plugin_platform_interface](https://pub.dev/packages/plugin_platform_interface) | 2.1.8 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/plugin_platform_interface/license) |
| [process](https://pub.dev/packages/process) | 5.0.6 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/process/license) |
| [pub_semver](https://pub.dev/packages/pub_semver) | 2.2.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/pub_semver/license) |
| [record_use](https://pub.dev/packages/record_use) | 1.1.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/record_use/license) |
| [shared_preferences](https://pub.dev/packages/shared_preferences) | 2.5.3 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/shared_preferences/license) |
| [shared_preferences_foundation](https://pub.dev/packages/shared_preferences_foundation) | 2.5.4 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/shared_preferences_foundation/license) |
| [shared_preferences_linux](https://pub.dev/packages/shared_preferences_linux) | 2.4.1 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/shared_preferences_linux/license) |
| [shared_preferences_platform_interface](https://pub.dev/packages/shared_preferences_platform_interface) | 2.4.1 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/shared_preferences_platform_interface/license) |
| [shared_preferences_windows](https://pub.dev/packages/shared_preferences_windows) | 2.4.1 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/shared_preferences_windows/license) |
| [source_span](https://pub.dev/packages/source_span) | 1.10.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/source_span/license) |
| [string_scanner](https://pub.dev/packages/string_scanner) | 1.4.1 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/string_scanner/license) |
| [term_glyph](https://pub.dev/packages/term_glyph) | 1.2.2 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/term_glyph/license) |
| [tray_manager](https://pub.dev/packages/tray_manager) | 0.9.2 | LiJianying | [MIT](https://pub.dev/packages/tray_manager/license) |
| [typed_data](https://pub.dev/packages/typed_data) | 1.4.0 | The Dart project authors | [BSD-3-Clause](https://pub.dev/packages/typed_data/license) |
| [url_launcher](https://pub.dev/packages/url_launcher) | 6.3.2 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/url_launcher/license) |
| [url_launcher_linux](https://pub.dev/packages/url_launcher_linux) | 3.2.2 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/url_launcher_linux/license) |
| [url_launcher_macos](https://pub.dev/packages/url_launcher_macos) | 3.2.3 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/url_launcher_macos/license) |
| [url_launcher_platform_interface](https://pub.dev/packages/url_launcher_platform_interface) | 2.3.2 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/url_launcher_platform_interface/license) |
| [url_launcher_windows](https://pub.dev/packages/url_launcher_windows) | 3.1.5 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/url_launcher_windows/license) |
| [uuid](https://pub.dev/packages/uuid) | 4.7.0 | Yulian Kuncheff | [MIT](https://pub.dev/packages/uuid/license) |
| [vector_math](https://pub.dev/packages/vector_math) | 2.4.4 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/vector_math/license) |
| [win32](https://pub.dev/packages/win32) | 6.4.0 | Halil Durmus | [BSD-3-Clause](https://pub.dev/packages/win32/license) |
| [window_manager](https://pub.dev/packages/window_manager) | 0.7.2 | LiJianying | [MIT](https://pub.dev/packages/window_manager/license) |
| [xdg_directories](https://pub.dev/packages/xdg_directories) | 1.1.0 | The Flutter Authors | [BSD-3-Clause](https://pub.dev/packages/xdg_directories/license) |
| [yaml](https://pub.dev/packages/yaml) | 3.1.4 | Kirill Simonov; The Dart project authors | [MIT](https://pub.dev/packages/yaml/license) |

License texts: [BSD-3-Clause](https://opensource.org/license/bsd-3-clause),
[MIT](https://opensource.org/license/mit),
[Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0).
