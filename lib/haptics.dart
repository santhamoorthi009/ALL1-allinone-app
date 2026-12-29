import 'package:flutter/services.dart';

/// Centralized tactile haptic feedback for consistent app-wide feel.
class Haptics {
  const Haptics._();

  /// Light tactile tap (buttons, digits, chips, cards).
  static void tap() => HapticFeedback.lightImpact();

  /// Crisp selection tick (tabs, toggles, sliders, mode switches).
  static void tick() => HapticFeedback.selectionClick();

  /// Medium confirmation pulse (=, RUN, Scan, Export, Save).
  static void confirm() => HapticFeedback.mediumImpact();

  /// Heavy pulse for destructive/reset actions (C / Clear / Delete).
  static void clear() => HapticFeedback.heavyImpact();

  /// Distinct feedback for errors/invalid input.
  static void error() => HapticFeedback.vibrate();
}
