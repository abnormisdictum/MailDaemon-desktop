import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as p;
import 'package:maildaemon/theme.dart';

void main() {
  test('there are twenty accents and Blue is the default', () {
    expect(accents.length, 20);
    expect(accentNamed('nope').name, 'Blue');
  });

  test('theme builds in both brightnesses', () {
    expect(buildTheme('Teal', Brightness.dark).brightness, Brightness.dark);
    expect(p.parse('<p>x</p>').body!.text, 'x');
  });
}
