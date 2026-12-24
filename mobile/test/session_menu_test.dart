import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' show MiuixTheme, MiuixThemeData;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:osmium_mobile/core/i18n/osmium_l10n.dart';
import 'package:osmium_mobile/core/models/host_status.dart';
import 'package:osmium_mobile/core/models/osmium_settings.dart';
import 'package:osmium_mobile/core/theme/osmium_theme.dart';
import 'package:osmium_mobile/services/engine/osmium_engine.dart';
import 'package:osmium_mobile/services/engine/platform_bridge.dart';
import 'package:osmium_mobile/services/session/remote_session_controller.dart';
import 'package:osmium_mobile/services/signaling/signaling_client.dart';
import 'package:osmium_mobile/ui/session/widgets/control_panel_sheet.dart';
import 'package:osmium_mobile/ui/session/widgets/session_panel_widgets.dart';
import 'package:osmium_mobile/ui/session/widgets/session_rail.dart';
import 'package:osmium_mobile/ui/session/widgets/session_signals.dart';
import 'package:osmium_mobile/ui/session/widgets/session_view.dart';
import 'package:osmium_mobile/ui/session/widgets/touch_control_layer.dart';
import 'package:osmium_mobile/ui/session/widgets/touch_scheme_picker_overlay.dart';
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
final _dock = find.byKey(SessionRail.railKey);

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
  var picker = false;
  var ports = false;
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
            builder: (context, update) => Stack(
              fit: StackFit.expand,
              children: [
                SessionView(
                  controller: session,
                  signals: signals,
                  settings: session.settings.copyWith(autoShowIme: true),
                  panelOpen: panel,
                  keyboardMode: keyboard,
                  portMappingOpen: ports,
                  onOpenPortMapping: () => update(() {
                    panel = false;
                    ports = true;
                  }),
                  onClosePortMapping: () => update(() => ports = false),
                  onOpenPanel: () => update(() => panel = true),
                  onClosePanel: () => update(() => panel = false),
                  onToggleControlMode: () {},
                  onKeyboardModeChanged: (mode) =>
                      update(() => keyboard = mode),
                  onSettingsChanged: (_) {},
                  touchButtons: const [],
                  touchEnabled: false,
                  touchGameMode: false,
                  touchEditing: false,
                  onTouchButtonsChanged: (_) {},
                  onTouchEditingChanged: (_) {},
                  onOpenTouchEditor: () {},
                  onSelectTouchButton: (_) {},
                  touchSchemePickerOpen: picker,
                  onOpenTouchSchemePicker: () => update(() {
                    panel = false;
                    picker = true;
                  }),
                  onDisconnect: () {},
                  onRetry: () {},
                ),
                TouchSchemePickerOverlay(
                  visible: picker,
                  otherPanelOpen: panel || ports,
                  presets: const [],
                  activeId: '',
                  enabled: false,
                  onSelectPreset: (_) {},
                  onChanged: (_, _, {enabled, gameMode}) async => true,
                  onOpenEditor: () {},
                  onStartEditing: () {},
                  onEditNewPreset: () {},
                  onClose: () => update(() => picker = false),
                ),
              ],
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
    await tester.pumpAndSettle();
    expect(taps, 0);
    expect(folded, isTrue);
    expect(tester.getCenter(_open), origin + delta);
    await tester.tap(_open);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(80, 80));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(tester.getCenter(keyboard));
    expect(taps, 0);
    expect(menuTaps, 1);
    await tester.pumpAndSettle();
    expect(tester.getCenter(_open), origin + delta);
    expect(taps, 0);
    await tester.tapAt(origin);
    expect(taps, 1);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    final tucked = tester.getCenter(_open);
    expect(tucked.dx, greaterThan(origin.dx));
    await tester.tapAt(origin + delta);
    await tester.pumpAndSettle();
    expect(taps, 2);
    expect(tester.getCenter(_open), tucked);
    await tester.tapAt(tucked);
    await tester.pumpAndSettle();
    expect(taps, 2);
    expect(_dock, findsOneWidget);
    await tester.tapAt(const Offset(80, 80));
    await tester.pumpAndSettle();
    expect(taps, 2);
    expect(tester.getCenter(_open), origin + delta);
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

  testWidgets('the idle app icon docks, fades, and opens with one edge tap', (
    tester,
  ) async {
    const screen = Size(1024, 768);
    await _showSession(tester, screen);
    final video = find.byType(Texture);
    final originalVideo = tester.getRect(video);
    final start = tester.getCenter(_open);
    final image = find.descendant(of: _open, matching: find.byType(Image));
    expect(image, findsOneWidget);
    expect(
      tester.widget<Image>(image).image,
      isA<AssetImage>().having(
        (a) => a.assetName,
        'asset',
        'assets/images/osmium_logo.png',
      ),
    );
    final fade = find.descendant(of: _open, matching: find.byType(Opacity));
    double opacity() => tester.widget<Opacity>(fade).opacity;
    expect(opacity(), 1);
    await tester.pump(const Duration(milliseconds: 2450));
    expect(tester.getCenter(_open), start);
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump(const Duration(milliseconds: 168));
    expect(opacity(), inExclusiveRange(0.45, 1));
    expect(
      tester.getCenter(image).dx,
      inExclusiveRange(start.dx, screen.width),
    );
    await tester.pumpAndSettle();
    expect(opacity(), closeTo(0.45, 0.001));
    expect(tester.getCenter(image), Offset(screen.width, start.dy));
    expect(tester.getRect(video), originalVideo);
    await tester.tapAt(Offset(screen.width - 12, start.dy));
    await tester.pumpAndSettle();
    expect(_dock, findsOneWidget);
    expect(_open, findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_right_rounded), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.tapAt(const Offset(55, 45));
    await tester.pumpAndSettle();
    expect(tester.getCenter(_open), start);
    expect(opacity(), 1);
    expect(tester.getRect(video), originalVideo);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'idle follows the nearest side without overwriting drag positions',
    (tester) async {
      tester.view.padding = const FakeViewPadding(
        left: 28,
        right: 18,
        bottom: 16,
      );
      const portrait = Size(600, 900);
      await _showSession(tester, portrait);
      final logo = find.descendant(of: _open, matching: find.byType(Image));
      const custom = Offset(188, 413);
      await tester.drag(_open, custom - tester.getCenter(_open));
      await tester.pumpAndSettle();
      expect(tester.getCenter(_open), custom);
      final hold = await tester.startGesture(custom);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(tester.getCenter(_open), custom);
      await hold.cancel();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(tester.getCenter(logo), const Offset(0, 413));
      expect(_open.hitTestable(), findsOneWidget);
      await tester.tapAt(const Offset(12, 413));
      await tester.pumpAndSettle();
      expect(_dock, findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
      await tester.tapAt(const Offset(222, 77));
      await tester.pumpAndSettle();
      expect(tester.getCenter(_open), custom);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(12, 413), const Offset(350, 96));
      await tester.pumpAndSettle();
      final dragged = tester.getCenter(_open);
      expect(dragged.dx, closeTo(350, 1));
      expect(dragged.dy, closeTo(509, 1));
      expect(_dock, findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(tester.getCenter(logo).dx, portrait.width);
      tester.view.physicalSize = const Size(900, 600);
      await tester.pumpAndSettle();
      expect(tester.getCenter(logo).dx, 900 - 18 - 32);
      tester.view.physicalSize = portrait;
      await tester.pumpAndSettle();
      expect(tester.getCenter(_open), dragged);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final left in [true, false]) {
    testWidgets('dock on the real edge around camera cutouts (left: $left)', (
      tester,
    ) async {
      const size = Size(1280, 800);
      tester.view.padding = FakeViewPadding(
        left: left ? 68 : 0,
        right: left ? 0 : 68,
      );
      final cutout = Rect.fromLTWH(left ? 0 : 1212, 309, 68, 62);
      tester.view.displayFeatures = [
        ui.DisplayFeature(
          bounds: cutout,
          type: ui.DisplayFeatureType.cutout,
          state: ui.DisplayFeatureState.unknown,
        ),
      ];
      await _showSession(tester, size);
      final saved = Offset(left ? 302 : 978, 332);
      await tester.drag(_open, saved - tester.getCenter(_open));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      final logo = find.descendant(of: _open, matching: find.byType(Image));
      final center = tester.getCenter(logo);
      expect(center.dx, left ? 0 : size.width);
      expect(center.dy, cutout.top - 32);
      expect(cutout.overlaps(tester.getRect(_open)), isFalse);
      await tester.tapAt(Offset(left ? 12 : size.width - 12, center.dy));
      await tester.pumpAndSettle();
      expect(_dock, findsOneWidget);
      await tester.tapAt(const Offset(135, 93));
      await tester.pumpAndSettle();
      expect(tester.getCenter(_open), saved);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('reduced motion tucks the ball without sliding', (tester) async {
    final platform = tester.binding.platformDispatcher;
    platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(platform.clearAccessibilityFeaturesTestValue);
    await _showSession(tester, const Size(1024, 768));
    await tester.pump(const Duration(seconds: 4));
    final logo = find.descendant(of: _open, matching: find.byType(Image));
    expect(tester.getCenter(logo).dx, 1024);
    await tester.tap(_open);
    await tester.pump();
    expect(_dock, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('manually opened keyboard returns to the rail on outside tap', (
    tester,
  ) async {
    await _showSession(tester, const Size(1024, 768));
    await tester.tap(_open);
    await tester.pumpAndSettle();
    await tester.longPress(find.byIcon(Icons.keyboard_alt_outlined));
    await tester.pumpAndSettle();
    final keyboard = find.byType(VirtualKeyboardOverlay);
    final cover = tester.widget<VirtualKeyboardOverlay>(keyboard).cover!;
    expect(cover.value.height, greaterThan(0));
    expect(_open, findsNothing);
    expect(_dock, findsNothing);
    await tester.tapAt(const Offset(90, 56));
    await tester.pumpAndSettle();
    expect(cover.value.height, 0);
    expect(_dock, findsOneWidget);
    await tester.tapAt(const Offset(90, 56));
    await tester.pumpAndSettle();
    expect(_open, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('two quick outside taps dismiss one layer each, even at edges', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(left: 36, top: 24);
    await _showSession(tester, const Size(900, 520));
    final position = tester.getCenter(_open);
    await tester.tap(_open);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pump();
    const corner = Offset(4, 8);
    await tester.tapAt(corner);
    await tester.pump();
    expect(
      tester.widget<SessionView>(find.byType(SessionView)).panelOpen,
      isFalse,
    );
    await tester.tapAt(corner);
    await tester.pumpAndSettle();
    expect(_dock, findsNothing);
    expect(tester.getCenter(_open), position);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('scheme picker and port mapping return to the same rail', (
    tester,
  ) async {
    await _showSession(tester, const Size(1024, 768));
    final session = find.byType(SessionView);
    final touch = find.byType(TouchControlLayer);
    bool enabled() => tester.widget<TouchControlLayer>(touch).gesturesEnabled;
    expect(enabled(), isTrue);
    await tester.tap(_open);
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    await tester.tap(find.byIcon(Icons.gamepad_outlined));
    await tester.pumpAndSettle();
    expect(tester.widget<SessionView>(session).touchSchemePickerOpen, isTrue);
    expect(_open, findsNothing);
    expect(_dock, findsNothing);
    await tester.tapAt(const Offset(72, 460));
    await tester.pumpAndSettle();
    expect(_dock, findsOneWidget);
    expect(enabled(), isFalse);
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    tester.widget<SessionView>(session).onOpenPortMapping!();
    await tester.pumpAndSettle();
    expect(tester.widget<SessionView>(session).portMappingOpen, isTrue);
    expect(_open, findsNothing);
    expect(_dock, findsNothing);
    await tester.tapAt(const Offset(60, 42));
    await tester.pumpAndSettle();
    expect(_dock, findsOneWidget);
    await tester.tapAt(const Offset(60, 42));
    await tester.pumpAndSettle();
    expect(_open, findsOneWidget);
    expect(enabled(), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('host text focus can still raise the keyboard without a menu', (
    tester,
  ) async {
    await _showSession(tester, const Size(1024, 768));
    final current = find.byType(SessionView);
    final focus = tester.widget<SessionView>(current).signals.textFocus;
    focus.value = const HostTextFocus(active: true, serial: 1);
    await tester.pumpAndSettle();
    expect(
      tester.widget<SessionView>(current).keyboardMode,
      KeyboardOverlayMode.systemIme,
    );
    expect(_open, findsOneWidget);
    expect(
      tester
          .widget<TouchControlLayer>(find.byType(TouchControlLayer))
          .gesturesEnabled,
      isTrue,
    );
    focus.value = HostTextFocus.none;
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SessionView>(current).keyboardMode,
      KeyboardOverlayMode.none,
    );
    expect(_open, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('rotating with Controls open returns to the bottom rail', (
    tester,
  ) async {
    await _showSession(tester, const Size(960, 600));
    await tester.tap(_open);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(600, 960);
    await tester.pumpAndSettle();
    expect(_open, findsNothing);
    expect(_dock, findsNothing);
    expect(
      tester
          .widget<ControlPanelSheet>(find.byType(ControlPanelSheet))
          .railInset,
      0,
    );
    await tester.tapAt(const Offset(36, 32));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(SessionRail.railKey)),
      const Rect.fromLTWH(0, 900, 600, 60),
    );
    await tester.tapAt(const Offset(36, 32));
    await tester.pumpAndSettle();
    expect(_open, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('schemes start immediately from the rail but wait for Controls', (
    tester,
  ) async {
    await _showSession(tester, const Size(1024, 768));
    final picker = find.byType(TouchSchemePickerOverlay);
    final opacity = find.descendant(of: picker, matching: find.byType(Opacity));
    double alpha() => tester.widget<Opacity>(opacity.first).opacity;
    await tester.tap(_open);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.gamepad_outlined));
    await tester.pump();
    expect(_dock, findsNothing, reason: 'hide the dock immediately');
    await tester.pump(const Duration(milliseconds: 16));
    expect(alpha(), greaterThan(0));
    expect(alpha(), lessThan(1));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(72, 460));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    tester
        .widget<SessionView>(find.byType(SessionView))
        .onOpenTouchSchemePicker!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(alpha(), 0);
    expect(_dock, findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(alpha(), greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opening the keyboard hides the rail on the first frame', (
    tester,
  ) async {
    await _showSession(tester, const Size(1024, 768));
    await tester.tap(_open);
    await tester.pumpAndSettle();
    await tester.longPress(find.byIcon(Icons.keyboard_alt_outlined));
    await tester.pump();
    expect(_dock, findsNothing, reason: 'hide the dock immediately');
    expect(_open, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the rail hides as Controls opens and returns in place', (
    tester,
  ) async {
    await _showSession(tester, const Size(1024, 768));
    final rail = find.byKey(SessionRail.railKey);
    final sheet = find.byType(ControlPanelSheet);
    final surface = find.descendant(
      of: sheet,
      matching: find.byType(SessionPanelShell),
    );
    await tester.tap(_open);
    await tester.pumpAndSettle();
    final rest = tester.getRect(rail);
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pump();
    expect(rail, findsNothing, reason: 'hide the dock immediately');
    await tester.pump(const Duration(milliseconds: 16));
    expect(rail, findsNothing);
    expect(surface, findsOneWidget);
    final first = tester.getRect(surface);
    expect(first.left, lessThan(1024));
    await tester.pump(const Duration(milliseconds: 70));
    expect(tester.getRect(surface).left, lessThan(first.left));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(80, 96));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    expect(surface, findsOneWidget);
    expect(rail, findsNothing);
    await tester.pump(const Duration(milliseconds: 140));
    expect(surface, findsNothing);
    expect(tester.getRect(rail), rest);
    await tester.pumpAndSettle();
    expect(tester.getRect(rail), rest);
    await tester.tapAt(const Offset(80, 96));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(tester.getRect(rail).left, greaterThan(rest.left));
    expect(_open, findsNothing);
    await tester.pumpAndSettle();
    expect(_open, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final size in [const Size(1024, 768), const Size(768, 1024)]) {
    testWidgets('only the initial dock opening slides at $size', (
      tester,
    ) async {
      await _showSession(tester, size);
      final surface = find.descendant(
        of: find.byType(ControlPanelSheet),
        matching: find.byType(SessionPanelShell),
      );
      await tester.tap(_open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 135));
      final arriving = tester.getRect(_dock);
      await tester.pumpAndSettle();
      final rest = tester.getRect(_dock);
      expect(arriving, isNot(rest));
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pump();
      expect(_dock, findsNothing, reason: 'hide the dock immediately');
      for (var ms = 8; ms <= 260; ms += 8) {
        await tester.pump(const Duration(milliseconds: 8));
        expect(_dock, findsNothing);
        expect(surface, findsOneWidget, reason: 'panel at $ms ms');
        expect(_open, findsNothing);
      }
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(24, 28));
      await tester.pump();
      for (var ms = 8; ms <= 360; ms += 8) {
        await tester.pump(const Duration(milliseconds: 8));
        if (ms < 150) {
          expect(surface, findsOneWidget);
          expect(_dock, findsNothing);
        } else {
          expect(surface, findsNothing);
          expect(tester.getRect(_dock), rest, reason: 'return at $ms ms');
        }
      }
      expect(find.byIcon(Icons.tune_rounded).hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a rapid second dismissal never flashes the dock at $size', (
      tester,
    ) async {
      await _showSession(tester, size);
      final rail = find.byKey(SessionRail.railKey);
      final surface = find.descendant(
        of: find.byType(ControlPanelSheet),
        matching: find.byType(SessionPanelShell),
      );
      final video = find.byType(Texture);
      final before = tester.getRect(video);
      await tester.tap(_open);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(surface, findsOneWidget);
      const outside = Offset(24, 28);
      await tester.tapAt(outside);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 8));
      await tester.tapAt(outside);
      await tester.pump();
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 8));
        expect(rail, findsNothing);
        if (surface.evaluate().isNotEmpty) expect(_open, findsNothing);
        expect(tester.getRect(video), before);
      }
      expect(_open.hitTestable(), findsOneWidget);
      expect(surface, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('reduced motion changes each layer immediately', (tester) async {
    final platform = tester.binding.platformDispatcher;
    platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(platform.clearAccessibilityFeaturesTestValue);
    await _showSession(tester, const Size(1024, 768));
    final rail = find.byKey(SessionRail.railKey);
    final surface = find.descendant(
      of: find.byType(ControlPanelSheet),
      matching: find.byType(SessionPanelShell),
    );
    await tester.tap(_open);
    await tester.pump();
    expect(rail, findsOneWidget);
    expect(_open, findsNothing);
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pump();
    expect(surface, findsOneWidget);
    expect(rail, findsNothing);
    await tester.tapAt(const Offset(80, 90));
    await tester.pump();
    expect(surface, findsNothing);
    expect(rail, findsOneWidget);
    await tester.tapAt(const Offset(80, 90));
    await tester.pump();
    expect(rail, findsNothing);
    expect(_open.hitTestable(), findsOneWidget);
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
    expect(_dock, findsNothing);
    expect(tester.getCenter(_open), const Offset(32, 178));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('narrow windows dismiss on outside taps during quick toggles', (
    tester,
  ) async {
    await _showSession(tester, const Size(660, 240));
    for (var i = 0; i < 6; i++) {
      await tester.tap(_open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 210));
      expect(_dock, findsOneWidget);
      await tester.tapAt(const Offset(54, 66));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 176));
    }
    await tester.pumpAndSettle();
    expect(_open, findsOneWidget);
    expect(_dock, findsNothing);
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
      final wide = size.width > size.height;
      final rail = tester.getRect(find.byKey(SessionRail.railKey));
      expect(
        find.descendant(
          of: _dock,
          matching: find.byIcon(
            wide
                ? Icons.keyboard_arrow_right_rounded
                : Icons.keyboard_arrow_down_rounded,
          ),
        ),
        findsNothing,
      );
      expect(rail.right, size.width);
      expect(rail.bottom, size.height);
      expect(rail.width, wide ? 76 : size.width);
      expect(rail.height, wide ? size.height : 60);
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(find.byIcon(Icons.tune_rounded).hitTestable(), findsNothing);
      await tester.pumpAndSettle();
      fixed();
      final controls = find.byType(ControlPanelSheet);
      expect(tester.widget<ControlPanelSheet>(controls).visible, isTrue);
      expect(_open, findsNothing);
      expect(_dock, findsNothing);
      await tester.tapAt(const Offset(48, 40));
      await tester.pumpAndSettle();
      fixed();
      expect(tester.widget<ControlPanelSheet>(controls).visible, isFalse);
      expect(_open, findsNothing);
      expect(_dock, findsOneWidget);
      await tester.tapAt(const Offset(48, 40));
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
