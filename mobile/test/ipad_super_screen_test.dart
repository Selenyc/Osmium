import 'package:flutter_test/flutter_test.dart';
import 'package:osmium_mobile/core/models/host_status.dart';
import 'package:osmium_mobile/core/models/osmium_settings.dart';
import 'package:osmium_mobile/core/models/remote_session_profile.dart';
import 'package:osmium_mobile/services/engine/platform_bridge.dart';
import 'package:osmium_mobile/services/session/ipad_super_screen.dart';

const ready = HostSessionStatusDto(
  sessionVirtualDisplay: HostSessionVirtualDisplayDto(
    superSupported: true,
    ready: true,
  ),
);

IpadSuperScreenAttempt? start({
  int width = 2388,
  int height = 1668,
  double hz = 120,
  int limit = 120,
  bool ipad = true,
  bool lowPower = false,
  bool sameAccount = true,
  bool pairedLan = false,
  bool viewOnly = false,
  bool extended = false,
}) => IpadSuperScreenAttempt.start(
  metrics: NativeDisplayMetrics(
    widthPx: width,
    heightPx: height,
    xdpi: 0,
    ydpi: 0,
    density: 2,
    refreshRate: hz,
    physicalWidthMm: 0,
    physicalHeightMm: 0,
    isPortrait: height > width,
    isIpad: ipad,
    lowPowerMode: lowPower,
  ),
  maxHz: limit,
  sameAccount: sameAccount,
  lanPairing: pairedLan,
  viewOnly: viewOnly,
  extendedDisplay: extended,
);

IpadScreenMode? take(
  IpadSuperScreenAttempt? attempt, {
  HostSessionStatusDto host = ready,
  int elapsed = 80,
  bool canControl = true,
}) => attempt?.take(
  host: host,
  elapsed: Duration(milliseconds: elapsed),
  canControl: canControl,
);

void main() {
  test('2021 iPad Pro 11-inch requests its native pixels at 120 Hz once', () {
    final attempt = start();
    expect(take(attempt), (width: 2388, height: 1668, refreshRate: 120));
    expect(take(attempt), isNull);
  });

  test('12.9-inch uses landscape pixels even if connecting in portrait', () {
    expect(take(start(width: 2048, height: 2732)), (
      width: 2732,
      height: 2048,
      refreshRate: 120,
    ));
  });

  test('honor supported rate, low power mode and the explicit 60 Hz limit', () {
    expect(take(start(hz: 60))?.refreshRate, 60);
    expect(take(start(lowPower: true))?.refreshRate, 60);
    expect(take(start(limit: 60))?.refreshRate, 60);
    expect(take(start(hz: 144))?.refreshRate, 120);
    expect(take(start(hz: 119.88))?.refreshRate, 120);
  });

  test('only enabled same-account iPad control sessions qualify', () {
    expect(start(ipad: false), isNull);
    expect(start(limit: 0), isNull);
    expect(start(limit: -1), isNull);
    expect(start(sameAccount: false), isNull);
    expect(start(pairedLan: true), isNull);
    expect(start(viewOnly: true), isNull);
    expect(start(extended: true), isNull);
    expect(
      IpadSuperScreenAttempt.start(
        metrics: null,
        maxHz: 120,
        sameAccount: true,
        lanPairing: false,
        viewOnly: false,
        extendedDisplay: false,
      ),
      isNull,
    );
  });

  test('never invent a resolution or refresh rate from invalid metrics', () {
    expect(start(width: 0), isNull);
    expect(start(width: 2389), isNull);
    expect(start(width: 4096), isNull);
    expect(start(hz: 0), isNull);
    expect(start(hz: double.nan), isNull);
    expect(start(hz: double.infinity), isNull);
  });

  test('wait for a capable driver, then request exactly once', () {
    final attempt = start()!;
    expect(take(attempt, host: const HostSessionStatusDto()), isNull);
    expect(
      take(
        attempt,
        host: const HostSessionStatusDto(
          sessionVirtualDisplay: HostSessionVirtualDisplayDto(
            superSupported: true,
          ),
        ),
      ),
      isNull,
    );
    expect(
      take(
        attempt,
        host: const HostSessionStatusDto(
          sessionVirtualDisplay: HostSessionVirtualDisplayDto(ready: true),
        ),
      ),
      isNull,
    );
    expect(attempt.finished, isFalse);
    expect(take(attempt, elapsed: 2900), isNotNull);
    expect(attempt.finished, isTrue);
    expect(take(attempt, elapsed: 2901), isNull);
  });

  test('late hosts and a loss of control cannot trigger a delayed switch', () {
    final late = start()!;
    expect(take(late, elapsed: 3000), isNull);
    expect(late.finished, isTrue);
    final hidden = start()!;
    expect(take(hidden, canControl: false), isNull);
    expect(take(hidden), isNull);
  });

  test('do not interfere with locked, protected or existing displays', () {
    for (final host in const [
      HostSessionStatusDto(screenLocked: true),
      HostSessionStatusDto(secureDesktopActive: true),
      HostSessionStatusDto(extendedDisplay: true),
      HostSessionStatusDto(privacyScreenActive: true),
      HostSessionStatusDto(
        sessionVirtualDisplay: HostSessionVirtualDisplayDto(
          ready: true,
          superSupported: true,
          width: 1920,
          height: 1080,
        ),
      ),
      HostSessionStatusDto(
        sessionVirtualDisplay: HostSessionVirtualDisplayDto(
          ready: true,
          superSupported: true,
          exclusive: true,
        ),
      ),
      HostSessionStatusDto(
        sessionVirtualDisplay: HostSessionVirtualDisplayDto(
          ready: true,
          superSupported: true,
          streamFailed: true,
        ),
      ),
    ]) {
      final attempt = start()!;
      expect(take(attempt, host: host), isNull);
      expect(take(attempt), isNull);
    }
  });

  test('new and upgraded installs start with regular streaming', () {
    const defaults = OsmiumSettings();
    for (final settings in [
      defaults,
      OsmiumSettings.fromJson({}),
      for (final old in [0, 60, 120, 999])
        OsmiumSettings.fromJson({'ipadSuperScreenHz': old}),
      RemoteSessionProfile(
        settings: {'ipadSuperScreenHz': 120},
      ).apply(defaults),
      OsmiumSettings.fromJson({'ipadAutoSuperScreenHz': 999}),
    ]) {
      expect(settings.ipadSuperScreenHz, 0);
      expect(start(limit: settings.ipadSuperScreenHz), isNull);
    }
  });

  test('only a new explicit choice enables automatic switching', () {
    for (final cap in [60, 120]) {
      final saved = OsmiumSettings.fromJson({
        'ipadSuperScreenHz': 0,
        'ipadAutoSuperScreenHz': cap,
      });
      final next = RemoteSessionProfile(
        settings: {'ipadSuperScreenHz': 120},
      ).apply(saved);
      expect(take(start(limit: next.ipadSuperScreenHz))?.refreshRate, cap);
      final disabled = next.copyWith(ipadSuperScreenHz: 0);
      final restored = OsmiumSettings.fromJson(disabled.toJson());
      expect(start(limit: restored.ipadSuperScreenHz), isNull);
    }
  });

  test(
    'persist only the iPad option and preserve regular streaming choices',
    () {
      const settings = OsmiumSettings(desiredWidth: 2560, desiredFps: 90);
      expect(settings.toJson(), isNot(contains('ipadSuperScreenHz')));
      for (final cap in [0, 60, 120]) {
        final updated = settings.copyWith(ipadSuperScreenHz: cap);
        final saved = OsmiumSettings.fromJson(updated.toJson());
        expect(saved.ipadSuperScreenHz, cap);
        expect(saved.desiredWidth, 2560);
        expect(saved.desiredFps, 90);
        expect(
          RemoteSessionProfile.diff(settings, updated),
          cap == 0 ? isEmpty : {'ipadAutoSuperScreenHz': cap},
        );
      }
    },
  );
}
