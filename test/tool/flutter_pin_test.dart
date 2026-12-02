import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

List<int> _parts(String version) =>
    version.split('.').map(int.parse).toList(growable: false);

int _compare(String a, String b) {
  final left = _parts(a);
  final right = _parts(b);
  for (var i = 0; i < left.length && i < right.length; i++) {
    if (left[i] != right[i]) {
      return left[i].compareTo(right[i]);
    }
  }
  return left.length.compareTo(right.length);
}

void main() {
  test('all build jobs pin the supported Flutter version', () {
    final workflow =
        loadYaml(File('.github/workflows/build.yaml').readAsStringSync())
            as YamlMap;
    final versions = <String>[];
    for (final job in (workflow['jobs'] as YamlMap).values.cast<YamlMap>()) {
      for (final step in (job['steps'] as YamlList).cast<YamlMap>()) {
        if ((step['uses'] as String? ?? '').startsWith(
          'subosito/flutter-action@',
        )) {
          versions.add((step['with'] as YamlMap)['flutter-version'] as String);
        }
      }
    }
    expect(versions, isNotEmpty);
    expect(versions.toSet(), hasLength(1));
    for (final pinned in versions) {
      expect(
        _compare(pinned, '3.50.1'),
        greaterThanOrEqualTo(0),
        reason: 'Every build job must use the supported Flutter SDK.',
      );
    }
  });
}
