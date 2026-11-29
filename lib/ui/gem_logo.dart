import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:prism_ui/prism_ui.dart';

class GemLogo extends StatelessWidget {
  const GemLogo({super.key, required this.size, required this.background});

  final double size;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final ink = background.computeLuminance() > 0.179
        ? Colors.black
        : Colors.white;
    return SvgPicture.asset(
      'assets_source/images/icon/glyph.svg',
      width: size,
      height: size * 94 / 100,
      colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}
