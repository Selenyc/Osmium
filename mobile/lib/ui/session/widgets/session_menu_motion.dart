import 'package:flutter/widgets.dart';

import 'package:osmium_mobile/core/theme/osmium_motion.dart';

/// Time each incoming surface after the outgoing one. The controller value is
/// the painted position, so quick reversals resume there without a jump.
abstract final class SessionMenuMotion {
  static const ballIn = Duration(milliseconds: 140);
  static const ballOut = Duration(milliseconds: 85);
  static const railIn = Duration(milliseconds: 185);
  static const railOut = Duration(milliseconds: 115);
  static const panelIn = Duration(milliseconds: 245);
  static const panelOut = Duration(milliseconds: 150);
  static const pickerIn = Duration(milliseconds: 170);

  static void change(
    BuildContext context,
    AnimationController motion,
    bool visible, {
    Duration wait = panelOut,
    Duration enter = panelIn,
    Duration exit = panelOut,
  }) {
    final to = visible ? 1.0 : 0.0;
    if (OsmiumMotion.reduced(context) || motion.value == to) {
      // Setting the value also cancels a pending entrance on a rapid tap.
      motion.value = to;
      return;
    }
    if (!visible) {
      motion.animateBack(
        0,
        duration: exit * motion.value,
        curve: Curves.easeInQuad,
      );
      return;
    }
    final delay = motion.value == 0 ? wait : Duration.zero;
    final total = delay + enter * (1 - motion.value);
    if (total == Duration.zero) {
      motion.value = 1;
      return;
    }
    motion.animateTo(
      1,
      duration: total,
      curve: enter == Duration.zero
          ? const Threshold(1)
          : Interval(
              delay.inMicroseconds / total.inMicroseconds,
              1,
              curve: Curves.easeOutCubic,
            ),
    );
  }
}
