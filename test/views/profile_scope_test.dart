import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/simple_locations.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/profiles/scope_card.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _profiles = [
  Profile(id: 7, label: 'Gem VPN', autoUpdateDuration: Duration.zero),
  Profile(id: 8, label: 'Other profile', autoUpdateDuration: Duration.zero),
];
const _groups = {
  'VLESS': ['Oslo'],
  'VLESS WS': ['Rome'],
  'Hysteria2': <String>[],
};

class _UpdatingProfile extends ProfilesAction {
  final finished = Completer<void>();
  @override
  Future<void> updateProfile(
    Profile profile, {
    bool showLoading = false,
  }) async {
    final updates = ref.read(updatingKeysProvider.notifier);
    final operation = updates.start(profile.updatingKey);
    try {
      await finished.future;
    } finally {
      updates.stop(profile.updatingKey, operation);
    }
  }
}

void main() {
  test('scope survives settings serialization independently of full mode', () {
    const settings = AppSettingProps(simpleLocationGroups: {'7': 'VLESS WS'});
    final restored = AppSettingProps.fromJson(jsonDecode(jsonEncode(settings)));
    expect(restored.simpleLocationGroups, {'7': 'VLESS WS'});
    expect(AppSettingProps.fromJson({}).simpleLocationGroups, isEmpty);
  });

  for (final brightness in Brightness.values) {
    testWidgets('profile/group taps preserve selection in $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles(_profiles)),
          currentProfileIdProvider.overrideWithBuild((_, _) => 7),
          appSettingProvider.overrideWithBuild(
            (_, _) => const AppSettingProps(simpleMode: true),
          ),
          profileLocationGroupsProvider.overrideWith((_, _) async => _groups),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      final scheme = seededColorScheme(
        seedColor: const Color(0xff2877cb),
        brightness: brightness,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            theme: ThemeData(colorScheme: scheme),
            child: const ProfilesView(picker: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Object key) async {
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w.key is ValueKey && (w.key as ValueKey).value == key,
          ),
        );
        await tester.pumpAndSettle();
      }

      String? saved(int id) =>
          container.read(appSettingProvider).simpleLocationGroups['$id'];
      expect(find.byType(SelectionBadge), findsOneWidget);
      final badgeCenter = tester.getCenter(find.byType(SelectionBadge));
      await tap(('expand-profile', 7));
      expect(tester.getCenter(find.byType(SelectionBadge)), badgeCenter);
      expect(saved(7), isNull);
      await tap(('profile-group', 7, 'VLESS WS'));
      expect(saved(7), 'VLESS WS');
      expect(find.byType(SelectionBadge), findsOneWidget);
      expect(tester.getCenter(find.byType(SelectionBadge)), badgeCenter);
      final groupRow = find.byKey(
        const ValueKey(('profile-group', 7, 'VLESS WS')),
      );
      expect(
        find.descendant(of: groupRow, matching: find.byType(SelectionBadge)),
        findsNothing,
      );
      expect(
        tester
            .widget<EmojiText>(
              find.descendant(of: groupRow, matching: find.byType(EmojiText)),
            )
            .style
            ?.color,
        scheme.primary,
      );
      await tap(('expand-profile', 7));
      expect(tester.getCenter(find.byType(SelectionBadge)), badgeCenter);
      expect(find.text('Remote · VLESS WS'), findsNothing);
      expect(find.textContaining('VLESS WS'), findsOneWidget);
      expect(saved(7), 'VLESS WS');
      await tester.tap(find.text('Other profile'));
      await tester.pumpAndSettle();
      expect(container.read(currentProfileIdProvider), 8);
      await tester.tap(find.text('Gem VPN'));
      await tester.pumpAndSettle();
      expect(saved(7), 'VLESS WS');
      expect(container.read(currentProfileIdProvider), 7);
      await tap(('profile-header', 7));
      expect(saved(7), isNull);
      await tap(('expand-profile', 8));
      await tap(('profile-group', 8, 'VLESS'));
      expect(saved(8), 'VLESS');
      expect(container.read(currentProfileIdProvider), 8);
      expect(find.byType(SelectionBadge), findsOneWidget);
      expect(find.byType(Tooltip), findsNothing);
      expect(container.read(currentProfileProvider)?.selectedMap, isEmpty);
      expect(container.read(currentProfileProvider)?.currentGroupName, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'updating one profile leaves another profile and its groups usable',
    (tester) async {
      final profiles = [
        for (final p in _profiles) p.copyWith(type: ProfileType.url),
      ];
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles(profiles)),
          profilesActionProvider.overrideWith(_UpdatingProfile.new),
          currentProfileIdProvider.overrideWithBuild((_, _) => 7),
          appSettingProvider.overrideWithBuild(
            (_, _) => const AppSettingProps(simpleMode: true),
          ),
          profileLocationGroupsProvider.overrideWith((_, _) async => _groups),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            locale: Locale('en'),
            child: ProfilesView(picker: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final item = find.byType(ProfileItem).first;
      final update = tester
          .widget<ProfileItem>(item)
          .updateProfile(tester.element(item) as WidgetRef);
      await tester.pump();
      expect(
        container.read(isUpdatingProvider(profiles.first.updatingKey)),
        isTrue,
      );
      expect(container.read(loadingProvider(LoadingTag.profiles)), isFalse);
      await tester.tap(find.text('Other profile'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey(('expand-profile', 8))));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(
        find.byKey(const ValueKey(('profile-group', 8, 'VLESS WS'))),
      );
      await tester.pump();
      expect(container.read(currentProfileIdProvider), 8);
      expect(
        container.read(appSettingProvider).simpleLocationGroups['8'],
        'VLESS WS',
      );
      (container.read(profilesActionProvider.notifier) as _UpdatingProfile)
          .finished
          .complete();
      await update;
      await tester.pumpAndSettle();
      expect(
        container.read(isUpdatingProvider(profiles.first.updatingKey)),
        isFalse,
      );
      expect(container.read(currentProfileIdProvider), 8);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('many groups stay lazy and keep a scrolled selection', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        appSettingProvider.overrideWithBuild((_, _) => const AppSettingProps()),
        profileLocationGroupsProvider.overrideWith(
          (_, _) async => {
            for (var i = 0; i < 150; i++) 'Server group $i': ['Node $i'],
          },
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 390,
              child: ProfileScopeCard(
                profile: _profiles.first,
                active: true,
                subtitle: 'Local',
                updating: false,
                onActivate: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(('expand-profile', 7))));
    await tester.pumpAndSettle();
    expect(find.text('Server group 149'), findsNothing);
    final list = tester.widget<PrismListView>(find.byType(PrismListView));
    list.controller!.jumpTo(48 * 144);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey(('profile-group', 7, 'Server group 149'))),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(appSettingProvider).simpleLocationGroups['7'],
      'Server group 149',
    );
    expect(find.byType(SelectionBadge), findsOneWidget);
    list.controller!.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('Server group 149'), findsNothing);
    expect(find.byType(SelectionBadge), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(('expand-profile', 7))));
    await tester.pumpAndSettle();
    expect(find.byType(SelectionBadge), findsOneWidget);
    expect(
      container.read(appSettingProvider).simpleLocationGroups['7'],
      'Server group 149',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'loading and errors preserve group; successful removal resets it',
    (tester) async {
      var result = Completer<Map<String, List<String>>>();
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles(_profiles)),
          currentProfileIdProvider.overrideWithBuild((_, _) => 8),
          appSettingProvider.overrideWithBuild(
            (_, _) =>
                const AppSettingProps(simpleLocationGroups: {'7': 'VLESS WS'}),
          ),
          profileLocationGroupsProvider.overrideWith((_, _) => result.future),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: ProfileScopeCard(
              profile: _profiles.first,
              active: false,
              subtitle: 'Local',
              updating: false,
              onActivate: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey(('expand-profile', 7))));
      await tester.pump();
      expect(
        container.read(appSettingProvider).simpleLocationGroups['7'],
        'VLESS WS',
      );
      result.completeError(Exception('offline'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Could not load groups'), findsOneWidget);
      expect(
        container.read(appSettingProvider).simpleLocationGroups['7'],
        'VLESS WS',
      );
      result = Completer<Map<String, List<String>>>();
      await tester.tap(find.text('Retry'));
      await tester.pump();
      result.complete({
        'VLESS': ['Oslo'],
      });
      await tester.pumpAndSettle();
      expect(container.read(appSettingProvider).simpleLocationGroups, isEmpty);
      expect(container.read(currentProfileIdProvider), 8);
      expect(tester.takeException(), isNull);
    },
  );
}
