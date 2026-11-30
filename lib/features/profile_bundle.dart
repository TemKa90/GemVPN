import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';

const profileBundleType = 'application/vnd.gem.profiles+json';
const profileBundleLegacyNames = {
  'vless': 'VLESS',
  'vless-ws': 'VLESS WS',
  'hysteria2': 'Hysteria2',
};

String profileBundleRoot(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !RegExp(r'^/sub/[A-Za-z0-9_-]{43}$').hasMatch(uri.path)) {
    return url;
  }
  final query = Map<String, String>.from(uri.queryParameters)
    ..remove('profile');
  return uri.replace(queryParameters: query).removeFragment().toString();
}

class ProfileBundle {
  ProfileBundle(this.parts, this.names, this.info);
  final Map<String, Uint8List> parts;
  final Map<String, String> names;
  final SubscriptionInfo info;

  String labelFor(String id, Profile? profile) {
    final previous =
        profile?.subscriptionInfo?.title ?? profileBundleLegacyNames[id];
    return profile == null || profile.label.isEmpty || profile.label == previous
        ? names[id]!
        : profile.label;
  }

  static ProfileBundle? parse(Response<Uint8List> response) {
    if (response.headers.value('content-type')?.split(';').first.trim() !=
        profileBundleType) {
      return null;
    }
    final json = jsonDecode(
      utf8.decode(decompressUnlabeled(response.data ?? Uint8List(0))),
    );
    if (json is! Map || json['version'] != 1 || json['profiles'] is! List) {
      throw const FormatException('Invalid profile bundle');
    }
    final parts = <String, Uint8List>{};
    final names = <String, String>{};
    for (final part in json['profiles'] as List) {
      if (part is! Map ||
          !profileBundleLegacyNames.containsKey(part['id']) ||
          part['name'] is! String ||
          part['text'] is! String ||
          parts.containsKey(part['id'])) {
        throw const FormatException('Invalid profile bundle');
      }
      final name = (part['name'] as String).trim();
      if (name.isEmpty ||
          name.length > 200 ||
          name.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
        throw const FormatException('Invalid profile name');
      }
      names[part['id'] as String] = name;
      final text = part['text'] as String;
      parts[part['id'] as String] = Uint8List.fromList(
        utf8.encode(
          text.isEmpty
              ? jsonEncode({
                  'proxies': [],
                  'proxy-groups': [
                    {
                      'name': 'Empty',
                      'type': 'select',
                      'proxies': ['REJECT'],
                    },
                  ],
                  'rules': ['MATCH,REJECT'],
                })
              : text,
        ),
      );
    }
    if (parts.length != profileBundleLegacyNames.length) {
      throw const FormatException('Incomplete profile bundle');
    }
    return ProfileBundle(
      parts,
      names,
      SubscriptionInfo.formHString(
        response.headers.value('subscription-userinfo'),
      ),
    );
  }

  String groupFor(Profile source) {
    final requested = Uri.tryParse(source.url)?.queryParameters['profile'];
    if (profileBundleLegacyNames.containsKey(requested)) return requested!;
    for (final selected in source.selectedMap.values) {
      for (final entry in parts.entries) {
        for (final line in const LineSplitter().convert(
          utf8.decode(entry.value),
        )) {
          final uri = Uri.tryParse(line);
          if (uri != null && Uri.decodeComponent(uri.fragment) == selected) {
            return entry.key;
          }
        }
      }
    }
    return 'vless';
  }

  List<Profile> plan(Profile source, List<Profile> existing) {
    final root = profileBundleRoot(source.url);
    final uri = Uri.parse(root);
    final selected = groupFor(source);
    return [
      for (final entry in names.entries)
        () {
          final url = uri
              .replace(
                queryParameters: {...uri.queryParameters, 'profile': entry.key},
              )
              .toString();
          final same = existing.where((p) => p.url == url).firstOrNull;
          final base =
              same ??
              (entry.key == selected
                  ? source
                  : Profile.normal(url: url).copyWith(
                      autoUpdate: source.autoUpdate,
                      autoUpdateDuration: source.autoUpdateDuration,
                    ));
          return base.copyWith(
            url: url,
            label: labelFor(entry.key, same),
            subscriptionInfo: info.copyWith(title: entry.value),
            lastUpdateDate: DateTime.now(),
          );
        }(),
    ];
  }

  Future<bool> save(
    List<Profile> profiles,
    ValidateConfig validate, {
    bool Function()? canCommit,
  }) async {
    final folder = await Directory.systemTemp.createTemp('gem-profile-bundle-');
    final backups = <File, Uint8List?>{};
    try {
      for (final profile in profiles) {
        final id = Uri.parse(profile.url).queryParameters['profile']!;
        final staged = File('${folder.path}/$id');
        await staged.writeAsBytes(parts[id]!);
        final issue = await validate(staged.path, profile.ageSecretKey);
        if (issue != null) throw MessageException(issue);
      }
      if (canCommit != null && !canCommit()) return false;
      try {
        for (final profile in profiles) {
          final target = File(
            await appPath.getProfilePath(profile.id.toString()),
          );
          backups[target] = await target.exists()
              ? await target.readAsBytes()
              : null;
          await target.parent.create(recursive: true);
          final id = Uri.parse(profile.url).queryParameters['profile']!;
          await File('${folder.path}/$id').copy(target.path);
        }
      } catch (_) {
        for (final entry in backups.entries) {
          if (entry.value case final bytes?) {
            await entry.key.writeAsBytes(bytes);
          } else if (await entry.key.exists()) {
            await entry.key.delete();
          }
        }
        rethrow;
      }
      return true;
    } finally {
      await folder.delete(recursive: true);
    }
  }
}
