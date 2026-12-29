import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every story and rule in the requirements needs a test. Tests say what they
/// cover at the start of their name, for example "P4, B8: ...". This test
/// collects those names and compares them with docs/test-map.md.
///
/// After adding a test, write the map again:
///   WRITE_MAP=1 flutter test test/test_map_test.dart
void main() {
  final covers = RegExp(r"""['"]((?:[VUPSMAB]\d+)(?:, [VUPSMAB]\d+)*): """);

  Map<String, Set<String>> testsIn(Iterable<File> files) {
    final found = <String, Set<String>>{};
    for (final file in files) {
      for (final match in covers.allMatches(file.readAsStringSync())) {
        for (final id in match[1]!.split(', ')) {
          (found[id] ??= {}).add(file.uri.pathSegments.last);
        }
      }
    }
    return found;
  }

  Iterable<File> files(String folder, String ending) =>
      Directory(folder).listSync().whereType<File>().where((file) => file.path.endsWith(ending));

  test('every story and rule has a test, and the map is up to date', () {
    final rows = RegExp(r'^\| ([VUPSMAB]\d+) \| (.+) \|$', multiLine: true);
    final requirements = {
      for (final row in rows.allMatches(File('docs/requirements.md').readAsStringSync())) row[1]!: row[2]!,
    };
    expect(requirements.length, 39, reason: '21 stories and 18 rules');

    final app = testsIn(files('test', '_test.dart').where((file) => !file.path.endsWith('test_map_test.dart')));
    final browser = testsIn(files('e2e', '.spec.js'));
    final backend = testsIn([...files('supabase/tests/database', '.sql'), ...files('supabase/tests', '.mjs')]);

    final missing = [
      for (final id in requirements.keys)
        // Rules are kept by the database, and stories are lived in the browser.
        if (!(id.startsWith('B') ? backend : browser).containsKey(id)) id,
    ];
    expect(missing, isEmpty, reason: 'stories need a browser test, rules a backend test');

    String cell(Set<String>? names) => names == null ? '' : ([...names]..sort()).map((name) => '`$name`').join(', ');
    final map = StringBuffer('''
# Test map

Which tests cover each story and rule from [requirements.md](requirements.md). Written by `test/test_map_test.dart`, which fails when a story has no browser test, a rule has no backend test, or this page is out of date.

| ID | Browser tests, in `e2e/` | App tests, in `test/` | Backend tests, in `supabase/tests/` |
| --- | --- | --- | --- |
''');
    for (final id in requirements.keys) {
      map.writeln('| $id | ${cell(browser[id])} | ${cell(app[id])} | ${cell(backend[id])} |');
    }
    final page = File('docs/test-map.md');
    if (Platform.environment['WRITE_MAP'] == '1') page.writeAsStringSync('$map');
    expect(page.readAsStringSync(), '$map', reason: 'run: WRITE_MAP=1 flutter test test/test_map_test.dart');
  });
}
