import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/profile_bundle.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yaml/yaml.dart';

import '../helpers/app_paths.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

class _BundleSetup extends SetupAction {
  int applied = 0;
  @override
  void applyProfileDebounce({bool silence = false, bool force = false}) {
    applied++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory home;
  late _MockCoreHandlerInterface core;
  late ProviderContainer container;

  setUpAll(() async {
    loadAppLocalizations(const Locale('en'));
    home = Directory.systemTemp.createTempSync('flclash-profiles-action-');
    await useAppPaths(home);
  });

  tearDownAll(() {
    if (home.existsSync()) home.deleteSync(recursive: true);
  });

  setUp(() {
    core = _MockCoreHandlerInterface();
    when(() => core.validateConfig(any())).thenAnswer((_) async => null);
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
  });

  void decodesTo(String link, List<Map<String, dynamic>> proxies) {
    when(
      () => core.decodeShareLinks([link]),
    ).thenAnswer((_) async => [proxies]);
  }

  Future<void> pumpHost(WidgetTester tester) async {
    const size = Size(1200, 1000);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container.read(viewSizeProvider.notifier).value = size;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: SizedBox()),
      ),
    );
  }

  Future<List<Map>> savedProxies(Profile profile) async {
    final config = loadYaml(await (await profile.file).readAsString()) as Map;
    return [for (final proxy in config['proxies'] as List) proxy as Map];
  }

  test(
    'one subscription import adds three profiles and reimport updates them',
    () async {
      final link = 'https://vpn.example/sub/${'k' * 43}';
      var fetched = 0;
      var prefix = '💎Gem VPN · ';
      final setup = _BundleSetup();
      final scoped = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          setupActionProvider.overrideWith(() => setup),
          profileDownloadProvider.overrideWithValue((url) async {
            fetched++;
            return Response<Uint8List>(
              requestOptions: RequestOptions(path: url),
              headers: Headers.fromMap({
                'content-type': [profileBundleType],
              }),
              data: Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'version': 1,
                    'profiles': [
                      for (final entry in profileBundleLegacyNames.entries)
                        {
                          'id': entry.key,
                          'name': '$prefix${entry.value}',
                          'text': 'proxies: []',
                        },
                    ],
                  }),
                ),
              ),
            );
          }),
        ],
      );
      addTearDown(scoped.dispose);
      scoped.listen(currentProfileIdProvider, (_, _) {});
      globalState.container = scoped;
      final actions = scoped.read(profilesActionProvider.notifier);
      await actions.addProfileFromLink(link);
      final first = scoped.read(profilesProvider);
      expect(first.map((p) => p.label), [
        '💎Gem VPN · VLESS',
        '💎Gem VPN · VLESS WS',
        '💎Gem VPN · Hysteria2',
      ]);
      expect(first.every((p) => p.type == ProfileType.url), isTrue);
      await actions.addProfileFromLink(link);
      expect(
        scoped.read(profilesProvider).map((p) => p.id),
        first.map((p) => p.id),
      );
      expect(fetched, 2);
      verify(() => core.validateConfig(any())).called(6);
      final oldNames = ['VLESS', 'VLESS WS', 'Hysteria2'];
      for (var i = 0; i < first.length; i++) {
        scoped
            .read(profilesProvider.notifier)
            .put(first[i].copyWith(label: oldNames[i], subscriptionInfo: null));
      }
      scoped.read(currentProfileIdProvider.notifier).value = first.last.id;
      await actions.updateProfiles();
      expect(fetched, 3);
      expect(setup.applied, 1);
      expect(scoped.read(currentProfileIdProvider), first.last.id);
      expect(
        scoped.read(profilesProvider).map((p) => p.label),
        first.map((p) => p.label),
      );
      expect(
        scoped.read(profilesProvider).map((p) => p.id),
        first.map((p) => p.id),
      );
      prefix = 'Server renamed · ';
      final custom = scoped.read(profilesProvider)[1].copyWith(label: 'My WS');
      scoped.read(profilesProvider.notifier).put(custom);
      await actions.updateProfiles();
      expect(scoped.read(profilesProvider).map((p) => p.label), [
        'Server renamed · VLESS',
        'My WS',
        'Server renamed · Hysteria2',
      ]);
      expect(scoped.read(currentProfileIdProvider), first.last.id);
      final old = Profile.normal(url: link, label: 'Gem VPN');
      (scoped.read(profilesProvider.notifier) as TestProfiles).replace([old]);
      scoped.read(currentProfileIdProvider.notifier).value = old.id;
      await actions.addProfileFromLink(link);
      final migrated = scoped.read(profilesProvider);
      expect(migrated, hasLength(3));
      expect(migrated.first.id, old.id);
      expect(scoped.read(currentProfileIdProvider), old.id);
    },
  );

  group('addProfileFromLink with a share link', () {
    test('saves a file profile named after the proxy it holds', () async {
      const link = 'vless://id@hk.example.com:443#HK';
      decodesTo(link, [
        {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
      ]);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link);

      final profile = container.read(profilesProvider).single;
      expect(profile.type, ProfileType.file);
      expect(profile.url, isEmpty);
      expect(profile.label, 'HK');
      expect(await savedProxies(profile), [
        {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
      ]);
      verify(() => core.validateConfig(any())).called(1);
    });

    test('names an unnamed proxy after its server', () async {
      const link = 'ss://YWVzLTEyOC1nY206cGFzcw@ss.example.com:8388';
      decodesTo(link, [
        {'name': '', 'type': 'ss', 'server': 'ss.example.com'},
      ]);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link, label: 'Mine');

      final profile = container.read(profilesProvider).single;
      expect(profile.label, 'Mine');
      expect((await savedProxies(profile)).single['name'], 'ss.example.com');
    });

    test('moves a proxy off a name mihomo reserves', () async {
      const link = 'trojan://pass@t.example.com:443#DIRECT';
      decodesTo(link, [
        {'name': 'DIRECT', 'type': 'trojan', 'server': 't.example.com'},
      ]);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link);

      final profile = container.read(profilesProvider).single;
      expect((await savedProxies(profile)).single['name'], 'DIRECT-01');
    });

    testWidgets('reports a link no proxy can be read from and adds nothing', (
      tester,
    ) async {
      const link = 'vmess://not-base64';
      decodesTo(link, const []);
      await pumpHost(tester);

      await container
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(link);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text(currentAppLocalizations.shareLinksInvalid), findsOne);
      expect(container.read(profilesProvider), isEmpty);
      verifyNever(() => core.validateConfig(any()));
    });
  });

  group('addProfilesFromLinks with share links', () {
    const links = [
      'vless://id@hk.example.com:443#HK',
      'trojan://pass@hk2.example.com:443#HK',
      'ss://YWVzLTEyOC1nY206cGFzcw@ss.example.com:8388',
    ];

    test('makes one profile of all their proxies', () async {
      when(() => core.decodeShareLinks(links)).thenAnswer(
        (_) async => [
          [
            {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
          ],
          [
            {'name': 'HK', 'type': 'trojan', 'server': 'hk2.example.com'},
          ],
          [
            {'name': '', 'type': 'ss', 'server': 'ss.example.com'},
          ],
        ],
      );

      await container
          .read(profilesActionProvider.notifier)
          .addProfilesFromLinks(links);

      final profile = container.read(profilesProvider).single;
      expect(profile.type, ProfileType.file);
      expect(
        profile.label,
        currentAppLocalizations.proxiesProfileLabel('HK', 3),
      );
      expect(
        [for (final proxy in await savedProxies(profile)) proxy['name']],
        ['HK', 'HK-01', 'ss.example.com'],
      );
      verify(() => core.decodeShareLinks(links)).called(1);
    });

    testWidgets('names the link no proxy can be read from and adds nothing', (
      tester,
    ) async {
      when(() => core.decodeShareLinks(links)).thenAnswer(
        (_) async => [
          [
            {'name': 'HK', 'type': 'vless', 'server': 'hk.example.com'},
          ],
          const [],
          [
            {'name': '', 'type': 'ss', 'server': 'ss.example.com'},
          ],
        ],
      );
      await pumpHost(tester);

      await container
          .read(profilesActionProvider.notifier)
          .addProfilesFromLinks(links);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      final l10n = currentAppLocalizations;
      expect(
        find.text(
          l10n.failedItem(links.first, l10n.shareLinkUnreadable(links[1])),
        ),
        findsOne,
      );
      expect(container.read(profilesProvider), isEmpty);
      verifyNever(() => core.validateConfig(any()));
    });
  });
}
