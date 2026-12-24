import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:osmium_mobile/core/theme/osmium_motion.dart';
import 'package:osmium_mobile/core/theme/osmium_theme.dart';
import 'package:osmium_mobile/ui/session/widgets/session_menu_ball.dart';
import 'package:osmium_mobile/ui/session/widgets/session_menu_motion.dart';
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

/// The original edge dock overlays the video. Its backdrop handles taps before
/// the remote input layer sees them, including taps inside the safe margins.
class SessionRail extends StatefulWidget {
  static const double landscapeWidth = 76;
  static const double portraitHeight = 60;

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

  bool get showRail => visible && !folded;
  bool get showBall => visible && folded;

  @override
  State<SessionRail> createState() => _SessionRailState();
}

class _SessionRailState extends State<SessionRail>
    with TickerProviderStateMixin {
  late final _rail = AnimationController(
    vsync: this,
    value: widget.showRail ? 1 : 0,
  );
  late final _ball = AnimationController(
    vsync: this,
    value: widget.showBall ? 1 : 0,
  );

  @override
  void didUpdateWidget(covariant SessionRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showRail != oldWidget.showRail) {
      SessionMenuMotion.change(
        context,
        _rail,
        widget.showRail,
        wait: oldWidget.showBall
            ? SessionMenuMotion.ballOut
            : SessionMenuMotion.panelOut,
        enter: SessionMenuMotion.railIn,
        exit: SessionMenuMotion.railOut,
      );
    }
    if (widget.showBall != oldWidget.showBall) {
      SessionMenuMotion.change(
        context,
        _ball,
        widget.showBall,
        // A second outside tap can arrive before the dock starts returning.
        // In that case the previous panel is still on its way out.
        wait: _rail.value > 0
            ? SessionMenuMotion.railOut
            : SessionMenuMotion.panelOut,
        enter: SessionMenuMotion.ballIn,
        exit: SessionMenuMotion.ballOut,
      );
    }
  }

  @override
  void dispose() {
    _rail.dispose();
    _ball.dispose();
    super.dispose();
  }

  void _setFolded(bool value) {
    OsmiumHaptics.selection();
    widget.onFoldChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final landscape = screen.width > screen.height;
    final pad = MediaQuery.paddingOf(context);
    final expanded = widget.showRail;
    final extent = landscape
        ? SessionRail.landscapeWidth + pad.right
        : SessionRail.portraitHeight + pad.bottom;

    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: _ball,
          builder: (context, child) => Visibility(
            visible: _ball.value > 0,
            maintainState: true,
            child: IgnorePointer(
              ignoring: !widget.showBall,
              child: Opacity(opacity: _ball.value, child: child),
            ),
          ),
          child: Padding(
            padding: pad + const EdgeInsets.all(8),
            child: SessionMenuBall(
              key: ValueKey(landscape),
              buttonKey: SessionRail.expandButtonKey,
              landscape: landscape,
              onOpen: () => _setFolded(false),
            ),
          ),
        ),
        if (expanded)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => _setFolded(true),
          ),
        Positioned(
          top: landscape ? 0 : null,
          left: landscape ? null : 0,
          right: 0,
          bottom: 0,
          child: AnimatedBuilder(
            animation: _rail,
            builder: (context, child) {
              final t = _rail.value;
              if (t == 0) return const SizedBox.shrink();
              final offset = extent * (1 - t);
              return Transform.translate(
                offset: landscape ? Offset(offset, 0) : Offset(0, offset),
                child: AbsorbPointer(absorbing: !expanded, child: child),
              );
            },
            child: SessionRailSwipe(
              key: ValueKey(landscape),
              landscape: landscape,
              extent: extent,
              targets: expanded ? widget.displayTargets : null,
              onSwitch: widget.onSwitchDisplay,
              child: _DockedRailBody(
                isLandscape: landscape,
                screen: screen,
                pad: pad,
                actions: widget.actions,
                onAction: (action) {
                  OsmiumHaptics.selection();
                  action.onTap();
                },
                onFold: () => _setFolded(true),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DockedRailBody extends StatelessWidget {
  const _DockedRailBody({
    required this.isLandscape,
    required this.screen,
    required this.pad,
    required this.actions,
    required this.onAction,
    required this.onFold,
  });

  final bool isLandscape;
  final Size screen;
  final EdgeInsets pad;
  final List<SessionRailAction> actions;
  final ValueChanged<SessionRailAction> onAction;
  final VoidCallback onFold;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: SessionRail.railKey,
      width: isLandscape
          ? SessionRail.landscapeWidth + pad.right
          : screen.width,
      height: isLandscape
          ? screen.height
          : SessionRail.portraitHeight + pad.bottom,
      decoration: BoxDecoration(
        color: OsmiumColors.sessionGlassRailFill,
        border: isLandscape
            ? const Border(
                left: BorderSide(color: Color(0x18FFFFFF), width: 0.6),
              )
            : const Border(
                top: BorderSide(color: Color(0x18FFFFFF), width: 0.6),
              ),
      ),
      child: isLandscape ? _buildLandscape() : _buildPortrait(),
    );
  }

  Widget _buildLandscape() {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, pad.top + 8, pad.right, pad.bottom + 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  primary: false,
                  dragStartBehavior: DragStartBehavior.down,
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final action in actions)
                          _RailButton(
                            action: action,
                            landscape: true,
                            compact:
                                constraints.maxHeight < actions.length * 60,
                            onTap: () => onAction(action),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Center(
            child: _RailPressable(
              key: SessionRail.foldButtonKey,
              onTap: onFold,
              child: SizedBox(
                width: 20,
                height: 72,
                child: Icon(
                  Icons.keyboard_arrow_right_rounded,
                  size: 20,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortrait() {
    return Padding(
      padding: EdgeInsets.fromLTRB(pad.left + 4, 0, pad.right + 2, pad.bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final action in actions)
            Expanded(
              child: _RailButton(
                action: action,
                landscape: false,
                onTap: () => onAction(action),
              ),
            ),
          _RailPressable(
            key: SessionRail.foldButtonKey,
            onTap: onFold,
            child: SizedBox(
              width: 24,
              height: SessionRail.portraitHeight,
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 17,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.action,
    required this.landscape,
    required this.onTap,
    this.compact = false,
  });

  final SessionRailAction action;
  final bool landscape;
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
        padding: EdgeInsets.symmetric(
          horizontal: landscape ? 2 : 4,
          vertical: landscape ? 8 : 5,
        ),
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
                maxLines: landscape ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: OsmiumTheme.fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  height: 1.2,
                  color: action.active
                      ? OsmiumColors.accentOnGlass
                      : Colors.white.withValues(alpha: 0.80),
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
