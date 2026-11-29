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
  /// card was saved meanwhile. [step]: `type_pick`, `scan` or `form`.
  static void closed({
    required DateTime openedAt,
    required String cardType,
    required String step,
  }) {
    if (addedSince(openedAt)) return;
    unawaited(AnalyticsService.instance
        .logAddCardAbandoned(cardType: cardType, step: step));
  }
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
