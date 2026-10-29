import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Opt-in feedback for accepted actions, rather than pointer/scroll events.
class AppHaptics extends ChangeNotifier {
  AppHaptics._();

  static final AppHaptics instance = AppHaptics._();
  static const _preferenceKey = 'haptic_feedback_enabled';
  static const _minimumInterval = Duration(milliseconds: 80);

  bool _enabled = false;
  DateTime? _lastFeedback;

  bool get enabled => _enabled;

  Future<void> initialize() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      _enabled = preferences.getBool(_preferenceKey) ?? false;
    } catch (_) {
      _enabled = false;
    }
    _lastFeedback = null;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    // Sample only when enabling; disabling must be silent.
    if (value) _lastFeedback = null;
    final sample = value ? lightImpact() : Future<void>.value();
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_preferenceKey, value);
    } catch (_) {
      // A missing preference backend must never interrupt the user's action.
    }
    await sample;
  }

  static Future<void> lightImpact() =>
      instance._perform(HapticFeedback.lightImpact);

  static Future<void> selectionClick() =>
      instance._perform(HapticFeedback.selectionClick);

  Future<void> _perform(Future<void> Function() feedback) async {
    if (!_enabled || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    final now = DateTime.now();
    final lastFeedback = _lastFeedback;
    if (lastFeedback != null &&
        now.difference(lastFeedback) < _minimumInterval) {
      return;
    }
    _lastFeedback = now;
    try {
      await feedback();
    } catch (_) {
      // Devices without a motor or platform implementation remain usable.
    }
  }
}
