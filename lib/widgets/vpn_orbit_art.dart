import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/gem_orbit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

class VpnOrbitArt extends ConsumerWidget {
  const VpnOrbitArt({super.key, required this.colors, this.compact = false});

  final ColorScheme colors;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final animate =
        ref.watch(isStartProvider) &&
        !ref.watch(suspendProvider) &&
        ref.watch(appVisibleProvider);
    return GemOrbitArt(
      colors: colors,
      compact: compact,
      animate: animate,
      brandPalette: ref.watch(
        themeSettingProvider.select((s) => s.primaryColor == gemPaletteColor),
      ),
    );
  }
}
