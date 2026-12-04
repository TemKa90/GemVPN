import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'generated/simple_locations.g.dart';

typedef LocationMenu = ({String group, List<String> names, String? current});

Map<String, List<String>> simpleLocationGroups(
  Map<String, List<String>> members,
  String root,
  List<String> locations,
) {
  final allowed = locations.toSet();
  Set<String> leaves(String name, Set<String> visited) {
    final found = <String>{};
    final pending = [name];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      if (!visited.add(current)) continue;
      if (allowed.contains(current)) {
        found.add(current);
      } else {
        pending.addAll((members[current] ?? <String>[]).reversed);
      }
    }
    return found;
  }

  return {
    for (final name in members[root] ?? <String>[])
      if (name != root &&
          !allowed.contains(name) &&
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
  bool automatic(Proxy proxy) =>
      proxy.name.startsWith('[БС] ') &&
      GroupTypeExtension.getGroupType(proxy.type) == GroupType.Fallback;
  List<String> names(List<Proxy> proxies) => [
    for (final proxy in proxies)
      if ((!groupNames.contains(proxy.name) || automatic(proxy)) &&
          !reservedCustomProxyNames.contains(proxy.name) &&
          (GroupTypeExtension.getGroupType(proxy.type) == null ||
              automatic(proxy)) &&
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

Duration? _noLocationRetry(int count, Object error) => null;

@Riverpod(retry: _noLocationRetry)
Future<Map<String, List<String>>> profileLocationGroups(Ref ref, int id) async {
  ref.watch(profileProvider(id).select((p) => p?.lastUpdateDate));
  final snapshot = ref.watch(groupsProvider);
  final live = ref.read(groupsProvider.notifier).profileId == id
      ? snapshot
      : const <Group>[];
  final match = await ref.watch(profileMatchTargetProvider(id).future);
  final offline = live.isEmpty
      ? await ref.watch(clashConfigProvider(id).future)
      : null;
  final raw = live.isEmpty
      ? await ref.read(coreHandlerProvider).readConfig(id)
      : const <String, dynamic>{};
  final menu = simpleLocations(
    live,
    match,
    Mode.rule,
    {},
    offline?.proxies ?? [],
  );
  final members = {
    for (final group in (raw['proxy-groups'] as List? ?? []).whereType<Map>())
      if (group['name'] is String)
        group['name'] as String: (group['proxies'] as List? ?? [])
            .whereType<String>()
            .toList(),
    for (final group in live) group.name: group.all.map((p) => p.name).toList(),
  };
  members.putIfAbsent(GroupName.GLOBAL.name, () => members.keys.toList());
  return simpleLocationGroups(members, menu.group, menu.names);
}

@riverpod
String? simpleLocationScope(Ref ref, int id) {
  final selected = ref.watch(
    appSettingProvider.select((s) => s.simpleLocationGroups['$id']),
  );
  ref.listen(profileLocationGroupsProvider(id), (_, next) {
    if (next.isLoading ||
        next.hasError ||
        selected == null ||
        next.value?.containsKey(selected) != false) {
      return;
    }
    Future.microtask(() {
      if (!ref.mounted ||
          ref.read(appSettingProvider).simpleLocationGroups['$id'] !=
              selected) {
        return;
      }
      ref.read(appSettingProvider.notifier).setLocationGroup(id, null);
      if (ref.read(currentProfileIdProvider) == id) {
        dialogs.showBanner(
          currentAppLocalizations.locationGroupRemoved(selected),
        );
      }
    });
  }, fireImmediately: true);
  return selected;
}
