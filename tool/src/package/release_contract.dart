import 'dart:io';

import 'package:fl_clash/common/release_asset.dart';
import 'package:path/path.dart' as p;

import 'manifest.dart';
import 'steps.dart';

typedef ReleaseLookup = ({String reader, String name});

List<String> updaterAssetNames(String version) => [
  releaseAssetName(
    version: version,
    os: ReleaseOs.windows,
    arch: ReleaseArch.amd64,
    form: ReleaseForm.setup,
    extension: 'exe',
  ),
  releaseAssetName(
    version: version,
    os: ReleaseOs.android,
    arch: ReleaseArch.arm64,
    extension: 'apk',
  ),
];

List<ReleaseLookup> releaseLookups(String root, String version) => [
  for (final name in [
    ...updaterAssetNames(version),
    releaseChecksumsName(version),
  ])
    (reader: 'in-app updater', name: name),
  (
    reader: 'Windows portable download',
    name: releaseAssetName(
      version: version,
      os: ReleaseOs.windows,
      arch: ReleaseArch.amd64,
      form: ReleaseForm.portable,
      extension: 'zip',
    ),
  ),
];

/// Every lookup the release gathered in [directory] would fail, as one line
/// each; empty when the release serves them all.
List<String> releaseContractFailures(String root, String directory) {
  final entries = readManifest(directory);
  final versions = {for (final entry in entries) entry.version};
  if (versions.length != 1) {
    throw PackageError('$directory holds versions $versions, not one');
  }
  final version = versions.single;
  final present = {
    for (final file in Directory(directory).listSync().whereType<File>())
      p.basename(file.path),
  };
  final failures = [
    for (final lookup in releaseLookups(root, version))
      if (!present.contains(lookup.name))
        '${lookup.reader} looks for ${lookup.name}, which is missing',
  ];
  final checksums = releaseChecksumsName(version);
  if (!present.contains(checksums)) return failures;
  final sums = File(p.join(directory, checksums)).readAsStringSync();
  final digests = {for (final entry in entries) entry.name: entry.sha256};
  for (final name in updaterAssetNames(version)) {
    if (!present.contains(name)) continue;
    final digest = digests[name];
    if (digest == null) {
      failures.add('in-app updater finds no sha256 for $name in the manifest');
    } else if (releaseChecksum(sums, name) != digest) {
      failures.add(
        'in-app updater finds no matching sha256 for $name in $checksums',
      );
    }
  }
  return failures;
}
