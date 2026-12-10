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

ThemeData buildTheme(String accent, Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: accentNamed(accent).color, brightness: b),
      visualDensity: VisualDensity.compact,
    );

ThemeMode themeModeOf(String s) => switch (s) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
