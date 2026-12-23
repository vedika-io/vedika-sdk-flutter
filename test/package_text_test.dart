// The package uploads its library, example and docs, and the public repository
// also carries the tests, so every line is customer facing. Internal tracker ids, pull-request numbers and deployment-status
// notes mean nothing to a customer and go stale.
import 'dart:io';

import 'package:test/test.dart';

final internalReference = RegExp(
  r'(?<![A-Za-z0-9_])(?:[MRP]-\d{3}|SDK-\d{1,3}|INC-\d{8}(?:-\d+)?)(?![0-9])'
  r'|\bPR #\d+|not\s+yet\s+deployed|docs[/]ops[/]',
  caseSensitive: false,
);

void main() {
  test('installation docs use the published package and a pinned Git alternative', () {
    final readme = File('README.md').readAsStringSync();
    final package = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version: (\S+)$', multiLine: true)
        .firstMatch(package)!.group(1)!;
    expect(readme, contains('https://pub.dev/packages/vedika_sdk'));
    expect(readme, contains('vedika_sdk: ^$version'));
    expect(readme, contains('ref: v$version'));
    expect(readme, isNot(contains('not on pub.dev')));
  });

  test('the published archive leaves out tests and the maintainer tool', () {
    final rules = File('.pubignore').readAsLinesSync();
    expect(rules, containsAll(['/test/', '/tool/']));
    // .pubignore replaces .gitignore for publishing, so it must repeat it.
    expect(rules, containsAll(File('.gitignore').readAsLinesSync()));
  });

  test('published files and source tests carry no repository paths', () {
    final repositoryPath = RegExp(
      r'web/[\w-]+|vedika-v\d+|\bvastu\w*\.rs\b|\bsrc/\w+\.rs\b'
      r'|scripts/[\w-]+|sdks/[\w-]+',
    );
    final files = <File>[
      File('README.md'),
      File('CHANGELOG.md'),
      File('pubspec.yaml'),
      for (final dir in ['lib', 'example', 'test', 'tool'])
        ...Directory(dir)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => RegExp(r'\.(dart|md|yaml)$').hasMatch(f.path)),
    ];
    expect(files.length, greaterThan(10));
    expect(
      files.where((f) => repositoryPath.hasMatch(f.readAsStringSync()))
          .map((f) => f.path),
      isEmpty,
    );
    for (final dir in ['web', 'scripts', 'sdks']) {
      expect(repositoryPath.hasMatch('$dir/sample-file'), isTrue);
    }
  });

  test('the docs never put a Vedika key into app code', () {
    final literalKey = RegExp(r"apiKey:\s*'vk_(?:live|ent)_");
    final docs = <File>[
      File('README.md'),
      for (final dir in ['lib', 'example'])
        ...Directory(dir)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => RegExp(r'\.(dart|md)$').hasMatch(f.path)),
    ];
    for (final file in docs) {
      expect(literalKey.hasMatch(file.readAsStringSync()), isFalse, reason: file.path);
    }
    expect(literalKey.hasMatch("VedikaClient(apiKey: 'vk_" "live_x')"), isTrue);
  });

  test('every baseUrl in the docs is a bare origin the client accepts', () {
    final baseUrl = RegExp(r"baseUrl:\s*'(https?://[^']+)'");
    final files = <File>[
      File('README.md'),
      for (final dir in ['lib', 'example'])
        ...Directory(dir)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => RegExp(r'\.(dart|md)$').hasMatch(f.path)),
    ];
    var seen = 0;
    for (final file in files) {
      for (final m in baseUrl.allMatches(file.readAsStringSync())) {
        seen++;
        final uri = Uri.parse(m.group(1)!);
        expect(uri.path.isEmpty || uri.path == '/', isTrue, reason: '${file.path}: ${m.group(1)}');
      }
    }
    expect(seen, greaterThan(2));
  });

  test('shipped files carry no internal references', () {
    final files = <File>[
      File('README.md'),
      File('CHANGELOG.md'),
      File('pubspec.yaml'),
      for (final dir in ['lib', 'test'])
        ...Directory(dir)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart')),
    ];
    final offenders = <String>[];
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (internalReference.hasMatch(lines[i])) {
          offenders.add('${file.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(offenders, isEmpty);

    // Known-positive control: the pattern fires on the shape that shipped.
    expect(internalReference.hasMatch('routing policy (R-' '004).'), isTrue);
    expect(internalReference.hasMatch('SHA-256, UTF-8 and ISO-8601'), isFalse);
  });
}
