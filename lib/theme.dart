import 'package:flutter/material.dart';

class Accent {
  const Accent(this.name, this.color);
  final String name;
  final Color color;
}

/// The same twenty accent colours the web interface and the Android app offer.
const accents = <Accent>[
  Accent('Blue', Color(0xFF2B5BB5)),
  Accent('Sky', Color(0xFF0288D1)),
  Accent('Cyan', Color(0xFF0097A7)),
  Accent('Teal', Color(0xFF00897B)),
  Accent('Green', Color(0xFF2E7D32)),
  Accent('Lime', Color(0xFF689F38)),
  Accent('Olive', Color(0xFF827717)),
  Accent('Gold', Color(0xFFC79100)),
  Accent('Amber', Color(0xFFFFA000)),
  Accent('Orange', Color(0xFFEF6C00)),
  Accent('Coral', Color(0xFFF4511E)),
  Accent('Red', Color(0xFFD32F2F)),
  Accent('Rose', Color(0xFFE91E63)),
  Accent('Pink', Color(0xFFEC407A)),
  Accent('Raspberry', Color(0xFFAD1457)),
  Accent('Purple', Color(0xFF8E24AA)),
  Accent('Violet', Color(0xFF5E35B1)),
  Accent('Indigo', Color(0xFF3949AB)),
  Accent('Brown', Color(0xFF6D4C41)),
  Accent('Slate', Color(0xFF546E7A)),
];

Accent accentNamed(String name) => accents.firstWhere((a) => a.name == name, orElse: () => accents.first);

ThemeData buildTheme(String accent, Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: accentNamed(accent).color, brightness: b);
  // The platform's own UI font (Segoe UI, San Francisco, Cantarell) comes from
  // the default theme; sizes are a little smaller than Material's phone sizes.
  const text = TextTheme(
    headlineMedium: TextStyle(fontSize: 26),
    titleLarge: TextStyle(fontSize: 19),
    titleMedium: TextStyle(fontSize: 15),
    titleSmall: TextStyle(fontSize: 13.5),
    bodyLarge: TextStyle(fontSize: 14),
    bodyMedium: TextStyle(fontSize: 13),
    bodySmall: TextStyle(fontSize: 11.5),
    labelLarge: TextStyle(fontSize: 13),
    labelMedium: TextStyle(fontSize: 12),
    labelSmall: TextStyle(fontSize: 11),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    visualDensity: VisualDensity.compact,
    dividerTheme: const DividerThemeData(space: 1, thickness: 1),
    listTileTheme: const ListTileThemeData(dense: true, minLeadingWidth: 24, horizontalTitleGap: 10),
    iconTheme: IconThemeData(size: 20, color: scheme.onSurfaceVariant),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled)
            ? scheme.onSurface.withValues(alpha: .38)
            : s.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant),
      ),
    ),
    scaffoldBackgroundColor: scheme.surface,
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
    scrollbarTheme: ScrollbarThemeData(thickness: WidgetStateProperty.all(8), radius: const Radius.circular(4)),
  );
}

ThemeMode themeModeOf(String s) => switch (s) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
