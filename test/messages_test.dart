import 'dart:async';
import 'dart:io';

import 'package:campuscart/core/messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('every refusal in docs/api.md has its own message', () {
    final actions = File('docs/api.md').readAsLinesSync().where((line) => line.startsWith('| `'));
    final codes = {
      for (final line in actions) ...RegExp('`([A-Z]+(?:_[A-Z]+)+)`').allMatches(line).map((match) => match[1]!),
    };
    expect(codes.length, greaterThan(20));
    expect(codes.difference(refusals.keys.toSet()), isEmpty);
  });

  test('explains the first of several failed requests', () async {
    try {
      await (Future.value(1), Future<int>.error(const PostgrestException(message: 'OWN_LISTING'))).wait;
      fail('must throw');
    } catch (error) {
      expect(messageFor(error), refusals['OWN_LISTING']);
    }
  });

  test('never shows technical text', () {
    expect(messageFor(StateError('null check in line 4')), 'Something went wrong. Try again.');
    expect(messageFor(TimeoutException('x')), contains('No connection'));
  });
}
