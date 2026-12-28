import 'dart:io';

/// Fails when the app tests run too little of the code:
///   flutter test --coverage && dart run tool/check_coverage.dart
///
/// The three files that talk to Supabase or the photo picker are left out. A
/// fake would only repeat them, so the browser tests run them for real.
const _minimum = 88;
const _testedInTheBrowser = {'lib/data/market.dart', 'lib/data/session.dart', 'lib/widgets/photo_picker.dart'};

void main() {
  var (lines, run, file) = (0, 0, '');
  for (final line in File('coverage/lcov.info').readAsLinesSync()) {
    if (line.startsWith('SF:')) file = line.substring(3).replaceAll(r'\', '/');
    if (_testedInTheBrowser.contains(file)) continue;
    if (line.startsWith('LF:')) lines += int.parse(line.substring(3));
    if (line.startsWith('LH:')) run += int.parse(line.substring(3));
  }
  final percent = 100 * run / lines;
  stdout.writeln('The app tests run ${percent.toStringAsFixed(1)}% of the lines. The minimum is $_minimum%.');
  if (percent < _minimum) exitCode = 1;
}
