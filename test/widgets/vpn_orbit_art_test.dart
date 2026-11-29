import 'dart:ui' as ui;

import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/gem_orbit.dart';
import 'package:fl_clash/widgets/vpn_orbit_art.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Orbit moves only for a visible connected VPN with motion enabled',
    (tester) async {
      final container = ProviderContainer(
        overrides: [suspendProvider.overrideWithValue(false)],
      );
      addTearDown(container.dispose);
      final boundary = GlobalKey();
      Future<void> screen({bool reduced = false}) => tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Center(
                child: RepaintBoundary(
                  key: boundary,
                  child: const SizedBox(
                    width: 360,
                    height: 200,
                    child: VpnOrbitArt(colors: GemOrbit.scheme),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<Uint8List> pixels() async => (await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage();
        try {
          return (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }))!;
      await screen();
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      container.read(runTimeProvider.notifier).value = 1;
      await tester.pump();
      for (
        var i = 0;
        i < 40 && tester.binding.transientCallbackCount == 0;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pump();
      final before = await pixels();
      await tester.pump(const Duration(seconds: 2));
      expect(listEquals(before, await pixels()), isFalse);
      final lastConnectedFrame = await pixels();
      container.read(runTimeProvider.notifier).value = null;
      await tester.pump();
      expect(listEquals(lastConnectedFrame, await pixels()), isTrue);
      await tester.pump(const Duration(seconds: 9));
      expect(listEquals(lastConnectedFrame, await pixels()), isTrue);
      expect(tester.binding.transientCallbackCount, 0);
      container.read(runTimeProvider.notifier).value = 1;
      await tester.pump();
      expect(listEquals(lastConnectedFrame, await pixels()), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(listEquals(lastConnectedFrame, await pixels()), isFalse);
      container.read(appVisibleProvider.notifier).shown = false;
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      container.read(appVisibleProvider.notifier).shown = true;
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await screen(reduced: true);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await screen();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      container.read(runTimeProvider.notifier).value = null;
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
}
