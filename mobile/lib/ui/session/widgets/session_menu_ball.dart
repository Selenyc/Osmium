import 'dart:async';
import 'dart:math' as math;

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
    required this.landscape,
    required this.onOpen,
  });

  final Key buttonKey;
  final bool landscape;
  final VoidCallback onOpen;

  @override
  State<SessionMenuBall> createState() => _SessionMenuBallState();
}

class _SessionMenuBallState extends State<SessionMenuBall> {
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
  bool _dragging = false;
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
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

  void _start(PointerDownEvent event) {
    if (_down != null || event.buttons != kPrimaryButton) return;
    _touched = true;
    _origin = _position;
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
        _position = _origin;
      } else if (moved) {
        _position = _translated(delta, travel);
        final x = _position.dx;
        if (travel.width > 0 &&
            math.min(x, 1 - x) * travel.width <= _snapDistance) {
          _position = Offset(x < 0.5 ? 0 : 1, _position.dy);
        }
      }
    });
    if (event is PointerCancelEvent) return;
    if (moved) {
      unawaited(_save(_key, _position));
    } else {
      widget.onOpen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _down != null;
    final duration = OsmiumMotion.durationOr(context, OsmiumMotion.quick);
    return LayoutBuilder(
      builder: (context, area) {
        final size = math.min(_extent, math.min(area.maxWidth, area.maxHeight));
        final travel = Size(area.maxWidth - size, area.maxHeight - size);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedPositioned(
              duration: pressed || !_touched ? Duration.zero : duration,
              curve: Curves.easeOutCubic,
              left: _position.dx * travel.width,
              top: _position.dy * travel.height,
              width: size,
              height: size,
              child: Semantics(
                button: true,
                label: MaterialLocalizations.of(context).showMenuTooltip,
                onTap: widget.onOpen,
                child: Listener(
                  key: widget.buttonKey,
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _start,
                  onPointerMove: (event) => _move(event, travel),
                  onPointerUp: (event) => _finish(event, travel),
                  onPointerCancel: (event) => _finish(event, travel),
                  child: RepaintBoundary(
                    child: Center(
                      child: AnimatedContainer(
                        duration: duration,
                        width: pressed ? 46 : 42,
                        height: pressed ? 46 : 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: pressed
                              ? const Color(0xE323303D)
                              : const Color(0xAD101824),
                          border: Border.all(
                            color: pressed
                                ? const Color(0xBFFFFFFF)
                                : const Color(0x61FFFFFF),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x40000000),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.widgets_rounded,
                          color: Color(0xF5FFFFFF),
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
