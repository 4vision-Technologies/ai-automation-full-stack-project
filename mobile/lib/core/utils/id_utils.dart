/// Small deterministic helpers shared by the mock engines and UI.
library;

import 'dart:math';

final Random _random = Random();

/// Short, collision-friendly identifier with an optional prefix (`prj_`, `sc_`…).
String uid([String prefix = '']) {
  final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final tail = stamp.substring(max(0, stamp.length - 4));
  final noise = _random.nextInt(1 << 30).toRadixString(36).padLeft(6, '0').substring(0, 6);
  return '$prefix$noise$tail';
}

num clamp(num value, num min, num max) => value < min ? min : (value > max ? max : value);

/// FNV-1a style 32-bit hash — stable across runs and platforms.
int hashString(String input) {
  var hash = 0x811C9DC5;
  for (var i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// Rounds to one decimal place (`3.8`, `9.5`…).
double round1(num value) => (value * 10).round() / 10;

String slugify(String value) {
  final slug = value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'character' : slug;
}
