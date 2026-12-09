import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// GA4 names a screen after its route. A route pushed without a name
/// either isn't reported or, through GetX, is named after the widget's
/// runtimeType, which an obfuscated release turns into "/Yx". Every push
/// carries a fixed name from AppRoutes.
void main() {
  final calls = RegExp(
      r'Get\.(to|off)(<[^>]*>)?\(|MaterialPageRoute(<[^>]*>)?\(|PageRouteBuilder(<[^>]*>)?\(');

  /// The text of the call opening at [open] (the index of its "(").
  String callAt(String s, int open) {
    var depth = 0;
    for (var i = open; i < s.length; i++) {
      if (s[i] == '(') depth++;
      if (s[i] == ')' && --depth == 0) return s.substring(open, i + 1);
    }
    return s.substring(open);
  }

  test('every pushed route has a fixed name', () {
    final unnamed = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final file in files) {
      final src = file.readAsStringSync();
      // Comments may show a call; only code counts.
      final code = src
          .split('\n')
          .map((l) => l.trimLeft().startsWith('//') ? '' : l)
          .join('\n');
      for (final m in calls.allMatches(code)) {
        final call = callAt(code, m.end - 1);
        final named = m.group(0)!.startsWith('Get.')
            ? call.contains('routeName:')
            : call.contains('settings:');
        if (!named) {
          final line = '\n'.allMatches(code.substring(0, m.start)).length + 1;
          unnamed.add('${file.path}:$line');
        }
      }
    }
    expect(unnamed, isEmpty);
  });
}
