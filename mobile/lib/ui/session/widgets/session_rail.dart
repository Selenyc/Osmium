import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:osmium_mobile/core/theme/osmium_motion.dart';
import 'package:osmium_mobile/core/theme/osmium_theme.dart';
import 'package:osmium_mobile/ui/session/widgets/session_menu_ball.dart';
import 'package:osmium_mobile/ui/session/widgets/session_rail_swipe.dart';

/// One button on the [SessionRail].
class SessionRailAction {
  const SessionRailAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool active;
}

/// Floating session controls. Only the visible controls participate in hit
/// testing; the rest of the viewport stays interactive.
class SessionRail extends StatelessWidget {
  // Reserved only by adjacent panels, never by the video or the keyboard.
  static const double landscapeWidth = 82;
  static const double portraitHeight = 74;
  static const double _margin = 8;

  static const Key railKey = ValueKey('session-rail');
  static const Key foldButtonKey = ValueKey('session-rail-fold');
  static const Key expandButtonKey = ValueKey('session-rail-expand');

  const SessionRail({
    super.key,
    required this.actions,
    required this.folded,
    required this.onFoldChanged,
    this.displayTargets,
    this.onSwitchDisplay,
    this.visible = true,
  });

  final List<SessionRailAction> actions;
  final bool folded;
  final ValueChanged<bool> onFoldChanged;
  final RailDisplayTargets? displayTargets;
  final RailDisplaySwitch? onSwitchDisplay;
  final bool visible;

  void _setFolded(bool value) {
    OsmiumHaptics.selection();
    onFoldChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final landscape = screen.width > screen.height;
    final pad = MediaQuery.paddingOf(context);
    final expanded = visible && !folded;
    final align = landscape ? Alignment.centerRight : Alignment.bottomCenter;
    final slide = landscape ? const Offset(1.2, 0) : const Offset(0, 1.2);
    final duration = OsmiumMotion.durationOr(context, OsmiumMotion.quick);

    return Padding(
      key: railKey,
      padding: pad + const EdgeInsets.all(_margin),
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Visibility(
            visible: visible && folded,
            maintainState: true,
            child: SessionMenuBall(
              key: ValueKey(landscape),
              buttonKey: expandButtonKey,
              landscape: landscape,
              onOpen: () => _setFolded(false),
            ),
          ),
          Align(
            alignment: align,
            child: IgnorePointer(
              ignoring: !expanded,
              child: AnimatedSwitcher(
                duration: duration,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: slide,
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: !expanded
                    ? null
                    : SessionRailSwipe(
                        key: ValueKey(landscape),
                        landscape: landscape,
                        extent: landscape ? landscapeWidth : portraitHeight,
                        targets: displayTargets,
                        onSwitch: onSwitchDisplay,
                        child: _RailSurface(
                          landscape: landscape,
                          actions: actions,
                          onFold: () => _setFolded(true),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RailSurface extends StatelessWidget {
  const _RailSurface({
    required this.landscape,
    required this.actions,
    required this.onFold,
  });

  final bool landscape;
  final List<SessionRailAction> actions;
  final VoidCallback onFold;

  @override
  Widget build(BuildContext context) {
    final axis = landscape ? Axis.vertical : Axis.horizontal;
    final cross =
        (landscape ? SessionRail.landscapeWidth : SessionRail.portraitHeight) -
        2 * SessionRail._margin;
    return LayoutBuilder(
      builder: (context, area) {
        final limit = landscape ? area.maxHeight : area.maxWidth;
        final closeExtent = math.min(limit, 48.0);
        final available = limit - closeExtent;
        final slot = (available / math.max(1, actions.length)).clamp(
          44.0,
          68.0,
        );
        final length = math.min(available, slot * actions.length) + closeExtent;
        final compact =
            slot < 57 || MediaQuery.textScalerOf(context).scale(11) > 15;
        return SizedBox(
          width: landscape ? cross : length,
          height: landscape ? length : cross,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: OsmiumColors.sessionGlassRailFill,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0x38FFFFFF)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Flex(
              direction: axis,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: SingleChildScrollView(
                      primary: false,
                      scrollDirection: axis,
                      dragStartBehavior: DragStartBehavior.down,
                      physics: const ClampingScrollPhysics(),
                      child: Flex(
                        direction: axis,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final action in actions)
                            SizedBox(
                              width: landscape ? cross : slot,
                              height: landscape ? slot : cross,
                              child: _RailButton(
                                action: action,
                                compact: compact,
                                onTap: () {
                                  OsmiumHaptics.selection();
                                  action.onTap();
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: MaterialLocalizations.of(context).closeButtonTooltip,
                  child: _RailPressable(
                    key: SessionRail.foldButtonKey,
                    onTap: onFold,
                    child: SizedBox(
                      width: landscape ? cross : closeExtent,
                      height: landscape ? closeExtent : cross,
                      child: Center(
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Color(0x24FFFFFF),
                            shape: BoxShape.circle,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.action,
    required this.onTap,
    this.compact = false,
  });

  final SessionRailAction action;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final fg = action.active
        ? OsmiumColors.accentOnGlass
        : Colors.white.withValues(alpha: 0.92);
    return _RailPressable(
      onTap: onTap,
      onLongPress: action.onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              action.icon,
              size: 23,
              color: fg,
              semanticLabel: compact ? action.label : null,
            ),
            if (!compact) ...[
              const SizedBox(height: 5),
              Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: OsmiumTheme.fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  height: 1.2,
                  color: action.active
                      ? OsmiumColors.accentOnGlass
                      : Colors.white.withValues(alpha: 0.93),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RailPressable extends StatefulWidget {
  const _RailPressable({
    super.key,
    required this.onTap,
    required this.child,
    this.onLongPress,
  });

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  State<_RailPressable> createState() => _RailPressableState();
}

class _RailPressableState extends State<_RailPressable> {
  PointerDownEvent? _press;

  void _release([PointerEvent? event]) {
    final press = _press;
    if (press == null || (event != null && event.pointer != press.pointer)) {
      return;
    }
    setState(() => _press = null);
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _press != null;
    final scale = pressed && !OsmiumMotion.reduced(context) ? 0.92 : 1.0;
    return Listener(
      onPointerDown: (event) {
        if (event.buttons == kPrimaryButton && _press == null) {
          setState(() => _press = event);
        }
      },
      onPointerMove: (event) {
        final start = _press;
        if (start != null &&
            event.pointer == start.pointer &&
            (event.position - start.position).distance > kTouchSlop) {
          _release();
        }
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapCancel: _release,
        onLongPress: widget.onLongPress,
        child: AnimatedContainer(
          duration: OsmiumMotion.durationOr(
            context,
            pressed ? const Duration(milliseconds: 75) : OsmiumMotion.quick,
          ),
          curve: Curves.easeOutCubic,
          transformAlignment: Alignment.center,
          transform: Matrix4.diagonal3Values(scale, scale, 1),
          decoration: BoxDecoration(
            color: pressed ? const Color(0x26FFFFFF) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
