import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' show MiuixTheme, MiuixThemeData;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:osmium_mobile/core/i18n/osmium_l10n.dart';
import 'package:osmium_mobile/core/models/osmium_settings.dart';
import 'package:osmium_mobile/core/theme/osmium_theme.dart';
import 'package:osmium_mobile/services/engine/osmium_engine.dart';
import 'package:osmium_mobile/services/engine/platform_bridge.dart';
import 'package:osmium_mobile/services/session/remote_session_controller.dart';
import 'package:osmium_mobile/services/signaling/signaling_client.dart';
import 'package:osmium_mobile/ui/session/widgets/session_rail.dart';
import 'package:osmium_mobile/ui/session/widgets/session_signals.dart';
import 'package:osmium_mobile/ui/session/widgets/session_view.dart';
import 'package:osmium_mobile/ui/session/widgets/touch_control_layer.dart';
import 'package:osmium_mobile/ui/session/widgets/virtual_keyboard_overlay.dart';

class _Engine extends Fake implements OsmiumEngine {
  @override
  bool get supportsInputBackendSelection => false;
}

class _Signal extends Fake implements SignalingClient {}

class _Session extends RemoteSessionController {
  _Session()
    : super(
        engine: _Engine(),
        platformBridge: PlatformBridge(),
        signaling: _Signal(),
        initialSettings: const OsmiumSettings(),
      );
  @override
  SessionPhase get phase => SessionPhase.streaming;
  @override
  bool get hasReceivedFirstFrame => true;
  @override
  void setPhysicalKeyboardActive(bool active) {}
  @override
  Future<void> disconnect({
    bool notifySignaling = true,
    bool resetState = true,
  }) async {}
}

final _open = find.byKey(SessionRail.expandButtonKey);
final _close = find.byKey(SessionRail.foldButtonKey);

Future<void> _showSession(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final session = _Session();
  final signals = SessionSignals(session);
  signals.video.value = const SessionVideoInfo(
    textureId: 5,
    size: Size(1920, 1080),
  );
  addTearDown(() {
    signals.dispose();
    session.dispose();
  });
  var panel = false;
  var keyboard = KeyboardOverlayMode.none;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MiuixTheme(
        data: MiuixThemeData(
          colors: OsmiumTheme.darkColors(),
          textStyles: OsmiumTheme.textStyles(),
          brightness: Brightness.dark,
        ),
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: StatefulBuilder(
            builder: (context, update) => SessionView(
              controller: session,
              signals: signals,
              settings: session.settings,
              panelOpen: panel,
              keyboardMode: keyboard,
              onOpenPanel: () => update(() => panel = true),
              onClosePanel: () => update(() => panel = false),
              onToggleControlMode: () {},
              onKeyboardModeChanged: (mode) => update(() => keyboard = mode),
              onSettingsChanged: (_) {},
              touchButtons: const [],
              touchEnabled: false,
              touchGameMode: false,
              touchEditing: false,
              onTouchButtonsChanged: (_) {},
              onTouchEditingChanged: (_) {},
              onOpenTouchEditor: () {},
              onSelectTouchButton: (_) {},
              onOpenTouchSchemePicker: () {},
              onDisconnect: () {},
              onRetry: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('dragging, cancelling and opening never reach the stream', (
    tester,
  ) async {
    var taps = 0;
    var menuTaps = 0;
    var longPresses = 0;
    var folded = true;
    var visible = true;
    int? display;
    late StateSetter refresh;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: StatefulBuilder(
          builder: (context, setState) {
            refresh = setState;
            return Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => taps++,
                ),
                SessionRail(
                  actions: [
                    SessionRailAction(
                      icon: Icons.keyboard_alt_outlined,
                      label: 'Keyboard',
                      onTap: () => menuTaps++,
                      onLongPress: () => longPresses++,
                    ),
                    SessionRailAction(
                      icon: Icons.tune_rounded,
                      label: 'Controls',
                      onTap: () {},
                    ),
                  ],
                  displayTargets: (previous: 0, current: 1, next: 2),
                  onSwitchDisplay: (index, _) => display = index,
                  visible: visible,
                  folded: folded,
                  onFoldChanged: (value) => setState(() => folded = value),
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final origin = tester.getCenter(_open);
    final cancel = await tester.startGesture(origin);
    await cancel.moveBy(const Offset(-110, 80));
    await tester.pump();
    await cancel.cancel();
    await tester.pumpAndSettle();
    expect(tester.getCenter(_open), origin);
    const delta = Offset(-218, 104);
    await tester.drag(_open, delta);
    await tester.pumpAndSettle();
    expect(tester.getCenter(_open), origin + delta);
    expect(folded, isTrue);
    expect(taps, 0);
    await tester.tap(_open);
    await tester.pumpAndSettle();
    expect(folded, isFalse);
    final keyboard = find.byIcon(Icons.keyboard_alt_outlined);
    await tester.tap(keyboard);
    await tester.longPress(keyboard);
    await tester.pumpAndSettle();
    expect((menuTaps, longPresses), (1, 1));
    await tester.drag(keyboard, const Offset(0, 95));
    await tester.pumpAndSettle();
    expect(display, 2);
    expect(taps, 0);
    await tester.tapAt(const Offset(80, 80));
    expect(taps, 1);
    await tester.tap(_close);
    await tester.pumpAndSettle();
    expect(tester.getCenter(_open), origin + delta);
    expect(taps, 1);
    await tester.tapAt(origin);
    expect(taps, 2);
    refresh(() => visible = false);
    await tester.pumpAndSettle();
    expect(_open, findsNothing);
    await tester.tapAt(origin + delta);
    expect(taps, 3);
  });

  testWidgets(
    'ball respects safe areas, snaps and remembers each orientation',
    (tester) async {
      const wide = Size(1000, 700);
      const tall = Size(700, 1000);
      tester.view.padding = const FakeViewPadding(
        left: 42,
        right: 26,
        top: 16,
        bottom: 28,
      );
      await _showSession(tester, wide);
      expect(tester.getRect(_open).right, wide.width - 26 - 8);
      final origin = tester.getCenter(_open);
      await tester.drag(_open, Offset(88 - origin.dx, 166 - origin.dy));
      await tester.pumpAndSettle();
      final left = tester.getCenter(_open);
      expect(tester.getRect(_open).left, 42 + 8);
      expect(left.dy, closeTo(166, 0.1));
      tester.view.physicalSize = tall;
      await tester.pumpAndSettle();
      expect(tester.getRect(_open).right, tall.width - 26 - 8);
      await tester.drag(_open, const Offset(-230, 9999));
      await tester.pumpAndSettle();
      final portrait = tester.getRect(_open);
      expect(portrait.bottom, tall.height - 28 - 8);
      tester.view.viewInsets = const FakeViewPadding(bottom: 410);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(_open).bottom,
        lessThanOrEqualTo(tall.height - 410),
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(tester.getRect(_open), portrait);
      tester.view.physicalSize = wide;
      await tester.pumpAndSettle();
      expect(tester.getCenter(_open), left);
      await tester.pumpWidget(const SizedBox.shrink());
      await _showSession(tester, tall);
      expect(tester.getRect(_open), portrait);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('PC keyboard stays put when the rail closes and reopens', (
    tester,
  ) async {
    await _showSession(tester, const Size(1024, 768));
    await tester.tap(_open);
    await tester.pumpAndSettle();
    await tester.longPress(find.byIcon(Icons.keyboard_alt_outlined));
    await tester.pumpAndSettle();
    final keyboard = find.byType(VirtualKeyboardOverlay);
    final keyboardBounds = tester.getRect(keyboard);
    final frame = tester.getRect(find.byType(Texture));
    final cover = tester.widget<VirtualKeyboardOverlay>(keyboard).cover!;
    final height = cover.value.height;
    expect(height, greaterThan(0));
    await tester.tap(_close);
    await tester.pumpAndSettle();
    expect(tester.getRect(_open).bottom, lessThanOrEqualTo(768 - height));
    expect(tester.getRect(keyboard), keyboardBounds);
    expect(cover.value.height, height);
    expect(tester.getRect(find.byType(Texture)), frame);
    await tester.tap(_open);
    await tester.pumpAndSettle();
    expect(tester.getRect(keyboard), keyboardBounds);
    expect(cover.value.height, height);
    expect(tester.getRect(find.byType(Texture)), frame);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('fast swipe uses the final pointer position and never opens', (
    tester,
  ) async {
    await _showSession(tester, const Size(930, 430));
    final origin = tester.getCenter(_open);
    final finger = TestPointer(52);
    await tester.sendEventToBinding(finger.down(origin));
    await tester.sendEventToBinding(
      finger.up().copyWith(position: const Offset(42, 178)),
    );
    await tester.pumpAndSettle();
    expect(_close, findsNothing);
    expect(tester.getCenter(_open), const Offset(32, 178));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('narrow windows keep close reachable through quick toggles', (
    tester,
  ) async {
    await _showSession(tester, const Size(660, 240));
    for (var i = 0; i < 6; i++) {
      await tester.tap(_open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tap(_close.hitTestable().last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(_open, findsOneWidget);
    expect(_close, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final size in [
    const Size(1024, 768),
    const Size(390, 844),
    const Size(844, 390),
    const Size(768, 1024),
  ]) {
    testWidgets('menu leaves video and input fixed at $size', (tester) async {
      await _showSession(tester, size);
      final touch = find.byType(TouchControlLayer);
      final video = find.byType(Texture);
      final view = Offset.zero & size;
      final before = tester.getRect(video);
      void fixed() {
        expect(tester.getRect(touch), view);
        expect(tester.getRect(video), before);
      }

      fixed();
      expect(_open, findsOneWidget);
      await tester.tap(_open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      fixed();
      await tester.pumpAndSettle();
      fixed();
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      fixed();
      await tester.tap(_close);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      fixed();
      await tester.pumpAndSettle();
      fixed();
      expect(_open, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
