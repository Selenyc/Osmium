import 'dart:math' as math;

import 'package:osmium_mobile/core/models/host_status.dart';
import 'package:osmium_mobile/services/engine/platform_bridge.dart';

typedef IpadScreenMode = ({int width, int height, int refreshRate});

/// One opportunity per connection. Never take over an existing virtual
/// display or switch monitors because of a late host status.
class IpadSuperScreenAttempt {
  IpadSuperScreenAttempt._(this._target);

  final IpadScreenMode _target;
  bool _finished = false;
  bool get finished => _finished;

  static IpadSuperScreenAttempt? start({
    required NativeDisplayMetrics? metrics,
    required int maxHz,
    required bool sameAccount,
    required bool lanPairing,
    required bool viewOnly,
    required bool extendedDisplay,
  }) {
    if (metrics == null ||
        !metrics.isIpad ||
        (maxHz != 120 && maxHz != 60) ||
        !sameAccount ||
        lanPairing ||
        viewOnly ||
        extendedDisplay ||
        !metrics.refreshRate.isFinite ||
        metrics.refreshRate < 30) {
      return null;
    }
    final width = math.max(metrics.widthPx, metrics.heightPx);
    final height = math.min(metrics.widthPx, metrics.heightPx);
    final hz = math.min(
      metrics.lowPowerMode ? 60 : maxHz,
      metrics.refreshRate.round(),
    );
    if (!HostSessionVirtualDisplayDto.isValidSuperMode(width, height, hz)) {
      return null;
    }
    return IpadSuperScreenAttempt._((
      width: width,
      height: height,
      refreshRate: hz,
    ));
  }

  IpadScreenMode? take({
    required HostSessionStatusDto host,
    required Duration elapsed,
    required bool canControl,
  }) {
    if (_finished) return null;
    final display = host.sessionVirtualDisplay;
    if (!canControl ||
        elapsed >= const Duration(seconds: 3) ||
        host.extendedDisplay ||
        host.requiresSecureDesktopInput ||
        host.privacyScreenActive ||
        display?.exists == true ||
        display?.exclusive == true ||
        display?.streamFailed == true) {
      _finished = true;
      return null;
    }
    if (display == null || !display.superSupported || !display.ready) {
      return null;
    }
    _finished = true;
    return _target;
  }
}
