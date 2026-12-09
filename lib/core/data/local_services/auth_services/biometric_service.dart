import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:wallet_app/core/utils/secure_storage_provider.dart';
import 'package:wallet_app/core/services/error_reporter.dart';

class BiometricService {
  static final BiometricService _instance = BiometricService._internal();
  factory BiometricService() => _instance;
  BiometricService._internal();

  final LocalAuthentication _localAuth = LocalAuthentication();
  static const _storage = SecureStorageProvider.instance;

  // Storage keys
  static const String _biometricEnabledKey = 'biometric_enabled';
  // Legacy minute-based value; migrated to [_autoLockSecondsKey] on read.
  static const String _legacyAutoLockMinutesKey = 'auto_lock_time';
  static const String _autoLockSecondsKey = 'auto_lock_seconds';
  // No longer written; still cleared so old installs don't keep it around.
  static const String _lastActiveTimeKey = 'last_active_time';

  static const int defaultAutoLockSeconds = 30;

  /// Check if biometric authentication is available on device
  /// A fingerprint or face is actually enrolled. canCheckBiometrics alone
  /// is true for the sensor even with nothing enrolled (a phone with only a
  /// passcode), and turning biometric unlock on then hit the system's
  /// "biometric required" dialog.
  Future<bool> isBiometricAvailable() async {
    try {
      final bool isAvailable = await _localAuth.canCheckBiometrics;
      final bool isDeviceSupported = await _localAuth.isDeviceSupported();
      if (!isAvailable || !isDeviceSupported) return false;
      return (await _localAuth.getAvailableBiometrics()).isNotEmpty;
    } catch (e) {
      debugPrint('Error checking biometric availability: $e');
      return false;
    }
  }

  /// Get available biometric types
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _localAuth.getAvailableBiometrics();
    } catch (e) {
      debugPrint('Error getting biometrics: $e');
      return [];
    }
  }

  /// Check if biometric is enabled in app settings
  Future<bool> isBiometricEnabled() async {
    try {
      final String? enabled = await _storage.read(key: _biometricEnabledKey);
      return enabled == 'true';
    } catch (e) {
      return false;
    }
  }

  /// Enable or disable biometric authentication
  Future<void> setBiometricEnabled(bool enabled) async {
    try {
      await _storage.write(
          key: _biometricEnabledKey, value: enabled.toString());
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'setBiometricEnabled');
      throw Exception('biometricSettingsSaveError'.tr());
    }
  }

  /// Authenticate using biometric
  Future<bool> authenticateWithBiometric({
    String? localizedReason,
    bool useErrorDialogs = true,
    bool stickyAuth = true,
  }) async {
    try {
      // Check if biometric is available
      final bool isAvailable = await isBiometricAvailable();
      if (!isAvailable) {
        throw BiometricException('biometricNotSupported'.tr());
      }

      // Check if biometric is enabled
      final bool isEnabled = await isBiometricEnabled();
      if (!isEnabled) {
        throw BiometricException('biometricNotEnabled'.tr());
      }

      // Perform authentication
      final bool didAuthenticate = await _localAuth.authenticate(
        localizedReason: localizedReason ?? 'biometricAuthenticateReason'.tr(),
        authMessages: _authMessages(),
        options: AuthenticationOptions(
          useErrorDialogs: useErrorDialogs,
          stickyAuth: stickyAuth,
          biometricOnly: true, // Only use biometric authentication
          sensitiveTransaction:
              false, // Don't require device credential fallback
        ),
      );

      return didAuthenticate;
    } on PlatformException catch (e, st) {
      throw BiometricException(_handlePlatformException(e, st));
    } on BiometricException {
      // Already user-facing (not supported / not enabled); don't re-wrap.
      rethrow;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'biometricAuth');
      throw BiometricException('biometricAuthError'.tr());
    }
  }

  /// Whether the phone has a screen lock (passcode, pattern, PIN) or
  /// biometrics the system can check: what PIN recovery relies on.
  Future<bool> isDeviceLockAvailable() async {
    try {
      return await _localAuth.isDeviceSupported();
    } catch (e) {
      debugPrint('Error checking device lock: $e');
      return false;
    }
  }

  /// PIN recovery: the phone's own screen lock proves ownership — its
  /// passcode / pattern / PIN or fingerprint / face, whichever the system
  /// offers (banking-app style). Ignores the app's biometric toggle: the
  /// user forgot their PIN, the phone's lock is the fallback.
  Future<bool> authenticateForRecovery({String? localizedReason}) async {
    try {
      if (!await isDeviceLockAvailable()) {
        throw BiometricException('cwForgotNoLock'.tr());
      }
      final bool didAuthenticate = await _localAuth.authenticate(
        localizedReason: localizedReason ?? 'biometricAuthenticateReason'.tr(),
        authMessages: _authMessages(),
        options: const AuthenticationOptions(
          useErrorDialogs: true,
          stickyAuth: true,
          biometricOnly: false,
          sensitiveTransaction: false,
        ),
      );
      return didAuthenticate;
    } on PlatformException catch (e, st) {
      throw BiometricException(_handlePlatformException(e, st));
    } on BiometricException {
      // Already user-facing (not supported / not enabled); don't re-wrap.
      rethrow;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'biometricAuth');
      throw BiometricException('biometricAuthError'.tr());
    }
  }

  /// Persist the auto-lock delay. Must be one of [AutoLockTime.options].
  Future<void> setAutoLockSeconds(int seconds) async {
    try {
      await _storage.write(key: _autoLockSecondsKey, value: '$seconds');
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'setAutoLockSeconds');
      throw Exception('autoLockTimeSaveError'.tr());
    }
  }

  /// Auto-lock delay in seconds (0 = immediately). Migrates the old
  /// minute-based value the first time it is read.
  Future<int> getAutoLockSeconds() async {
    try {
      final stored = int.tryParse(
        await _storage.read(key: _autoLockSecondsKey) ?? '',
      );
      if (stored != null) return AutoLockTime.normalize(stored);

      final legacyMinutes = int.tryParse(
        await _storage.read(key: _legacyAutoLockMinutesKey) ?? '',
      );
      if (legacyMinutes == null) return defaultAutoLockSeconds;
      final migrated = AutoLockTime.normalize(legacyMinutes * 60);
      await _storage.write(key: _autoLockSecondsKey, value: '$migrated');
      await _storage.delete(key: _legacyAutoLockMinutesKey);
      return migrated;
    } catch (e) {
      return defaultAutoLockSeconds;
    }
  }

  /// Get biometric type display name
  String getBiometricTypeDisplayName(List<BiometricType> types) {
    if (types.contains(BiometricType.face)) {
      return 'faceRecognition'.tr();
    } else if (types.contains(BiometricType.fingerprint)) {
      return 'fingerprint'.tr();
    } else if (types.contains(BiometricType.iris)) {
      return 'irisRecognition'.tr();
    } else if (types.contains(BiometricType.strong)) {
      return 'strongBiometric'.tr();
    } else if (types.contains(BiometricType.weak)) {
      return 'biometric'.tr();
    } else {
      return 'biometricAuthentication'.tr();
    }
  }

  /// Handle platform exception and return user-friendly message
  String _handlePlatformException(PlatformException e, StackTrace stack) {
    switch (e.code) {
      case 'NotAvailable':
        return 'biometricNotAvailable'.tr();
      case 'NotEnrolled':
        return 'biometricNotEnrolled'.tr();
      case 'LockedOut':
        return 'biometricLockedOut'.tr();
      case 'PermanentlyLockedOut':
        return 'biometricPermanentlyLockedOut'.tr();
      case 'UserCancel':
        return 'biometricUserCancel'.tr();
      case 'UserFallback':
        return 'biometricUserFallback'.tr();
      case 'SystemCancel':
        return 'biometricSystemCancel'.tr();
      case 'InvalidContext':
        return 'biometricInvalidContext'.tr();
      case 'NotSupported':
        return 'biometricOperationNotSupported'.tr();
      default:
        // Platform messages are raw, untranslated and may be technical;
        // keep them in Crashlytics, show the user a translated sentence.
        ErrorReporter.report(e, stack, reason: 'biometric:${e.code}');
        return 'biometricUnknownError'.tr();
    }
  }

  /// Clear all biometric settings
  Future<void> clearBiometricSettings() async {
    try {
      await _storage.delete(key: _biometricEnabledKey);
      await _storage.delete(key: _legacyAutoLockMinutesKey);
      await _storage.delete(key: _autoLockSecondsKey);
      await _storage.delete(key: _lastActiveTimeKey);
    } catch (e) {
      // Silent fail
    }
  }
}

/// Custom exception for biometric operations
class BiometricException implements Exception {
  final String message;
  BiometricException(this.message);

  @override
  String toString() => 'BiometricException: $message';
}

/// Auto-lock delay options shown in Settings › Security.
class AutoLockTime {
  static const List<int> options = [0, 30, 60, 300, 900]; // seconds

  /// Snaps any stored value to the closest option that is not longer than
  /// it, so a migrated "2 minutes" becomes "1 minute" rather than "5".
  static int normalize(int seconds) {
    var result = options.first;
    for (final option in options) {
      if (option <= seconds) result = option;
    }
    return result;
  }

  static String label(int seconds) {
    if (seconds <= 0) return 'autoLockImmediately'.tr();
    if (seconds < 60) return 'autoLockAfterSeconds'.tr(args: ['$seconds']);
    final minutes = seconds ~/ 60;
    if (minutes == 1) return 'autoLockAfterOneMinute'.tr();
    return 'autoLockAfterMinutes'.tr(args: ['$minutes']);
  }
}

/// Android's biometric sheet in the app's language. Without these
/// local_auth shows its English defaults ("Authentication required",
/// "Verify identity", "Cancel") whatever the app's language.
List<AuthMessages> _authMessages() => [
      AndroidAuthMessages(
        signInTitle: 'biometricAuthentication'.tr(),
        biometricHint: 'CardWallet',
        cancelButton: 'cancel'.tr(),
      ),
    ];
