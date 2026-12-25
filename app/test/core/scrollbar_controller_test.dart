import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A12.4d: a [Scrollbar] without its own controller falls back to the route's
/// primary controller, which scroll views do not attach to on desktop
/// browsers; it then throws from its fade timer. Every one names its own.
void main() {
  test('every Scrollbar in lib/ has a controller', () {
    final found = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final text = f.readAsStringSync();
      for (final m in RegExp(r'\b(Raw)?Scrollbar\(').allMatches(text)) {
        final end = (m.end + 60).clamp(0, text.length);
        found.add(f.path);
        expect(
          text.substring(m.end, end).trimLeft(),
          startsWith('controller:'),
          reason: f.path,
        );
      }
    }
    expect(found, isNotEmpty);
  });
}
