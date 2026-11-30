import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/features/profile_bundle.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final url = 'https://vpn.example/sub/${'k' * 43}';
  final texts = {
    'vless': 'vless://key@gateway.example:20000#Romania\n',
    'vless-ws': 'vless://key@gateway.example:20001#NL%20WS\n',
    'hysteria2': 'hysteria2://key@gateway.example:443#Hy2\n',
  };
  late Directory home;
  setUp(() async {
    home = await Directory.systemTemp.createTemp('profile-bundle-test-');
    await useAppPaths(home);
    addTearDown(() => home.delete(recursive: true));
  });
  Response<Uint8List> response({
    String type = profileBundleType,
    List<Object>? parts,
    String prefix = '💎Gem VPN · ',
  }) => Response(
    requestOptions: RequestOptions(path: url),
    headers: Headers.fromMap({
      'content-type': [type],
      'subscription-userinfo': ['upload=10; download=20; expire=1800000000'],
    }),
    data: Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'profiles':
              parts ??
              [
                for (final entry in texts.entries)
                  {
                    'id': entry.key,
                    'name': '$prefix${profileBundleLegacyNames[entry.key]}',
                    'text': entry.value,
                  },
              ],
        }),
      ),
    ),
  );

  test(
    'one source becomes three profiles with one credential and shared expiry',
    () {
      final bundle = ProfileBundle.parse(response())!;
      final profiles = bundle.plan(Profile.normal(url: url), []);
      expect(profiles.map((p) => p.label), [
        '💎Gem VPN · VLESS',
        '💎Gem VPN · VLESS WS',
        '💎Gem VPN · Hysteria2',
      ]);
      expect(profiles.map((p) => profileBundleRoot(p.url)).toSet(), {
        profileBundleRoot(url),
      });
      expect(profiles.map((p) => p.subscriptionInfo?.expire).toSet(), {
        1800000000,
      });
      expect(profiles.map((p) => p.id).toSet().length, 3);
    },
  );

  test(
    'migration preserves the old id and selected location in its protocol profile',
    () {
      final source = Profile.normal(
        url: url,
      ).copyWith(label: 'Gem VPN', selectedMap: {'GLOBAL': 'NL WS'});
      final bundle = ProfileBundle.parse(response())!;
      final profiles = bundle.plan(source, [source]);
      final retained = profiles.singleWhere((p) => p.id == source.id);
      expect(retained.label, '💎Gem VPN · VLESS WS');
      expect(retained.selectedMap, source.selectedMap);
      expect(Uri.parse(retained.url).queryParameters['profile'], 'vless-ws');
    },
  );

  test('reimport and sibling refresh reuse ids and custom names', () {
    final bundle = ProfileBundle.parse(response())!;
    final initial = bundle.plan(Profile.normal(url: url), []);
    final existing = [
      initial[0].copyWith(label: 'My VLESS'),
      initial[1].copyWith(label: 'VLESS WS', subscriptionInfo: null),
      initial[2],
    ];
    final repeated = bundle.plan(Profile.normal(url: url), existing);
    expect(repeated.map((p) => p.id), existing.map((p) => p.id));
    expect(repeated.first.label, 'My VLESS');
    expect(repeated[1].label, '💎Gem VPN · VLESS WS');
    expect(repeated[2].label, '💎Gem VPN · Hysteria2');
    expect(
      bundle.plan(existing.last, existing).map((p) => p.id),
      existing.map((p) => p.id),
    );
  });

  test('server renames survive storage and preserve custom labels', () {
    final first = ProfileBundle.parse(response())!;
    final saved = first
        .plan(Profile.normal(url: url), [])
        .map((profile) => Profile.fromJson(jsonDecode(jsonEncode(profile))))
        .toList();
    final existing = [saved[0], saved[1].copyWith(label: 'My WS'), saved[2]];
    final renamed = ProfileBundle.parse(
      response(prefix: 'New server name · '),
    )!;
    final refreshed = renamed.plan(existing.first, existing);
    expect(refreshed.map((p) => p.label), [
      'New server name · VLESS',
      'My WS',
      'New server name · Hysteria2',
    ]);
    expect(refreshed.map((p) => p.id), existing.map((p) => p.id));
    expect(refreshed.first.subscriptionInfo?.title, refreshed.first.label);
    expect(
      renamed.labelFor(
        'vless',
        saved.first.copyWith(label: 'Edited while downloading'),
      ),
      'Edited while downloading',
    );
  });

  test('ordinary subscriptions are left alone and incomplete bundles fail', () {
    expect(ProfileBundle.parse(response(type: 'text/plain')), isNull);
    expect(
      () => ProfileBundle.parse(
        response(
          parts: [
            {'id': 'vless', 'name': 'VLESS', 'text': ''},
          ],
        ),
      ),
      throwsFormatException,
    );
    expect(
      () => ProfileBundle.parse(
        response(
          parts: [
            for (var i = 0; i < 3; i++)
              {'id': 'vless', 'name': 'VLESS', 'text': ''},
          ],
        ),
      ),
      throwsFormatException,
    );
    for (final prefix in ['', 'Bad\nName']) {
      expect(
        () => ProfileBundle.parse(
          response(
            parts: [
              for (final entry in texts.entries)
                {'id': entry.key, 'name': prefix, 'text': entry.value},
            ],
          ),
        ),
        throwsFormatException,
      );
    }
  });

  test('all three files validate before any saved config changes', () async {
    final bundle = ProfileBundle.parse(response())!;
    final profiles = bundle.plan(Profile.normal(url: url), []);
    for (final profile in profiles) {
      await (await profile.file).writeAsString('previous');
    }
    var count = 0;
    await expectLater(
      bundle.save(profiles, (_, _) async => ++count == 3 ? 'invalid' : null),
      throwsA(isA<Exception>()),
    );
    for (final profile in profiles) {
      expect(await (await profile.file).readAsString(), 'previous');
    }
    expect(await bundle.save(profiles, (_, _) async => null), isTrue);
    for (final profile in profiles) {
      expect(
        await (await profile.file).readAsString(),
        texts[Uri.parse(profile.url).queryParameters['profile']],
      );
    }
  });

  test('deletion during validation cancels the write', () async {
    final bundle = ProfileBundle.parse(response())!;
    final profiles = bundle.plan(Profile.normal(url: url), []);
    for (final profile in profiles) {
      await (await profile.file).writeAsString('previous');
    }
    expect(
      await bundle.save(profiles, (_, _) async => null, canCommit: () => false),
      isFalse,
    );
    for (final profile in profiles) {
      expect(await (await profile.file).readAsString(), 'previous');
    }
  });
}
