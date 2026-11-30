import 'dart:async';

import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/services.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' show FilledButton, Switch;
import 'package:fl_clash/views/simple_home.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _oslo = Proxy(name: 'Oslo', type: 'Vless');
const _riga = Proxy(name: 'Riga', type: 'Vless');
const _rome = Proxy(name: 'Rome', type: 'Vless');
const _group = Group(
  name: 'Gem VPN',
  type: GroupType.Selector,
  now: 'Oslo',
  all: [_oslo, _riga, _rome],
);
const _global = Group(
  name: 'GLOBAL',
  type: GroupType.Selector,
  all: [
    Proxy(name: 'DIRECT', type: 'Direct'),
    Proxy(name: 'Gem VPN', type: 'Selector'),
    _riga,
  ],
);

class _Imports extends ProfilesAction {
  @override
  Future<void> addProfileFromLink(
    String link, {
    String? label,
    String ageSecretKey = '',
  }) async {
    expect(link, 'https://example.org/sub/test');
    putProfile(
      const Profile(
        id: 7,
        label: 'Personal',
        autoUpdateDuration: Duration.zero,
      ),
    );
  }
}

class _Ips extends OutboundIpProbe {
  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({
    routedOutbound: ProbeEntry(phase: ProbePhase.failed),
  });

  @override
  void watch(String target) {}

  @override
  void unwatch(String target) {}
}

class _Pings extends ProxiesAction {
  int singleTests = 0;
  @override
  Future<void> proxyDelayTest(Proxy proxy, [String? testUrl]) async {
    singleTests++;
  }

  var finish = Completer<void>();
  int batches = 0;
  @override
  Future<void> delayTest(
    List<Proxy> proxies, [
    String? testUrl,
    void Function(Delay)? onResult,
  ]) async {
    batches++;
    expect(proxies.map((proxy) => proxy.name), ['Oslo', 'Riga', 'Rome']);
    final url = ref.read(realTestUrlProvider(testUrl));
    ref
        .read(delayDataSourceProvider.notifier)
        .setDelay(Delay(name: 'Riga', url: url, value: 32));
    onResult?.call(Delay(name: 'Riga', url: url, value: 32));
    await finish.future;
    onResult?.call(Delay(name: 'Oslo', url: url, value: 108));
    onResult?.call(Delay(name: 'Rome', url: url, value: -1));
    ref.read(delayDataSourceProvider.notifier).setDelays([
      Delay(name: 'Oslo', url: url, value: 108),
      Delay(name: 'Rome', url: url, value: -1),
    ]);
    ref.read(sortNumProvider.notifier).add();
  }
}

class _Connection extends CommonAction {
  @override
  void toggleRunning() {
    ref.read(runTimeProvider.notifier).value = ref.read(isStartProvider)
        ? null
        : 1;
  }
}

class _GroupPings extends ProxiesAction {
  List<String> tested = [];
  @override
  Future<void> delayTest(
    List<Proxy> proxies, [
    String? testUrl,
    void Function(Delay)? onResult,
  ]) async {
    tested = proxies.map((p) => p.name).toList();
    final url = ref.read(realTestUrlProvider(testUrl));
    for (final proxy in proxies) {
      onResult?.call(Delay(name: proxy.name, url: url, value: 100));
    }
  }
}

void main() {
  test('new installs start simple and saved modes survive upgrades', () {
    expect(Config.realFromJson(null).appSettingProps.simpleMode, isTrue);
    expect(AppSettingProps.fromJson({}).simpleMode, isFalse);
    expect(AppSettingProps.fromJson({'simpleMode': true}).simpleMode, isTrue);
  });

  test('locations follow the match selector and omit routing pseudo-nodes', () {
    final groups = [_global, _group];
    final rule = simpleLocations(groups, 'Gem VPN', Mode.rule, {
      'Gem VPN': 'Riga',
    }, []);
    expect(rule.group, 'Gem VPN');
    expect(rule.names, ['Oslo', 'Riga', 'Rome']);
    expect(rule.current, 'Riga');
    expect(simpleLocations(groups, null, Mode.direct, {}, []).names, ['Riga']);
    expect(simpleLocations([], null, Mode.rule, {}, [_oslo]).names, ['Oslo']);
  });

  test(
    'location categories follow server groups, including nested and empty groups',
    () {
      final members = {
        'ROOT': ['Oslo', 'Riga', 'Rome', 'Server A', 'Server B', 'Empty'],
        'Server A': ['Oslo', 'Nested'],
        'Nested': ['Riga', 'Server A'],
        'Server B': ['Rome'],
        'Empty': ['REJECT'],
      };
      expect(simpleLocationGroups(members, 'ROOT', ['Oslo', 'Riga', 'Rome']), {
        'Server A': ['Oslo', 'Riga'],
        'Server B': ['Rome'],
        'Empty': <String>[],
      });
      expect(
        simpleLocationGroups(
          {
            'GLOBAL': ['ROOT', ...members.keys],
            ...members,
          },
          'GLOBAL',
          ['Oslo', 'Riga', 'Rome'],
        ).containsKey('ROOT'),
        isFalse,
      );
    },
  );

  testWidgets('server category tabs filter locations and scope manual tests', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const firstName = '💎Gem VPN · VLESS';
    const secondName = '💎Gem VPN · VLESS WS';
    const emptyName = '💎Gem VPN · Hysteria2';
    const profile = Profile(
      id: 7,
      label: 'Gem VPN',
      autoUpdateDuration: Duration.zero,
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        proxiesActionProvider.overrideWith(_GroupPings.new),
        outboundIpProbeProvider.overrideWith(_Ips.new),
        profileMatchTargetProvider.overrideWith((_, _) async => 'Gem VPN'),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(profilesActionProvider.notifier).putProfile(profile);
    container.read(groupsProvider.notifier).replaceFor(7, [
      _global,
      _group.copyWith(
        all: [
          ..._group.all,
          const Proxy(name: firstName, type: 'Selector'),
          const Proxy(name: secondName, type: 'Selector'),
          const Proxy(name: emptyName, type: 'Selector'),
        ],
      ),
      const Group(
        name: firstName,
        type: GroupType.Selector,
        all: [_oslo, _riga],
      ),
      const Group(name: secondName, type: GroupType.Selector, all: [_rome]),
      const Group(name: emptyName, type: GroupType.Selector, all: []),
    ]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(locale: Locale('en'), child: SimpleHome()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Location'));
    await tester.tap(find.text('Location'));
    await tester.pumpAndSettle();
    expect(find.text('All · 3'), findsOneWidget);
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    Future<void> select(String? name) async {
      final tab = find.byKey(ValueKey(('location-category', name)));
      await tester.scrollUntilVisible(tab, 250, scrollable: list);
      await Scrollable.ensureVisible(tester.element(tab), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
    }

    await select(secondName);
    expect(find.byKey(const ValueKey('Rome')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('Oslo')), findsNothing);
    await tester.tap(find.text('Check ping'));
    await tester.pumpAndSettle();
    expect(
      (container.read(proxiesActionProvider.notifier) as _GroupPings).tested,
      ['Rome'],
    );
    await select(emptyName);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Choose fastest'),
          )
          .onPressed,
      isNull,
    );
    expect(find.byKey(const ValueKey('Rome')), findsNothing);
    await tester.drag(list, const Offset(2000, 0));
    await tester.pumpAndSettle();
    await select(null);
    expect(find.byKey(const ValueKey('Oslo')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('Rome')).hitTestable(), findsOneWidget);
    await tester.drag(list, const Offset(-2000, 0));
    await tester.pumpAndSettle();
    await select(secondName);
    await tester.tap(find.text('Choose fastest'));
    await tester.pumpAndSettle();
    expect(
      container.read(currentProfileProvider)?.selectedMap['Gem VPN'],
      'Rome',
    );
    expect(container.read(isStartProvider), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fastest waits for a fresh scan and keeps the VPN off', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const profile = Profile(
      id: 7,
      label: 'Gem',
      autoUpdateDuration: Duration.zero,
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        proxiesActionProvider.overrideWith(_Pings.new),
        outboundIpProbeProvider.overrideWith(_Ips.new),
        profileMatchTargetProvider.overrideWith((_, _) async => 'Gem VPN'),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(profilesActionProvider.notifier).putProfile(profile);
    container.read(groupsProvider.notifier).replaceFor(profile.id, [
      _global,
      _group,
    ]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(locale: Locale('en'), child: SimpleHome()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Location'));
    await tester.tap(find.text('Location'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose fastest'));
    await tester.pump();
    expect(find.text('Finding the fastest location…'), findsOneWidget);
    expect(find.text('Choose now'), findsOneWidget);
    expect(
      container.read(currentProfileProvider)?.selectedMap['Gem VPN'],
      isNull,
    );
    (container.read(proxiesActionProvider.notifier) as _Pings).finish
        .complete();
    await tester.pumpAndSettle();
    expect(
      container.read(currentProfileProvider)?.selectedMap['Gem VPN'],
      'Riga',
    );
    expect(container.read(isStartProvider), isFalse);
  });

  testWidgets('first import, location search, power and full mode', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        navigationItemsStateProvider.overrideWithValue(
          NavigationItemsState(
            value: [
              NavigationItem(
                glyph: AppGlyphs.dashboard,
                label: PageLabel.dashboard,
                builder: (_) => const Text('Dashboard body'),
              ),
              NavigationItem(
                glyph: AppGlyphs.settings,
                label: PageLabel.tools,
                builder: (_) => const ToolsView(),
              ),
            ],
          ),
        ),
        profilesProvider.overrideWith(TestProfiles.new),
        commonActionProvider.overrideWith(_Connection.new),
        outboundIpProbeProvider.overrideWith(_Ips.new),
        proxiesActionProvider.overrideWith(_Pings.new),
        profilesActionProvider.overrideWith(_Imports.new),
        profileMatchTargetProvider.overrideWith((_, _) async => 'Gem VPN'),
        clashConfigProvider.overrideWith(
          (_, _) async => const ClashConfig(proxies: [_oslo, _riga]),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.read(viewSizeProvider.notifier).value = const Size(800, 600);
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(simpleMode: true));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(locale: Locale('en'), child: HomePage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add config'));
    await tester.tap(find.text('Add config'));
    await tester.pumpAndSettle();
    expect(find.text('Import from link'), findsOneWidget);
    expect(find.text('Import from file'), findsOneWidget);
    expect(find.text('Organization'), findsNothing);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return {'text': ' https://example.org/sub/test '};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(find.text('Add from clipboard'));
    await tester.pumpAndSettle();
    container.read(groupsProvider.notifier).replaceFor(7, [_group, _global]);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Add config'), findsOneWidget);
    await tester.tap(find.text('Location'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'rig');
    await tester.pumpAndSettle();
    expect(find.text('Oslo').hitTestable(), findsNothing);
    final ping = find.text('Check ping');
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('Riga'))).dy -
          tester.getBottomLeft(ping).dy,
      lessThan(32),
    );
    await tester.tap(ping);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('32 ms'), findsOneWidget);
    expect(container.read(delayTestingGroupsProvider), contains('Gem VPN'));
    (container.read(proxiesActionProvider.notifier) as _Pings).finish
        .complete();
    await tester.pumpAndSettle();
    expect(find.text('32 ms'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('Riga'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('Oslo'))).dy),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('Oslo'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('Rome'))).dy),
    );
    await tester.tap(find.text('Choose fastest'));
    await tester.pumpAndSettle();
    expect(
      container.read(currentProfileProvider)?.selectedMap['Gem VPN'],
      'Riga',
    );
    final pings = container.read(proxiesActionProvider.notifier) as _Pings;
    expect(pings.batches, 1);
    expect(container.read(isStartProvider), isFalse);
    pings.finish = Completer<void>();
    await tester.tap(find.text('Location'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check ping'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('Choose now'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EditableText).hitTestable(), findsNothing);
    expect(container.read(isStartProvider), isFalse);
    pings.finish.complete();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Connect'));
    await tester.tap(find.byTooltip('Connect'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Disconnect'), findsOneWidget);
    expect(find.text('Ping 32 ms'), findsOneWidget);
    expect(pings.singleTests, 0);
    await tester.pump(const Duration(minutes: 2));
    expect(pings.singleTests, 0);
    await tester.tap(find.byTooltip('Disconnect'));
    await tester.pumpAndSettle();
    expect(container.read(isStartProvider), isFalse);
    expect(find.text('Full mode'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).simpleMode, isFalse);
    expect(find.text('Dashboard body').hitTestable(), findsOneWidget);

    await tester.tap(find.byGlyph(AppGlyphs.settings).hitTestable());
    await tester.pumpAndSettle();
    expect(
      tester.widget<Switch>(find.byType(Switch).hitTestable()).value,
      isFalse,
    );
    await tester.tap(find.byType(Switch).hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(SimpleHome), findsOneWidget);
    expect(container.read(appSettingProvider).simpleMode, isTrue);
  });
}
