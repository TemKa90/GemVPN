import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:fl_clash/views/dashboard/widgets/card.dart';
import 'package:fl_clash/views/dashboard/widgets/outbound_mode.dart';
import 'package:fl_clash/views/dashboard/widgets/network_takeover.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/gem_logo.dart';
import 'package:fl_clash/widgets/vpn_orbit_art.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/widgets/current_outbound.dart';
import 'package:fl_clash/views/dashboard/widgets/profile_detail.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef LocationMenu = ({String group, List<String> names, String? current});

Map<String, List<String>> simpleLocationGroups(
  Map<String, List<String>> members,
  String root,
  List<String> locations,
) {
  final allowed = locations.toSet();
  Set<String> leaves(String name, Set<String> visited) {
    if (!visited.add(name)) return {};
    if (allowed.contains(name)) return {name};
    return {
      for (final child in members[name] ?? <String>[])
        ...leaves(child, visited),
    };
  }

  return {
    for (final name in members[root] ?? <String>[])
      if (name != root &&
          name != GroupName.GLOBAL.name &&
          members.containsKey(name) &&
          !(root == GroupName.GLOBAL.name &&
              members[name]!.any(members.containsKey)))
        name: leaves(name, {root}).toList(),
  };
}

LocationMenu simpleLocations(
  List<Group> groups,
  String? match,
  Mode mode,
  Map<String, String> saved,
  List<Proxy> offline,
) {
  final global = GroupName.GLOBAL.name;
  final target = mode == Mode.rule && match != null
      ? groups.getGroup(match)
      : null;
  final groupNames = {for (final group in groups) group.name};
  List<String> names(List<Proxy> proxies) => [
    for (final proxy in proxies)
      if (!groupNames.contains(proxy.name) &&
          !reservedCustomProxyNames.contains(proxy.name) &&
          GroupTypeExtension.getGroupType(proxy.type) == null &&
          !const {
            'direct',
            'reject',
            'rejectdrop',
            'pass',
            'compatible',
          }.contains(proxy.type.toLowerCase()))
        proxy.name,
  ];
  final available = target?.type == GroupType.Selector
      ? names(target!.all)
      : <String>[];
  final group = available.isNotEmpty ? target : groups.getGroup(global);
  final key =
      group?.name ??
      (groups.isEmpty && mode == Mode.rule ? match : null) ??
      global;
  final entries = available.isNotEmpty
      ? available
      : names(group?.all ?? offline);
  final selection =
      group?.getCurrentSelectedName(saved[key] ?? '') ?? saved[key];
  return (
    group: key,
    names: entries,
    current: entries.contains(selection) ? selection : null,
  );
}

class SimpleHome extends ConsumerStatefulWidget {
  const SimpleHome({super.key});

  @override
  ConsumerState<SimpleHome> createState() => _SimpleHomeState();
}

class _SimpleHomeState extends ConsumerState<SimpleHome> {
  bool _busy = false;
  final _scan = _LocationScan();

  Future<void> _addLink() async {
    final t = context.appLocalizations;
    final value = await dialogs.showCommonDialog<String>(
      child: InputDialog(
        title: t.importFromLink,
        labelText: t.link,
        value: '',
        validator: (input) {
          final link = input?.trim() ?? '';
          return link.isUrl || link.isShareLink ? null : t.invalidLinkTip;
        },
      ),
    );
    if (mounted && value != null) {
      await ref
          .read(profilesActionProvider.notifier)
          .addProfileFromLink(value.trim());
    }
  }

  Future<bool> _apply(
    int id,
    LocationMenu menu,
    String name, {
    bool start = false,
  }) async {
    if (_busy ||
        ref.read(currentProfileIdProvider) != id ||
        !menu.names.contains(name)) {
      return false;
    }
    setState(() => _busy = true);
    try {
      final setup = ref.read(setupActionProvider.notifier);
      if (ref.read(isStartProvider) && setup.appliedProfileId != id) {
        if (!await setup.applyProfile() ||
            !mounted ||
            ref.read(currentProfileIdProvider) != id ||
            setup.appliedProfileId != id) {
          return false;
        }
      }
      final applied = setup.appliedProfileId == id;
      final group = ref.read(groupsProvider.notifier).profileId == id
          ? ref.read(groupsProvider).getGroup(menu.group)
          : null;
      if (applied) {
        if (group != null && !group.all.any((node) => node.name == name)) {
          return false;
        }
        if (group?.getCurrentSelectedName(
              ref.read(proxyNameProvider(menu.group)) ?? '',
            ) !=
            name) {
          await ref
              .read(proxiesActionProvider.notifier)
              .changeProxy(groupName: menu.group, proxyName: name);
          if (!mounted ||
              ref.read(currentProfileIdProvider) != id ||
              ref.read(proxyNameProvider(menu.group)) != name) {
            return false;
          }
        }
      } else {
        ref
            .read(profilesActionProvider.notifier)
            .setSelection(id, menu.group, name);
      }
      if (start && !ref.read(isStartProvider)) {
        _start();
      }
      return true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _start() {
    if (system.isDesktop &&
        !ref.read(patchClashConfigProvider).tun.enable &&
        !ref.read(networkSettingProvider).systemProxy) {
      ref
          .read(networkSettingProvider.notifier)
          .update((s) => s.copyWith(systemProxy: true));
    }
    ref.read(commonActionProvider.notifier).toggleRunning();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appLocalizations;
    final profile = ref.watch(currentProfileProvider);
    final running = ref.watch(isStartProvider);
    final snapshot = ref.watch(groupsProvider);
    final groups = ref.read(groupsProvider.notifier).profileId == profile?.id
        ? snapshot
        : const <Group>[];
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final match = profile != null && mode == Mode.rule
        ? ref.watch(profileMatchTargetProvider(profile.id))
        : null;
    final offline =
        profile != null && groups.getGroup(GroupName.GLOBAL.name) == null
        ? ref.watch(clashConfigProvider(profile.id))
        : null;
    final menu = simpleLocations(
      groups,
      match?.value,
      mode,
      profile?.selectedMap ?? {},
      offline?.value?.proxies ?? [],
    );
    final loading = match?.isLoading == true || offline?.isLoading == true;
    final choices = profile == null || loading ? <String>[] : menu.names;
    final canSwitch = ref.watch(profilesProvider.select((s) => s.length > 1));
    final next = choices.isEmpty ? null : menu.current ?? choices.first;
    final direct = mode == Mode.direct;
    final fallback = mode == Mode.rule && menu.group == GroupName.GLOBAL.name;
    final group = groups.getGroup(menu.group);
    final activeName = direct
        ? 'DIRECT'
        : fallback
        ? null
        : menu.current;
    final capture =
        ref.watch(suspendProvider) == false && ref.watch(appVisibleProvider);
    final testUrl = ref.watch(
      realTestUrlProvider(direct ? null : group?.testUrl),
    );
    final importButton = PopupAnchor(
      targetBuilder: (open) =>
          FilledButton(onPressed: open, child: Text(t.simpleAddConfig)),
      popupBuilder: (_) => PopupMenu(
        items: [
          PopupMenuItem(
            glyph: AppGlyphs.paste,
            label: t.addFromClipboard,
            onPressed: ref
                .read(profilesActionProvider.notifier)
                .addProfileFromClipboard,
          ),
          PopupMenuItem(
            glyph: AppGlyphs.link,
            label: t.importFromLink,
            onPressed: _addLink,
          ),
          PopupMenuItem(
            glyph: AppGlyphs.importFile,
            label: t.importFile,
            onPressed: () =>
                ref.read(profilesActionProvider.notifier).addProfileFormFile(),
          ),
        ],
      ),
    );
    return Scaffold(
      title: appName,
      titleWidget: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          GemLogo(
            size: 26,
            background: SurfaceLevel.page.colorOf(context.colorScheme),
          ),
          const Flexible(
            child: Text(appName, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.settings,
          tooltip: t.settings,
          onPressed: _busy
              ? null
              : () => BaseNavigator.push<void>(
                  context,
                  const ToolsView.settings(),
                ),
        ),
      ],
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (ref.watch(themeSettingProvider.select((s) => s.gemOrbit)))
            VpnOrbitArt(colors: context.colorScheme),
          Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                24,
                context.contentTopPadding + 20,
                24,
                32,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final scale = MediaQuery.textScalerOf(
                          context,
                        ).scale(1).clamp(1.0, double.infinity);
                        final wide = constraints.maxWidth >= 500 * scale;
                        return DashboardDensityScope(
                          density: wide
                              ? DashboardDensity.standard
                              : DashboardDensity.mobile,
                          scale: scale,
                          child: SizedBox(
                            height: wide ? 208 * scale : null,
                            child: CurrentOutboundCard.simple(
                              latencyChip:
                                  running &&
                                      capture &&
                                      profile != null &&
                                      activeName != null
                                  ? _LatencyChip(
                                      key: ValueKey((
                                        profile.id,
                                        activeName,
                                        testUrl,
                                      )),
                                      name: activeName,
                                      url: testUrl,
                                    )
                                  : null,
                              onToggle: _busy
                                  ? null
                                  : running
                                  ? ref
                                        .read(commonActionProvider.notifier)
                                        .toggleRunning
                                  : profile != null && (direct || fallback)
                                  ? _start
                                  : profile == null || next == null
                                  ? null
                                  : () => _apply(
                                      profile.id,
                                      menu,
                                      next,
                                      start: true,
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    const _ConnectionControls(),
                    const SizedBox(height: 16),
                    if (profile == null) ...[
                      Text(t.simpleImportHint, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                    ] else ...[
                      generateGroup([
                        ListItem(
                          leading: const GlyphIcon(AppGlyphs.profiles),
                          title: Text(t.profile),
                          subtitle: EmojiText(profile.realLabel),
                          trailing: canSwitch
                              ? const GlyphIcon(AppGlyphs.swap)
                              : null,
                          onTap: canSwitch && !_busy
                              ? () => showProfilesSheet(context)
                              : null,
                        ),
                        ListItem(
                          leading: const GlyphIcon(AppGlyphs.proxies),
                          title: Text(t.simpleLocation),
                          subtitle: EmojiText(
                            direct
                                ? t.direct
                                : fallback
                                ? t.rule
                                : menu.current ??
                                      (loading
                                          ? t.loading
                                          : choices.isEmpty
                                          ? t.simpleNoLocations
                                          : t.select),
                          ),
                          trailing: choices.isEmpty
                              ? loading
                                    ? null
                                    : IconButton(
                                        tooltip: t.retry,
                                        icon: const GlyphIcon(
                                          AppGlyphs.refresh,
                                        ),
                                        onPressed: () {
                                          ref.invalidate(
                                            profileMatchTargetProvider(
                                              profile.id,
                                            ),
                                          );
                                          ref.invalidate(
                                            clashConfigProvider(profile.id),
                                          );
                                          ref
                                              .read(
                                                setupActionProvider.notifier,
                                              )
                                              .applyProfile(force: true);
                                        },
                                      )
                              : const GlyphIcon(AppGlyphs.chevronForward),
                          onTap: _busy || choices.isEmpty || direct || fallback
                              ? null
                              : () async {
                                  final picked =
                                      await showNestedSheet<(String, int?)>(
                                        context,
                                        builder: (_) => _Locations(
                                          profileId: profile.id,
                                          revision: profile.lastUpdateDate,
                                          scan: _scan,
                                          group: menu.group,
                                          names: choices,
                                          categories: simpleLocationGroups(
                                            {
                                              for (final g
                                                  in offline
                                                          ?.value
                                                          ?.proxyGroups ??
                                                      <ProxyGroup>[])
                                                g.name: g.proxies ?? [],
                                              for (final g in groups)
                                                g.name: g.all
                                                    .map((p) => p.name)
                                                    .toList(),
                                            },
                                            menu.group,
                                            choices,
                                          ),
                                          current: menu.current,
                                        ),
                                      );
                                  if (mounted &&
                                      picked != null &&
                                      ref.read(patchClashConfigProvider).mode ==
                                          mode) {
                                    final (name, latency) = picked;
                                    final applied = await _apply(
                                      profile.id,
                                      menu,
                                      name,
                                    );
                                    if (applied && mounted && latency != null) {
                                      dialogs.showBanner(
                                        '$name · ${t.locationLatency(latency)}',
                                      );
                                    }
                                  }
                                },
                        ),
                      ]),
                      if (choices.isNotEmpty && fallback)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            t.simpleChooseGlobalHint,
                            style: AppTextStyle.footnote.of(context),
                          ),
                        ),
                      const SizedBox(height: 16),
                    ],
                    importButton,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Locations extends ConsumerStatefulWidget {
  const _Locations({
    required this.profileId,
    required this.scan,
    required this.revision,
    required this.group,
    required this.names,
    required this.categories,
    required this.current,
  });
  final int profileId;
  final _LocationScan scan;
  final DateTime? revision;
  final String group;
  final List<String> names;
  final Map<String, List<String>> categories;
  final String? current;
  @override
  ConsumerState<_Locations> createState() => _LocationsState();
}

class _LocationsState extends ConsumerState<_Locations> {
  String query = '';
  bool unavailable = false;
  bool autoPick = false;
  bool picked = false;
  String? category;
  List<String> get locations => widget.categories[category] ?? widget.names;

  void _pick((String, int?) result) {
    if (picked ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        ref.read(currentProfileIdProvider) != widget.profileId ||
        ref.read(currentProfileProvider)?.lastUpdateDate != widget.revision) {
      return;
    }
    picked = true;
    Navigator.of(context).pop(result);
  }

  Future<void> _testAll({bool fastest = false}) async {
    final selected = locations;
    if (selected.isEmpty) return;
    final groupBefore = ref.read(groupsProvider).getGroup(widget.group);
    final scan = widget.scan;
    final stamp = (
      widget.profileId,
      widget.revision,
      widget.group,
      ref.read(realTestUrlProvider(groupBefore?.testUrl)),
    );
    if (fastest && scan.fresh(stamp, selected)) {
      if (scan.best case final best?) {
        _pick(best);
      } else {
        dialogs.showBanner(context.appLocalizations.noLocationResponded);
      }
      return;
    }
    final testing = ref.read(delayTestingGroupsProvider.notifier);
    if (!testing.start(widget.group)) return;
    final groupName = widget.group;
    final generation = scan.begin(stamp, selected);
    setState(() {
      unavailable = false;
      autoPick = fastest;
    });
    try {
      if (ref.read(currentProfileIdProvider) != widget.profileId) return;
      if (ref.read(groupsProvider.notifier).profileId != widget.profileId) {
        await ref.read(setupActionProvider.notifier).applyProfile();
      }
      if (!mounted || ref.read(currentProfileIdProvider) != widget.profileId) {
        return;
      }
      final group =
          ref.read(groupsProvider.notifier).profileId == widget.profileId
          ? ref.read(groupsProvider).getGroup(groupName)
          : null;
      if (group == null) {
        setState(() => unavailable = true);
        return;
      }
      final names = selected.toSet();
      final key = (
        widget.profileId,
        widget.revision,
        groupName,
        ref.read(realTestUrlProvider(group.testUrl)),
      );
      scan.key = key;
      await ref
          .read(proxiesActionProvider.notifier)
          .delayTest(
            group.all.where((proxy) => names.contains(proxy.name)).toList(),
            group.testUrl,
            (delay) => scan.record(generation, delay),
          );
      scan.finish(generation);
      if (mounted && autoPick && !picked && generation == scan.generation) {
        if (scan.best case final best?) {
          _pick(best);
        } else {
          setState(() => autoPick = false);
          dialogs.showBanner(context.appLocalizations.noLocationResponded);
        }
      }
    } catch (_) {
      if (mounted) setState(() => unavailable = true);
    } finally {
      testing.stop(groupName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appLocalizations;
    final groups = ref.watch(groupsProvider);
    final sameProfile = widget.profileId == ref.watch(currentProfileIdProvider);
    final group =
        ref.read(groupsProvider.notifier).profileId == widget.profileId
        ? groups.getGroup(widget.group)
        : null;
    final url = ref.watch(realTestUrlProvider(group?.testUrl));
    final delays = ref.watch(delayDataSourceProvider)[url];
    final testing = ref.watch(
      delayTestingGroupsProvider.select((s) => s.contains(widget.group)),
    );
    final categories = <String?, List<String>>{
      null: widget.names,
      ...widget.categories,
    }.entries.toList();
    if (testing) ref.watch(pendingDelayTestsProvider);
    final currentScan =
        widget.scan.key ==
            (widget.profileId, widget.revision, widget.group, url) &&
        listEquals(locations, widget.scan.names);
    int? delayOf(String name) =>
        group == null || !sameProfile ? null : delays?[name];
    final matches =
        locations.indexed
            .where((item) => item.$2.toLowerCase().contains(query))
            .toList()
          ..sort((a, b) {
            final x = delayOf(a.$2);
            final y = delayOf(b.$2);
            final ratedX = x != null && x > 0;
            final ratedY = y != null && y > 0;
            if (ratedX != ratedY) return ratedX ? -1 : 1;
            final order = ratedX && ratedY ? x.compareTo(y) : 0;
            return order != 0 ? order : a.$1.compareTo(b.$1);
          });
    return BaseScaffold(
      title: t.simpleLocation,
      body: Padding(
        padding: context.listInsets.page(top: context.appBarInset),
        child: Column(
          children: [
            SearchField(
              hintText: t.search,
              onChanged: (s) => setState(() => query = s.trim().toLowerCase()),
            ),
            if (widget.categories.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: LayoutBuilder(
                  builder: (context, box) => SizedBox(
                    height: 48 * MediaQuery.textScalerOf(context).scale(1),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final entry = categories[index];
                        return ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: box.maxWidth),
                          child: Card(
                            key: ValueKey(('location-category', entry.key)),
                            isSelected: category == entry.key,
                            fillsSelection: true,
                            shape: AppShape.full,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            onPressed: testing
                                ? null
                                : () => setState(() => category = entry.key),
                            child: EmojiText(
                              '${entry.key ?? t.connectionsAll} · ${entry.value.length}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.subheadline
                                  .of(context, emphasized: true)
                                  .copyWith(
                                    color: category == entry.key
                                        ? context.colorScheme.onPrimary
                                        : context.colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            if (testing && autoPick)
              Text(
                t.findingFastestLocation,
                style: AppTextStyle.footnote.of(context),
              ),
            FilledButton(
              key: ValueKey((testing, autoPick)),
              onPressed: !sameProfile || locations.isEmpty
                  ? null
                  : testing
                  ? !currentScan || widget.scan.best == null
                        ? null
                        : () => _pick(widget.scan.best!)
                  : () => _testAll(fastest: true),
              child: Text(
                testing ? t.chooseLocationNow : t.chooseFastestLocation,
              ),
            ),
            TextButton(
              key: ValueKey(testing),
              onPressed: testing || !sameProfile || locations.isEmpty
                  ? null
                  : _testAll,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  if (testing)
                    const ActivityIndicator(size: 16)
                  else
                    const GlyphIcon(AppGlyphs.bolt, size: 16),
                  Flexible(child: Text(t.testLocations)),
                ],
              ),
            ),
            if (unavailable) Text(t.locationTestUnavailable),
            Expanded(
              child: matches.isEmpty
                  ? Center(child: Text(t.simpleNoLocations))
                  : PrismListView(
                      padding: EdgeInsets.zero,
                      itemCount: matches.length,
                      itemBuilder: (context, i) {
                        final name = matches[i].$2;
                        final delay = delayOf(name);
                        return ListItem(
                          key: ValueKey(name),
                          title: EmojiText(name),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              Text(
                                delay == null
                                    ? '—'
                                    : delay > 0
                                    ? t.locationLatency(delay)
                                    : delayFailureText(delay, t),
                              ),
                              if (name == widget.current)
                                const SelectionCheck(),
                            ],
                          ),
                          onTap: sameProfile ? () => _pick((name, null)) : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _ScanKey = (int, DateTime?, String, String);

class _LocationScan {
  int generation = 0;
  _ScanKey? key;
  List<String> names = const [];
  DateTime? completed;
  final results = <String, int?>{};
  (String, int)? best;

  bool fresh(_ScanKey candidate, List<String> locations) =>
      candidate == key &&
      listEquals(names, locations) &&
      completed != null &&
      DateTime.now().difference(completed!) < const Duration(minutes: 2);

  int begin(_ScanKey candidate, List<String> locations) {
    key = candidate;
    names = List.of(locations);
    results.clear();
    best = null;
    completed = null;
    return ++generation;
  }

  void record(int run, Delay result) {
    if (run != generation || result.url != key?.$4) return;
    results[result.name] = result.value;
    final value = result.value;
    if (value != null && value > 0 && (best == null || value < best!.$2)) {
      best = (result.name, value);
    }
  }

  void finish(int run) {
    if (run == generation && results.length == names.length) {
      completed = DateTime.now();
    }
  }
}

class _ConnectionControls extends StatelessWidget {
  const _ConnectionControls();

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(
      context,
    ).scale(1).clamp(1.0, double.infinity);
    final height = 56 * scale;
    return DashboardDensityScope(
      density: DashboardDensity.compact,
      scale: scale,
      child: Column(
        spacing: 8,
        children: [
          SizedBox(
            height: height,
            child: const OutboundModeBar(adaptive: true),
          ),
          if (system.isDesktop)
            LayoutBuilder(
              builder: (context, box) {
                const proxy = NetworkTakeoverTile(TakeoverSwitch.systemProxy);
                const tun = NetworkTakeoverTile(TakeoverSwitch.tun);
                if (box.maxWidth < 350 * scale) {
                  return Column(
                    spacing: 8,
                    children: [
                      SizedBox(height: height, child: proxy),
                      SizedBox(height: height, child: tun),
                    ],
                  );
                }
                return SizedBox(
                  height: height,
                  child: const Row(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 3, child: proxy),
                      Expanded(flex: 2, child: tun),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _LatencyChip extends ConsumerWidget {
  const _LatencyChip({super.key, required this.name, required this.url});
  final String name;
  final String url;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ms = ref.watch(
      delayDataSourceProvider.select((map) => map[url]?[name]),
    );
    final t = context.appLocalizations;
    return DashboardChip(
      label:
          '${t.simplePing} ${ms == null
              ? '—'
              : ms > 0
              ? t.locationLatency(ms)
              : '—'}',
      tone: ms == null
          ? DashboardChipTone.idle
          : ms > 0 && ms < 600
          ? DashboardChipTone.ok
          : DashboardChipTone.warn,
      large: !DashboardDensityScope.of(context).isDesktop,
    );
  }
}
