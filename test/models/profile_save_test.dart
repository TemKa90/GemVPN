import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('profile_save_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('Profile.saveFile', () {
    test(
      'a subscription without outbounds cannot replace its saved nodes',
      () async {
        final profile = Profile.normal(url: 'https://offline.invalid/sub');
        const content = 'proxies: [{name: saved, type: direct}]';
        await profile.saveFile(
          utf8.encode(content),
          validate: (_, _) async => null,
        );
        for (final response in [
          'error: unavailable',
          'proxies: []',
          'rules: [MATCH,DIRECT]',
        ]) {
          await expectLater(
            profile.saveFile(
              utf8.encode(response),
              validate: (_, _) async => null,
            ),
            throwsA(isA<MessageException>()),
          );
          expect(await (await profile.file).readAsString(), content);
        }
      },
    );
    test(
      'empty or failed updates preserve the saved file and last good copy',
      () async {
        final profile = Profile.normal(
          label: 'backup',
          url: 'https://offline.invalid/sub',
        );
        Future<String?> validate(String path, String key) async =>
            (await File(path).readAsString()).contains('bad')
            ? 'invalid'
            : null;
        await profile.saveFile(
          Uint8List.fromList(
            utf8.encode('proxies: [{name: first, type: direct}]'),
          ),
          validate: validate,
        );
        await profile.saveFile(
          Uint8List.fromList(
            utf8.encode('proxies: [{name: second, type: direct}]'),
          ),
          validate: validate,
        );
        final saved = await profile.file;
        for (final content in ['', '   ', 'bad']) {
          await expectLater(
            profile.saveFile(
              Uint8List.fromList(utf8.encode(content)),
              validate: validate,
            ),
            throwsA(isA<MessageException>()),
          );
        }
        expect(
          await saved.readAsString(),
          'proxies: [{name: second, type: direct}]',
        );
        expect(
          await File('${saved.path}.last-good').readAsString(),
          'proxies: [{name: first, type: direct}]',
        );
        expect(
          await saved.parent
              .list()
              .where((entry) => entry.path.contains('.profile-'))
              .length,
          0,
        );
      },
    );

    test(
      'a missing profile recovers its backup without requesting the subscription',
      () async {
        final profile = Profile.normal(
          label: 'restore',
        ).copyWith(url: 'https://offline.invalid/sub', type: ProfileType.url);
        await profile.saveFile(
          Uint8List.fromList(
            utf8.encode('proxies: [{name: first, type: direct}]'),
          ),
          validate: (_, _) async => null,
        );
        await profile.saveFile(
          Uint8List.fromList(
            utf8.encode('proxies: [{name: second, type: direct}]'),
          ),
          validate: (_, _) async => null,
        );
        final saved = await profile.file;
        await saved.delete();
        await profile.checkAndUpdateAndCopy(validate: (_, _) async => null);
        expect(
          await saved.readAsString(),
          'proxies: [{name: first, type: direct}]',
        );
      },
    );
    // EditProfileView relies on this throwing rather than silently
    // succeeding, so a caller-level try/catch can surface the failure.
    test('rejects an invalid config without touching the saved file', () async {
      final profile = Profile.normal(label: 'p');
      final bytes = Uint8List.fromList(utf8.encode('bad: ['));

      await expectLater(
        profile.saveFile(bytes, validate: (_, _) async => 'invalid config'),
        throwsA(
          isA<MessageException>().having(
            (e) => e.message,
            'message',
            'invalid config',
          ),
        ),
      );

      final savedFile = await profile.file;
      expect(await savedFile.length(), 0);
    });

    test('copies validated bytes and stamps the update time', () async {
      final profile = Profile.normal(label: 'p');
      final bytes = Uint8List.fromList(utf8.encode('proxies: []'));

      final saved = await profile.saveFile(
        bytes,
        validate: (_, _) async => null,
      );

      expect(saved.lastUpdateDate, isNotNull);
      final savedFile = await profile.file;
      expect(await savedFile.readAsString(), 'proxies: []');
    });

    test('validates with the profile age key', () async {
      final profile = Profile.normal(
        label: 'p',
      ).copyWith(ageSecretKey: 'AGE-SECRET-KEY-1A');
      final bytes = Uint8List.fromList(utf8.encode('proxies: []'));
      String? ageSecretKey;

      await profile.saveFile(
        bytes,
        validate: (_, key) async {
          ageSecretKey = key;
          return null;
        },
      );

      expect(ageSecretKey, 'AGE-SECRET-KEY-1A');
    });
  });
}
