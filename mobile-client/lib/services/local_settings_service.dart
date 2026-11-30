import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalSettingsService {
  LocalSettingsService._();

  static final LocalSettingsService instance =
      LocalSettingsService._();

  final SharedPreferencesAsync _preferences =
      SharedPreferencesAsync();

  final Map<String, bool> _boolCache = <String, bool>{};
  final Map<String, int?> _intCache = <String, int?>{};

  static const String _cryAlertsKey =
      'cryAlertsEnabled';

  // Cry and environmental context belong to one notification preference.
  // Keep the old environment methods below for existing callers.
  static const String _connectionAlertsKey =
      'connectionAlertsEnabled';

  static const String _reminderAlertsKey =
      'reminderAlertsEnabled';

  static const String _reminderEnabledSinceKey =
      'reminderAlertsEnabledSince';

  Future<bool> _readBool(String key, {required bool defaultValue}) async {
    try {
      final value = await _preferences.getBool(key);
      if (value != null) {
        _boolCache[key] = value;
        return value;
      }
    } catch (error) {
      debugPrint('LocalSettingsService _readBool($key) async fallback: $error');
    }

    try {
      final legacy = await SharedPreferences.getInstance();
      final value = legacy.getBool(key);
      if (value != null) {
        _boolCache[key] = value;
        return value;
      }
    } catch (error) {
      debugPrint('LocalSettingsService _readBool($key) legacy fallback: $error');
    }

    return _boolCache[key] ?? defaultValue;
  }

  Future<void> _writeBool(String key, bool value) async {
    _boolCache[key] = value;
    try {
      await _preferences.setBool(key, value);
      return;
    } catch (error) {
      debugPrint('LocalSettingsService _writeBool($key) async fallback: $error');
    }

    try {
      final legacy = await SharedPreferences.getInstance();
      await legacy.setBool(key, value);
    } catch (error) {
      debugPrint('LocalSettingsService _writeBool($key) legacy fallback: $error');
    }
  }

  Future<int?> _readInt(String key) async {
    try {
      final value = await _preferences.getInt(key);
      if (value != null) {
        _intCache[key] = value;
        return value;
      }
    } catch (error) {
      debugPrint('LocalSettingsService _readInt($key) async fallback: $error');
    }

    try {
      final legacy = await SharedPreferences.getInstance();
      final value = legacy.getInt(key);
      if (value != null) {
        _intCache[key] = value;
        return value;
      }
    } catch (error) {
      debugPrint('LocalSettingsService _readInt($key) legacy fallback: $error');
    }

    return _intCache[key];
  }

  Future<void> _writeInt(String key, int value) async {
    _intCache[key] = value;
    try {
      await _preferences.setInt(key, value);
      return;
    } catch (error) {
      debugPrint('LocalSettingsService _writeInt($key) async fallback: $error');
    }

    try {
      final legacy = await SharedPreferences.getInstance();
      await legacy.setInt(key, value);
    } catch (error) {
      debugPrint('LocalSettingsService _writeInt($key) legacy fallback: $error');
    }
  }

  Future<void> _removeKey(String key) async {
    _boolCache.remove(key);
    _intCache.remove(key);
    try {
      await _preferences.remove(key);
    } catch (error) {
      debugPrint('LocalSettingsService _removeKey($key) async fallback: $error');
    }

    try {
      final legacy = await SharedPreferences.getInstance();
      await legacy.remove(key);
    } catch (error) {
      debugPrint('LocalSettingsService _removeKey($key) legacy fallback: $error');
    }
  }

  // Cry alerts are enabled by default so caregivers immediately receive
  // real-time alerts when monitoring starts; they can still be turned off
  // explicitly in Settings.
  Future<bool> getCryAlertsEnabled() async {
    return _readBool(_cryAlertsKey, defaultValue: true);
  }

  // Compatibility with any existing code that reads the old environment
  // preference. Environment readings are context for a cry event, not a
  // separate source of push notifications.
  Future<bool> getEnvironmentAlertsEnabled() async {
    return getCryAlertsEnabled();
  }

  Future<bool> getConnectionAlertsEnabled() async {
    return _readBool(_connectionAlertsKey, defaultValue: true);
  }

  // Enabled by default so caregivers immediately receive scheduled reminder
  // notifications; can still be disabled explicitly in Settings.
  Future<bool> getReminderAlertsEnabled() async {
    return _readBool(_reminderAlertsKey, defaultValue: true);
  }

  // Prevent alerts due while reminders were disabled from appearing as
  // newly-unread bell items after they are enabled again.
  Future<DateTime?> getReminderAlertsEnabledSince() async {
    final milliseconds = await _readInt(_reminderEnabledSinceKey);
    if (milliseconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }

  Future<void> setCryAlertsEnabled(
    bool value,
  ) async {
    await _writeBool(_cryAlertsKey, value);
  }

  // Compatibility wrapper: no separate environment notification switch.
  Future<void> setEnvironmentAlertsEnabled(
    bool value,
  ) async {
    await setCryAlertsEnabled(value);
  }

  Future<void> setConnectionAlertsEnabled(
    bool value,
  ) async {
    await _writeBool(_connectionAlertsKey, value);
  }

  Future<void> setReminderAlertsEnabled(
    bool value,
  ) async {
    final wasEnabled = await getReminderAlertsEnabled();
    if (value && !wasEnabled) {
      await _writeInt(
        _reminderEnabledSinceKey,
        DateTime.now().millisecondsSinceEpoch,
      );
    } else if (!value) {
      await _removeKey(_reminderEnabledSinceKey);
    }
    await _writeBool(_reminderAlertsKey, value);
  }
}
