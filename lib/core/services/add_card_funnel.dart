import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:wallet_app/core/services/analytics_service.dart';
import 'package:wallet_app/core/services/card_reminder_service.dart';

/// How an add-card attempt is going, for `add_card_started` /
/// `add_card_abandoned`: each entry point says it started, every save says a
/// card was added, and a screen that closes without one since it opened
/// reports where it was left.
class AddCardFunnel {
  AddCardFunnel._();

  static DateTime? _lastAddedAt;
  static DateTime Function() _clock = DateTime.now;

  @visibleForTesting
  static void debugReset({DateTime Function()? clock}) {
    _lastAddedAt = null;
    _clock = clock ?? DateTime.now;
  }

  static DateTime now() => _clock();

  /// [method]: `catalog`, `scan` or `manual`.
  static void started({required String cardType, required String method}) {
    unawaited(AnalyticsService.instance
        .logAddCardStarted(cardType: cardType, method: method));
  }

  /// A new card was saved (called by each add flow's save).
  static void added() {
    _lastAddedAt = _clock();
    unawaited(FirstCardReminder.cancel());
  }

  /// True when a card was saved at or after [since].
  static bool addedSince(DateTime since) {
    final at = _lastAddedAt;
    return at != null && !at.isBefore(since);
  }

  /// A screen opened at [openedAt] is closing: reports it abandoned unless a
  /// card was saved meanwhile. [step]: `type_pick`, `scan` or `form`;
  /// [reason]: where it stood ([AbandonReason]).
  static void closed({
    required DateTime openedAt,
    required String cardType,
    required String step,
    required String reason,
  }) {
    if (addedSince(openedAt)) return;
    unawaited(AnalyticsService.instance.logAddCardAbandoned(
        cardType: cardType, step: step, reason: reason));
  }
}

/// Where an add-card screen stood when it closed without a card, for
/// `add_card_abandoned`'s `reason`.
class AbandonReason {
  AbandonReason._();

  /// A form with nothing typed in.
  static const empty = 'empty';

  /// A form the save button was waiting on: the first required field that
  /// is missing or incomplete (`missing_number`, `missing_name`…).
  static String missing(String field) => 'missing_$field';

  /// A complete form, never saved.
  static const notSaved = 'not_saved';

  /// Save was tapped and stopped by the free plan's limit.
  static const limit = 'limit';

  /// Save was tapped and a soft check (card number, expiry, IBAN) was
  /// answered "go back".
  static const warningDeclined = 'warning_declined';

  /// Save was tapped; the barcode doesn't fit its format and wasn't changed.
  static const invalidBarcode = 'invalid_barcode';

  /// Save was tapped and failed with an error.
  static const saveError = 'save_error';

  /// The scanner: the "can't read it" help had come up.
  static const noRead = 'no_read';

  /// The scanner: no camera permission, or no camera.
  static const cameraDenied = 'camera_denied';
  static const cameraUnavailable = 'camera_unavailable';

  /// Closed before anything else happened (scanner, "what are you adding").
  static const closed = 'closed';
}

/// One local notification, 24 hours after onboarding, for people who left
/// it without a card: "Add your first card in 10 seconds". Sent once per
/// install, only with the notification permission already granted, and
/// cancelled as soon as any card is added.
class FirstCardReminder {
  FirstCardReminder._();

  static const String _boxName = 'app_state';
  static const String _kScheduled = 'first_card_reminder_scheduled';
  static const Duration delay = Duration(hours: 24);

  static Future<Box<dynamic>> _box() async {
    if (Hive.isBoxOpen(_boxName)) return Hive.box<dynamic>(_boxName);
    return Hive.openBox<dynamic>(_boxName);
  }

  /// Tests: replaces the platform scheduling. Returns whether it scheduled.
  @visibleForTesting
  static Future<bool> Function(DateTime at)? debugSchedule;
  @visibleForTesting
  static Future<void> Function()? debugCancel;

  /// Schedules the reminder if it never was. False when it was already
  /// used or the notification permission isn't granted.
  static Future<bool> scheduleOnce() async {
    try {
      final box = await _box();
      if (box.get(_kScheduled) == true) return false;
      final at = AddCardFunnel.now().add(delay);
      final hook = debugSchedule;
      final scheduled = hook != null
          ? await hook(at)
          : await CardReminderService().scheduleFirstCardReminder(
              at: at,
              title: 'cwFirstCardNotifTitle'.tr(),
              body: 'cwFirstCardNotifBody'.tr(),
            );
      if (!scheduled) return false;
      await box.put(_kScheduled, true);
      unawaited(AnalyticsService.instance.logFirstCardReminderSent());
      return true;
    } catch (e) {
      debugPrint('FirstCardReminder.scheduleOnce: $e');
      return false;
    }
  }

  static Future<void> cancel() async {
    try {
      final hook = debugCancel;
      if (hook != null) return hook();
      await CardReminderService().cancelFirstCardReminder();
    } catch (_) {
      // No plugin (tests) or nothing scheduled.
    }
  }
}
