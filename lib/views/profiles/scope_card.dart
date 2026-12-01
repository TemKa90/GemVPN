import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/simple_locations.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProfileScopeCard extends ConsumerStatefulWidget {
  const ProfileScopeCard({
    super.key,
    required this.profile,
    required this.active,
    required this.subtitle,
    required this.updating,
    required this.onActivate,
    this.minTileHeight,
  });

  final Profile profile;
  final bool active;
  final String subtitle;
  final bool updating;
  final VoidCallback onActivate;
  final double? minTileHeight;

  @override
  ConsumerState<ProfileScopeCard> createState() => _ProfileScopeCardState();
}

class _ProfileScopeCardState extends ConsumerState<ProfileScopeCard> {
  bool _expanded = false;
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  void _select(String? group) {
    ref
        .read(appSettingProvider.notifier)
        .setLocationGroup(widget.profile.id, group);
    widget.onActivate();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appLocalizations;
    final id = widget.profile.id;
    final selected = ref.watch(simpleLocationScopeProvider(id));
    final groups = ref.watch(profileLocationGroupsProvider(id));
    final names = groups.value?.keys.toList() ?? <String>[];
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final rowHeight = math.max(48.0, 48 * scale);
    const bottomInset = 12.0;
    final listHeight = math.min(names.length, 6) * rowHeight + bottomInset;
    final duration = context.motionDuration(commonDuration);
    final expire = widget.profile.type == ProfileType.url
        ? widget.profile.subscriptionInfo?.expireDate
        : null;
    return RepaintBoundary(
      child: Card(
        inert: true,
        isSelected: widget.active,
        radius: AppCorner.xl,
        child: AnimatedSize(
          duration: duration,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PressSurface(
                key: ValueKey(('profile-header', id)),
                fill: Colors.transparent,
                shape: AppShape.xl,
                onPressed: widget.active
                    ? () => _select(null)
                    : widget.onActivate,
                child: ListItem(
                  minTileHeight: widget.minTileHeight,
                  title: ChipTitle(
                    title: widget.profile.realLabel,
                    expire: expire,
                    style: AppTextStyle.headline.of(context),
                  ),
                  subtitle: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${widget.subtitle} · '),
                        TextSpan(
                          text: selected ?? t.wholeProfile,
                          style: selected != null && widget.active
                              ? TextStyle(color: context.colorScheme.primary)
                              : null,
                        ),
                      ],
                    ),
                    style: AppTextStyle.footnote.of(context).toLighter,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      if (widget.updating) const ActivityIndicator(size: 24),
                      Semantics(
                        label: _expanded
                            ? t.collapseProfileGroups
                            : t.expandProfileGroups,
                        expanded: _expanded,
                        child: PressSurface(
                          key: ValueKey(('expand-profile', id)),
                          fill: Colors.transparent,
                          shape: AppShape.full,
                          onPressed: () =>
                              setState(() => _expanded = !_expanded),
                          child: SizedBox.square(
                            dimension: 40,
                            child: Center(
                              child: GlyphIcon(
                                _expanded
                                    ? AppGlyphs.chevronUp
                                    : AppGlyphs.chevronDown,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.active) const SelectionBadge(size: 24),
                    ],
                  ),
                ),
              ),
              if (_expanded)
                if (groups.isLoading && !groups.hasValue)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: ActivityIndicator(),
                  )
                else if (groups.hasError)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(t.profileGroupsLoadFailed),
                        TextButton(
                          onPressed: () {
                            ref.invalidate(clashConfigProvider(id));
                            ref.invalidate(profileMatchTargetProvider(id));
                            ref.invalidate(profileLocationGroupsProvider(id));
                          },
                          child: Text(t.retry),
                        ),
                      ],
                    ),
                  )
                else if (names.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(t.simpleNoLocations),
                  )
                else
                  SizedBox(
                    height: listHeight,
                    child: PrismListView(
                      controller: _scroll ??= sheetScrollController(context),
                      padding: const EdgeInsets.only(bottom: bottomInset),
                      itemCount: names.length,
                      itemExtent: rowHeight,
                      itemBuilder: (context, i) {
                        final name = names[i];
                        final checked = widget.active && selected == name;
                        return Semantics(
                          selected: checked,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: PressSurface(
                              shape: AppShape.md,
                              key: ValueKey(('profile-group', id, name)),
                              onPressed: () => _select(name),
                              fill: checked
                                  ? context.raisedSurfaceLevel.colorOf(
                                      context.colorScheme,
                                    )
                                  : Colors.transparent,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: EmojiText(
                                    name,
                                    style: AppTextStyle.body
                                        .of(context)
                                        .copyWith(
                                          color: checked
                                              ? context.colorScheme.primary
                                              : context.colorScheme.onSurface,
                                        ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
