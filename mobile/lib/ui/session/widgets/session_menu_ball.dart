import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:osmium_mobile/core/theme/osmium_motion.dart';

/// The menu handle lives only inside the session. Positions are relative to
/// the usable area so neither a new window size nor the IME can strand it.
class SessionMenuBall extends StatefulWidget {
  const SessionMenuBall({
    super.key,
    required this.buttonKey,
    required this.active,
    required this.landscape,
    required this.onOpen,
  });

  final Key buttonKey;
  final bool active;
  final bool landscape;
  final VoidCallback onOpen;

  @override
  State<SessionMenuBall> createState() => _SessionMenuBallState();
}

class _SessionMenuBallState extends State<SessionMenuBall>
    with SingleTickerProviderStateMixin {
  static const _idleDelay = Duration(seconds: 3);
  static const _slide = Interval(0.16, 1, curve: Curves.easeInOutCubic);
  static const _fade = Interval(0, 0.7, curve: Curves.easeOut);
  static const double _margin = 8;
  static const double _idleOpacity = 0.45;
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  Timer? _timer;

  static const double _extent = 48;
  static const double _snapDistance = 24;
  static const double _slop = 7;
  static const _initial = Offset(1, 0.42);

  String get _key => widget.landscape
      ? 'session.menuBall.landscape'
      : 'session.menuBall.portrait';

  Offset _position = _initial;
  PointerDownEvent? _down;
  Offset _origin = Offset.zero;
  Offset _beforeDrag = Offset.zero;
  bool _dragging = false;
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
    _scheduleIdle();
  }

  @override
  void didUpdateWidget(covariant SessionMenuBall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    _timer?.cancel();
    _idle.stop();
    if (_down != null) _position = _beforeDrag;
    _down = null;
    _dragging = false;
    if (widget.active) {
      // Start a fresh visible interval when the dock has been dismissed.
      _idle.value = 0;
      _scheduleIdle();
    }
  }

  void _scheduleIdle() {
    _timer?.cancel();
    if (!widget.active || _down != null) return;
    _timer = Timer(_idleDelay, () {
      if (!mounted || !widget.active || _down != null) return;
      if (OsmiumMotion.reduced(context)) {
        _idle.value = 1;
      } else {
        _idle.forward();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _idle.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _touched) return;
      final stored = prefs.getStringList(_key);
      if (stored == null || stored.length != 2) return;
      final x = double.tryParse(stored.first);
      final y = double.tryParse(stored.last);
      if (x == null || y == null || !x.isFinite || !y.isFinite) return;
      setState(() => _position = Offset(x.clamp(0, 1), y.clamp(0, 1)));
    } catch (_) {
      // Position storage is optional, even on a read-only device.
    }
  }

  Future<void> _save(String key, Offset position) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, [
        position.dx.toString(),
        position.dy.toString(),
      ]);
    } catch (_) {
      // Keep the current position in memory if persistence is unavailable.
    }
  }

  void _start(PointerDownEvent event, Offset shift, Size travel) {
    if (!widget.active || _down != null || event.buttons != kPrimaryButton) {
      return;
    }
    _timer?.cancel();
    _idle.stop();
    _touched = true;
    _beforeDrag = _position;
    // Anchor a drag to the icon the finger actually touched, even halfway
    // through docking. Only a completed drag can change the saved position.
    _origin = Offset(
      _position.dx + (travel.width > 0 ? shift.dx / travel.width : 0),
      _position.dy + (travel.height > 0 ? shift.dy / travel.height : 0),
    );
    setState(() => _down = event);
  }

  Offset _translated(Offset delta, Size travel) => Offset(
    travel.width <= 0
        ? _origin.dx
        : (_origin.dx + delta.dx / travel.width).clamp(0, 1),
    travel.height <= 0
        ? _origin.dy
        : (_origin.dy + delta.dy / travel.height).clamp(0, 1),
  );

  void _move(PointerMoveEvent event, Size travel) {
    final start = _down;
    if (start == null || start.pointer != event.pointer) return;
    final delta = event.position - start.position;
    if (!_dragging && delta.distance < _slop) return;
    if (!_dragging) _idle.value = 0;
    setState(() {
      _dragging = true;
      _position = _translated(delta, travel);
    });
  }

  void _finish(PointerEvent event, Size travel) {
    final start = _down;
    if (start == null || event.pointer != start.pointer) return;
    // The last move may have been coalesced. Use the release point even
    // when a short swipe has no intermediate move events.
    final delta = event.position - start.position;
    final moved = _dragging || delta.distance >= _slop;
    setState(() {
      _down = null;
      _dragging = false;
      if (event is PointerCancelEvent) {
        _position = _beforeDrag;
      } else if (moved) {
        _idle.value = 0;
        _position = _translated(delta, travel);
        final x = _position.dx;
        if (travel.width > 0 &&
            math.min(x, 1 - x) * travel.width <= _snapDistance) {
          _position = Offset(x < 0.5 ? 0 : 1, _position.dy);
        }
      }
    });
    _scheduleIdle();
    if (event is PointerCancelEvent) return;
    if (moved) {
      unawaited(_save(_key, _position));
    } else {
      widget.onOpen();
    }
  }

  // Side padding covers an entire strip, but a camera hole occupies only
  // part of it. Use the physical edge and move just far enough to clear it.
  static double _edgeY(
    List<ui.DisplayFeature> features,
    Offset target,
    double radius,
    double minY,
    double maxY,
  ) {
    final obstacles = [
      for (final f in features)
        if (f.type == ui.DisplayFeatureType.cutout &&
            f.bounds.left < target.dx + radius &&
            f.bounds.right > target.dx - radius)
          f.bounds.inflate(radius + _margin),
    ];
    bool clear(double y) => obstacles.every((r) => y <= r.top || y >= r.bottom);
    if (clear(target.dy)) return target.dy;
    double? best;
    for (final rect in obstacles) {
      for (final y in [rect.top, rect.bottom]) {
        if (y < minY || y > maxY || !clear(y)) continue;
        if (best == null || (y - target.dy).abs() < (best - target.dy).abs()) {
          best = y;
        }
      }
    }
    return best ?? target.dy;
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _down != null;
    final pad = MediaQuery.paddingOf(context);
    final features = MediaQuery.displayFeaturesOf(context);
    final duration = OsmiumMotion.durationOr(context, OsmiumMotion.quick);
    return LayoutBuilder(
      builder: (context, area) {
        final safeWidth = area.maxWidth - pad.horizontal;
        final safeHeight = area.maxHeight - pad.vertical;
        final size = math.min(_extent, math.min(safeWidth, safeHeight));
        if (size <= 0) return const SizedBox.shrink();
        final insetX = math.min(_margin, (safeWidth - size) / 2);
        final insetY = math.min(_margin, (safeHeight - size) / 2);
        final travel = Size(
          safeWidth - size - 2 * insetX,
          safeHeight - size - 2 * insetY,
        );
        final left = pad.left + insetX + _position.dx * travel.width;
        final top = pad.top + insetY + _position.dy * travel.height;
        final center = Offset(left + size / 2, top + size / 2);
        final edge = center.dx < area.maxWidth / 2 ? 0.0 : area.maxWidth;
        final minY = pad.top + insetY + size / 2;
        final y = _edgeY(
          features,
          Offset(edge, center.dy),
          size / 2,
          minY,
          minY + travel.height,
        );
        final distance = Offset(edge, y) - center;
        return ClipRect(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedPositioned(
                duration: pressed || !_touched ? Duration.zero : duration,
                curve: Curves.easeOutCubic,
                left: left,
                top: top,
                width: size,
                height: size,
                child: AnimatedBuilder(
                  animation: _idle,
                  builder: (context, icon) {
                    final progress = _slide.transform(_idle.value);
                    final shift = distance * progress;
                    // Leave a little more touch area than the visible half.
                    final extra = distance.dx.sign * insetX * progress;
                    return Transform.translate(
                      offset: shift - Offset(extra, 0),
                      child: Semantics(
                        button: true,
                        label: MaterialLocalizations.of(context)
                            .showMenuTooltip,
                        onTap: widget.onOpen,
                        child: Listener(
                          key: widget.buttonKey,
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (event) =>
                              _start(event, shift, travel),
                          onPointerMove: (event) => _move(event, travel),
                          onPointerUp: (event) => _finish(event, travel),
                          onPointerCancel: (event) => _finish(event, travel),
                          child: Transform.translate(
                            offset: Offset(extra, 0),
                            transformHitTests: false,
                            child: Opacity(
                              opacity: pressed
                                  ? 1
                                  : 1 -
                                        (1 - _idleOpacity) *
                                            _fade.transform(_idle.value),
                              child: icon,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                  child: RepaintBoundary(
                    child: Center(
                      child: AnimatedContainer(
                        duration: duration,
                        width: pressed ? 46 : 42,
                        height: pressed ? 46 : 42,
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFF3F6FE),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x40000000),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Image.asset(
                          'assets/images/osmium_logo.png',
                          fit: BoxFit.contain,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
