import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

abstract final class GemOrbit {
  static const name = 'Gem Orbit';
  static const ink = Color(0xFF100D12);
  static const pink = Color(0xFFFE0AB7);
  static const lime = Color(0xFFE9FF88);

  static const scheme = ColorScheme.dark(
    primary: lime,
    onPrimary: Color(0xFF20260D),
    primaryContainer: Color(0xFF394125),
    onPrimaryContainer: Color(0xFFF0FFA9),
    secondary: pink,
    onSecondary: Color(0xFF24051C),
    secondaryContainer: Color(0xFF50223F),
    onSecondaryContainer: Color(0xFFFFC2E8),
    tertiary: Color(0xFFFF94D9),
    onTertiary: Color(0xFF3D0D31),
    error: Color(0xFFFFB4AA),
    onError: Color(0xFF5D1813),
    errorContainer: Color(0xFF672823),
    onErrorContainer: Color(0xFFFFDAD4),
    surface: ink,
    onSurface: Color(0xFFF8F3F7),
    surfaceDim: ink,
    surfaceBright: Color(0xFF403441),
    surfaceContainerLowest: Color(0xFF0D0A0F),
    surfaceContainerLow: Color(0xFF19141B),
    surfaceContainer: Color(0xFF201F22),
    surfaceContainerHigh: Color(0xFF29282B),
    surfaceContainerHighest: Color(0xFF353438),
    onSurfaceVariant: Color(0xFFCEC2CF),
    outline: Color(0xFF988899),
    outlineVariant: Color(0xFF4C404E),
    inverseSurface: Color(0xFFF1EAF1),
    onInverseSurface: ink,
    inversePrimary: Color(0xFF485600),
    surfaceTint: lime,
  );

  static bool matches(ColorScheme colors) =>
      colors.primary == lime && colors.secondary == pink;
}

class GemOrbitArt extends StatefulWidget {
  const GemOrbitArt({
    super.key,
    required this.colors,
    this.compact = false,
    this.animate = false,
    this.brandPalette = false,
  });
  final ColorScheme colors;
  final bool compact;
  final bool animate;
  final bool brandPalette;

  @override
  State<GemOrbitArt> createState() => _GemOrbitArtState();
}

class _GemOrbitArtState extends State<GemOrbitArt>
    with SingleTickerProviderStateMixin {
  static final _coordinates = _loadCoordinates();
  static Future<Float32List> _loadCoordinates() async {
    final data = await rootBundle.load('assets/data/orbit_land.xyz');
    final points = Float32List(data.lengthInBytes ~/ 2);
    for (var i = 0; i < points.length; i++) {
      points[i] = data.getInt16(i * 2, Endian.little) / 32767;
    }
    return points;
  }

  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 45),
  );
  _LandMesh? _land;
  bool _requested = false;
  bool _motionAllowed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionAllowed =
        !context.disableAnimations && TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didUpdateWidget(GemOrbitArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (!widget.animate || !_motionAllowed) {
      if (_clock.isAnimating) _clock.stop();
    } else if (_land != null) {
      if (!_clock.isAnimating) _clock.repeat();
    } else if (!_requested) {
      _requested = true;
      _prepareLand();
    }
  }

  Future<void> _prepareLand() async {
    final coordinates = await _coordinates;
    if (!mounted) return;
    setState(() => _land = _LandMesh(coordinates));
    _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (_, box) {
              final size = box.biggest;
              final compact = widget.compact;
              final colors = widget.colors;
              final inks = switch ((widget.brandPalette, colors.brightness)) {
                (false, _) => (colors.primary, colors.secondary),
                (true, Brightness.light) => (
                  const Color(0xFF673BB4),
                  const Color(0xFF8546C6),
                ),
                (true, Brightness.dark) => (
                  const Color(0xFFC195FF),
                  const Color(0xFF9955EF),
                ),
              };
              final r = compact
                  ? math.min(size.width * .32, size.height * .56)
                  : math.min(size.width * .31, size.height * .30);
              final center = compact
                  ? Offset(size.width * .82, size.height * .38)
                  : Offset(size.width * .83, size.height * .20 + r * .12);
              final globe = Rect.fromCircle(center: center, radius: r);
              return ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: _OrbitPainter(
                        colors,
                        globe,
                        _clock,
                        _land,
                        inks,
                      ),
                    ),
                    if (_land == null)
                      Positioned.fromRect(
                        rect: globe,
                        child: Image.asset(
                          'assets/images/orbit_land.png',
                          color: inks.$1.withValues(alpha: compact ? .53 : .72),
                          colorBlendMode: BlendMode.srcIn,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.colors, this.globe, this.clock, this.land, this.inks)
    : super(repaint: land == null ? null : clock);
  final Animation<double> clock;
  final _LandMesh? land;
  final (Color, Color) inks;
  final ColorScheme colors;
  final Rect globe;

  @override
  void paint(Canvas canvas, Size size) {
    final r = globe.width / 2;
    if (r <= 0) return;
    final center = globe.center;
    final (primary, secondary) = inks;
    final halo = globe.inflate(r * .32);
    canvas.drawOval(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [
            secondary.withValues(alpha: .19),
            secondary.withValues(alpha: .09),
            secondary.withValues(alpha: 0),
          ],
          stops: const [0, .72, 1],
        ).createShader(halo),
    );
    canvas.drawOval(
      globe,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.45, -.5),
          radius: 1.12,
          colors: [
            Color.alphaBlend(primary.withValues(alpha: .12), colors.surface),
            colors.surface,
            Color.alphaBlend(secondary.withValues(alpha: .24), colors.surface),
          ],
          stops: const [0, .72, 1],
        ).createShader(globe),
    );
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final mesh = land;
    final phase = mesh == null ? 0.0 : clock.value * 2 * math.pi;
    if (mesh != null) mesh.draw(canvas, globe, phase, primary);
    canvas.drawOval(globe, outline..color = primary.withValues(alpha: .29));
    if (mesh != null) {
      for (var i = 0; i < 2; i++) {
        _drawOrbit(canvas, globe, i, phase);
      }
    } else {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(-.38);
      final orbit = Rect.fromCenter(
        center: Offset.zero,
        width: 2.67 * r,
        height: .86 * r,
      );
      canvas.drawArc(
        orbit,
        -.24,
        math.pi + .48,
        false,
        outline..color = secondary.withValues(alpha: .55),
      );
      canvas.restore();
    }
    _drawWaveGrid(canvas, size, phase);
  }

  void _drawWaveGrid(Canvas canvas, Size size, double phase) {
    final w = size.width, h = size.height;
    final wide = w / h >= 1.25, tall = h / w >= 1.4;
    final referenceHeight = wide
        ? 900.0
        : tall
        ? 1920.0
        : 1080.0;
    final scale = h / referenceHeight;
    final horizon =
        h *
        (wide
            ? .77
            : tall
            ? .80
            : .81);
    final amplitude =
        (wide
            ? 54
            : tall
            ? 67
            : 38) *
        scale;
    final (light, violet) = inks;

    Offset project(double x, double z) {
      final depth = z / 16;
      return Offset(
        w * (.5 + (x - .5) * (.42 + depth * 1.25)),
        horizon +
            depth * depth * (h - horizon + 95 * scale) +
            math.sin(x * 9 + z * .54 - phase * 6) *
                amplitude *
                (.25 + depth * .9) +
            math.cos(x * 17 - z * .24 + phase * 5) * amplitude * .25,
      );
    }

    final bounds = Offset.zero & size;
    final mesh = Path();
    for (var row = 0; row <= 16; row++) {
      for (var col = 0; col <= 80; col++) {
        final p = project(-.4 + col * 1.8 / 80, row.toDouble());
        if (col == 0) {
          mesh.moveTo(p.dx, p.dy);
        } else {
          mesh.lineTo(p.dx, p.dy);
        }
      }
    }
    final nearDots = Path(), farDots = Path();
    for (var col = 0; col <= 42; col++) {
      final x = -.4 + col * 1.8 / 42;
      for (var step = 0; step <= 32; step++) {
        final p = project(x, step / 2);
        if (step == 0) {
          mesh.moveTo(p.dx, p.dy);
        } else {
          mesh.lineTo(p.dx, p.dy);
        }
        if (step % 6 == 0 && col % 4 == 0) {
          (x > .7 ? farDots : nearDots).addOval(
            Rect.fromCircle(center: p, radius: 1.6 * scale),
          );
        }
      }
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05 * scale
      ..shader = LinearGradient(
        colors: [
          violet.withValues(alpha: .21),
          violet.withValues(alpha: .82),
          violet.withValues(alpha: .28),
          light.withValues(alpha: .75),
        ],
        stops: const [0, .27, .58, 1],
      ).createShader(bounds);
    canvas.drawPath(mesh, paint);
    canvas.drawPath(nearDots, Paint()..color = violet.withValues(alpha: .75));
    canvas.drawPath(farDots, Paint()..color = light.withValues(alpha: .75));
    final crest = Path();
    for (var i = 0; i <= 100; i++) {
      final x = i / 100;
      final y =
          h * .91 +
          math.sin(x * 9 - phase * 5) * amplitude * .8 +
          math.sin(x * 15 + phase * 3) * amplitude * .35;
      if (i == 0) {
        crest.moveTo(0, y);
      } else {
        crest.lineTo(x * w, y);
      }
    }
    canvas.drawPath(
      crest,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6 * scale
        ..color = violet.withValues(alpha: .45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * scale),
    );
    canvas.drawPath(
      crest,
      paint
        ..strokeWidth = 3.3 * scale
        ..shader = LinearGradient(
          colors: [violet, violet.withValues(alpha: .08), light],
          stops: const [0, .52, 1],
        ).createShader(bounds),
    );
  }

  void _drawOrbit(Canvas canvas, Rect globe, int index, double phase) {
    final r = globe.width / 2;
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: r * 2.6,
      height: r * .85,
    );
    final accent = index == 0 ? colors.secondary : colors.primary;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        colors: [
          accent.withValues(alpha: .14),
          accent.withValues(alpha: .85),
          accent.withValues(alpha: .22),
        ],
      ).createShader(rect);
    canvas.save();
    canvas.translate(globe.center.dx, globe.center.dy);
    canvas.rotate(index == 0 ? -.55 : .48);
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(2))
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.drawArc(rect, math.pi, math.pi, false, line);
    canvas.restore();
    canvas.drawArc(rect, 0, math.pi, false, line);
    for (var n = 0; n < 2; n++) {
      final angle = phase * (index == 0 ? 4 : -3) + n * math.pi + index * 1.7;
      final point = Offset(
        math.cos(angle) * rect.width / 2,
        math.sin(angle) * rect.height / 2,
      );
      if (point.dy < 0 && point.distanceSquared < r * r) continue;
      final color = n == 0 ? colors.primary : colors.secondary;
      final radius = (r * .019).clamp(1.2, 5.0);
      final halo = Rect.fromCircle(center: point, radius: radius * 4.5);
      canvas.drawOval(
        halo,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: .65), color.withValues(alpha: 0)],
          ).createShader(halo),
      );
      canvas.drawCircle(
        point,
        radius,
        Paint()..color = Color.lerp(color, Colors.white, .65)!,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.globe != globe ||
      oldDelegate.land != land ||
      oldDelegate.inks != inks ||
      oldDelegate.clock != clock;
}

class _LandMesh {
  _LandMesh(this.xyz)
    : buckets = List.generate(4, (_) => Float32List(xyz.length ~/ 3 * 2));
  final Float32List xyz;
  final List<Float32List> buckets;
  final counts = Int32List(4);

  void draw(Canvas canvas, Rect globe, double phase, Color color) {
    final sn = math.sin(phase), cs = math.cos(phase);
    final ct = math.cos(.28), st = math.sin(.28);
    final cr = math.cos(.11), sr = math.sin(.11);
    final r = globe.width / 2, center = globe.center;
    counts.fillRange(0, counts.length, 0);
    for (var i = 0; i < xyz.length; i += 3) {
      final px = xyz[i], py = xyz[i + 1], pz = xyz[i + 2];
      final x = px * cs - pz * sn, depth = px * sn + pz * cs;
      final z = py * st + depth * ct;
      if (z <= 1 / 6) continue;
      final y = py * ct - depth * st;
      final scale = 5.9160797831 / (6 - z);
      final u = (x * cr + y * sr) * scale, v = (x * sr - y * cr) * scale;
      final bin = ((.56 - .28 * u - .24 * v) * 4).floor().clamp(0, 3);
      final points = buckets[bin], j = counts[bin];
      points[j] = center.dx + u * r;
      points[j + 1] = center.dy + v * r;
      counts[bin] = j + 2;
    }
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < buckets.length; i++) {
      if (counts[i] == 0) continue;
      paint
        ..color = color.withValues(alpha: .32 + i * .14)
        ..strokeWidth = math.max(.45, r * (.009 + .0017 * i));
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.sublistView(buckets[i], 0, counts[i]),
        paint,
      );
    }
  }
}
