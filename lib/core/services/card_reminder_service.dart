import 'dart:io';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:get/get.dart' hide Trans;
import 'package:wallet_app/core/components/dialog/delete_dialog.dart';
import 'package:wallet_app/ui/cw_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:wallet_app/core/data/local_services/card_services/credi_card/credit_card_service.dart';
import 'package:wallet_app/core/domain/models/credit_card_model/credit_card.dart';
import 'package:wallet_app/core/utils/card_reminder_rules.dart';
import 'package:wallet_app/core/utils/locale_format.dart';
import 'package:wallet_app/core/services/app_lock_service.dart';
import 'package:wallet_app/core/services/error_reporter.dart';
import 'package:wallet_app/core/utils/credit_card_label.dart';

class CardReminderService {
  CardReminderService._internal();
  static final CardReminderService _instance = CardReminderService._internal();
  factory CardReminderService() => _instance;

  static const String _channelId = 'card_wallet_reminders';
  static const String _channelName = 'Card reminders';
  static const String _channelDescription =
      'Credit card expiry and payment date reminders';

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<CardReminderPayload> _payloadController =
      StreamController<CardReminderPayload>.broadcast();

  Future<void>? _initFuture;
  CardReminderPayload? _pendingPayload;

  /// Locale the notification texts are rendered in (e.g. `tr_TR`). Titles
  /// and bodies are baked into the scheduled notification, so they must be
  /// produced after translations load and again when the language changes.
  Locale? _locale;

  Stream<CardReminderPayload> get reminderPayloads => _payloadController.stream;

  /// Payload of the one "add your first card" reminder.
  static const String firstCardPayload = 'first-card';
  static const int _firstCardId = 0x46435244; // "FCRD"

  final StreamController<void> _firstCardOpened =
      StreamController<void>.broadcast();
  bool _firstCardOpenPending = false;

  /// The first-card reminder was tapped (while the app ran).
  Stream<void> get firstCardReminderTaps => _firstCardOpened.stream;

  /// True once if the app was opened from the first-card reminder.
  bool takeFirstCardReminderOpen() {
    final pending = _firstCardOpenPending;
    _firstCardOpenPending = false;
    return pending;
  }

  /// Schedules the one first-card reminder at [at]. Never asks for the
  /// notification permission: false (and nothing scheduled) without it.
  Future<bool> scheduleFirstCardReminder({
    required DateTime at,
    required String title,
    required String body,
  }) async {
    if (!await notificationsEnabled()) return false;
    await _schedule(
      id: _firstCardId,
      title: title,
      body: body,
      scheduledAt: at,
      payload: firstCardPayload,
    );
    return true;
  }

  Future<void> cancelFirstCardReminder() async {
    await init();
    await _notifications.cancel(_firstCardId);
  }

  CardReminderPayload? takePendingPayload() {
    final payload = _pendingPayload;
    _pendingPayload = null;
    return payload;
  }

  Future<void> init() {
    return _initFuture ??= _initializeOrReset();
  }

  /// Runs a reminder side effect without letting it fail the caller.
  ///
  /// Reminders always follow a write that has already succeeded (saving a
  /// card, restoring a backup). Propagating a notification error there made
  /// the UI report "could not save" for a card that was saved, and users
  /// retried into duplicates.
  static Future<void> guarded(
    String reason,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: reason);
    }
  }

  Future<void> _initializeOrReset() async {
    try {
      await _initialize();
    } catch (_) {
      // Don't cache the failure: the next call retries instead of every
      // reminder operation failing until the app restarts.
      _initFuture = null;
      rethrow;
    }
  }

  Future<void> scheduleForCard(
    CreditCard card, {
    bool promptForPermissions = true,
  }) async {
    await init();
    await cancelForCard(card);

    if (!_hasEnabledReminder(card)) {
      return;
    }

    final allowed =
        await _notificationsAllowed(promptForPermissions: promptForPermissions);
    if (!allowed) {
      return;
    }

    if (card.expiryReminderEnabled) {
      await _scheduleExpiryReminder(card);
    }

    if (card.paymentReminderEnabled && card.paymentDueDay != null) {
      await _schedulePaymentReminders(card);
    }
  }

  /// Re-renders and reschedules every reminder in [locale]. Call after the
  /// first frame (translations loaded) and after the user switches language.
  Future<void> rescheduleAll({required Locale locale}) async {
    _locale = locale;
    await guarded('rescheduleReminders', () async {
      final service = CreditCardService();
      await service.openBox();
      final cards = await service.getAllCreditCards();
      await scheduleAllCreditCardReminders(cards);
    });
  }

  String _formatDate(DateTime date) =>
      LocaleFormat.yearMonthDay(_locale).format(date);

  Future<void> scheduleAllCreditCardReminders(
    List<CreditCard> cards, {
    bool promptForPermissions = false,
  }) async {
    await init();

    if (!cards.any(_hasEnabledReminder)) {
      await cancelAllForCards(cards);
      return;
    }

    final allowed =
        await _notificationsAllowed(promptForPermissions: promptForPermissions);
    for (final card in cards) {
      await cancelForCard(card);
      if (!allowed || !_hasEnabledReminder(card)) {
        continue;
      }
      if (card.expiryReminderEnabled) {
        await _scheduleExpiryReminder(card);
      }
      if (card.paymentReminderEnabled && card.paymentDueDay != null) {
        await _schedulePaymentReminders(card);
      }
    }
  }

  Future<void> cancelForCard(CreditCard card) async {
    await init();
    await _notifications.cancel(_notificationId(card, 'expiry'));
    for (var slot = 0; slot < CardReminderRules.paymentScheduleSlots; slot++) {
      await _notifications.cancel(_notificationId(card, 'payment-$slot'));
    }
  }

  Future<void> cancelAllForCards(List<CreditCard> cards) async {
    await init();
    for (final card in cards) {
      await cancelForCard(card);
    }
  }

  Future<void> _initialize() async {
    await _configureLocalTimeZone();

    const androidSettings =
        AndroidInitializationSettings('ic_stat_card_wallet');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _notifications.initialize(
      settings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
    );

    final launchDetails =
        await _notifications.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      _rememberPayload(launchDetails?.notificationResponse?.payload);
    }
  }

  void _handleNotificationResponse(NotificationResponse response) {
    _rememberPayload(response.payload);
  }

  void _rememberPayload(String? rawPayload) {
    if (rawPayload == firstCardPayload) {
      _firstCardOpenPending = true;
      _firstCardOpened.add(null);
      return;
    }
    final payload = CardReminderPayload.tryParse(rawPayload);
    if (payload == null) return;
    _pendingPayload = payload;
    _payloadController.add(payload);
  }

  /// Lightweight, non-prompting status check used by UI banners and the
  /// settings screen. Returns true when notifications can actually fire,
  /// false when the OS would silently drop them.
  Future<bool> notificationsEnabled() async {
    await init();
    return _notificationsAllowed(promptForPermissions: false);
  }

  /// Asks the OS for notification permission (onboarding priming). True
  /// when reminders can fire afterwards. Wrapped so the system dialog
  /// doesn't trip the app lock.
  Future<bool> requestPermission() async {
    await init();
    return AppLockService.guard(
        () => _notificationsAllowed(promptForPermissions: true));
  }

  /// Opens the system app-settings screen so the user can flip the
  /// notification toggle. Returns true if the platform call succeeded.
  Future<bool> openNotificationSettings() async {
    return AppLockService.guard(() => openAppSettings());
  }

  /// Tests: the answer the OS would give (no platform plugin runs there).
  @visibleForTesting
  static bool? debugNotificationsAllowed;

  Future<bool> _notificationsAllowed({
    required bool promptForPermissions,
  }) async {
    final override = debugNotificationsAllowed;
    if (override != null) return override;
    if (kIsWeb) return false;

    if (Platform.isAndroid) {
      final androidPlugin =
          _notifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await androidPlugin?.areNotificationsEnabled();
      if (enabled == true) return true;
      if (!promptForPermissions) return false;

      final granted =
          await androidPlugin?.requestNotificationsPermission() ?? false;
      if (granted) return true;

      // On Android 13+, if the user has dismissed the OS prompt twice the
      // system silently denies subsequent requests. permission_handler exposes
      // the permanentlyDenied state so we can route the user to settings.
      final status = await Permission.notification.status;
      if (status.isPermanentlyDenied) {
        await _offerNotificationSettings();
      }
      return false;
    }

    if (Platform.isIOS) {
      final iosPlugin = _notifications.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final permissions = await iosPlugin?.checkPermissions();
      // isEnabled covers authorized + provisional on iOS.
      if (permissions?.isEnabled == true) return true;
      if (!promptForPermissions) return false;

      final granted = await iosPlugin?.requestPermissions(
            alert: true,
            sound: true,
            badge: true,
          ) ??
          false;
      if (granted) return true;

      // Once the user has answered the iOS prompt, a re-request is a no-op —
      // the only path forward is the system Settings app.
      final post = await iosPlugin?.checkPermissions();
      if (post != null && post.isEnabled != true) {
        await _offerNotificationSettings();
      }
      return false;
    }

    if (Platform.isMacOS) {
      final macPlugin = _notifications.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      final permissions = await macPlugin?.checkPermissions();
      if (permissions?.isEnabled == true) return true;
      if (!promptForPermissions) return false;
      return await macPlugin?.requestPermissions(
            alert: true,
            sound: true,
            badge: true,
          ) ??
          false;
    }

    return true;
  }

  Future<void> _offerNotificationSettings() async {
    if (Get.context == null) return;
    final shouldOpen = await showConfirmActionSheet(
      context: Get.context!,
      title: 'notificationPermissionRequired'.tr(),
      content: 'notificationPermissionSettingsMessage'.tr(),
      confirmText: 'openSettings'.tr(),
      cancelText: 'cancel'.tr(),
      destructive: false,
      glyph: CwIcons.bell,
    );
    if (shouldOpen == true) {
      await AppLockService.guard(() => openAppSettings());
    }
  }

  Future<void> _configureLocalTimeZone() async {
    if (kIsWeb || Platform.isLinux) {
      return;
    }

    tz_data.initializeTimeZones();
    if (Platform.isWindows) {
      return;
    }

    try {
      final timeZone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZone.identifier));
    } catch (error) {
      debugPrint('Unable to resolve local timezone: $error');
    }
  }

  Future<void> _scheduleExpiryReminder(CreditCard card) async {
    final expiryDate = CardReminderRules.parseExpiryDate(card.expirationDate);
    if (expiryDate == null) return;
    final reminderAt = CardReminderRules.expiryReminderDate(card);
    if (reminderAt == null) return;

    if (!reminderAt.isAfter(DateTime.now())) {
      return;
    }

    await _schedule(
      id: _notificationId(card, 'expiry'),
      title: 'cardExpiryReminderTitle'.tr(),
      body: 'cardExpiryReminderBody'.tr(
        namedArgs: {
          'card': _cardDisplayName(card),
          'date': _formatDate(expiryDate),
        },
      ),
      scheduledAt: reminderAt,
      payload: 'credit-card:${card.id}:expiry',
    );
  }

  Future<void> _schedulePaymentReminders(CreditCard card) async {
    final now = DateTime.now();
    final reminderDates =
        CardReminderRules.paymentReminderDates(card, now: now);
    for (var i = 0; i < reminderDates.length; i++) {
      final reminderAt = reminderDates[i];
      final dueDate = reminderAt.add(
        Duration(
          days: CardReminderRules.safeDaysBefore(
            card.paymentReminderDaysBefore,
          ),
        ),
      );
      await _schedule(
        id: _notificationId(card, 'payment-$i'),
        title: 'cardPaymentReminderTitle'.tr(),
        body: 'cardPaymentReminderBody'.tr(
          namedArgs: {
            'card': _cardDisplayName(card),
            'date': _formatDate(dueDate),
          },
        ),
        scheduledAt: reminderAt,
        payload: 'credit-card:${card.id}:payment',
      );
    }
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    required String payload,
  }) {
    return _notifications.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledAt, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          // Tints the status icon and header: the brand tangerine.
          color: Color(0xFFFF5A1F),
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      ),
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  bool _hasEnabledReminder(CreditCard card) {
    return card.expiryReminderEnabled ||
        (card.paymentReminderEnabled && card.paymentDueDay != null);
  }

  String _cardDisplayName(CreditCard card) {
    final bankName = card.bankName.trim();
    if (bankName.isNotEmpty) return bankName;

    final digits = card.creditCardNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) {
      return '${creditCardLabel(card)} •••• ${digits.substring(digits.length - 4)}';
    }
    return creditCardLabel(card);
  }

  int _notificationId(CreditCard card, String purpose) {
    var hash = 0x811c9dc5;
    final input = '${card.id}|${card.creditCardNumber}|$purpose';
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}

enum CardReminderKind { expiry, payment }

class CardReminderPayload {
  final String cardId;
  final CardReminderKind kind;

  const CardReminderPayload({
    required this.cardId,
    required this.kind,
  });

  static CardReminderPayload? tryParse(String? payload) {
    if (payload == null) return null;
    final parts = payload.split(':');
    if (parts.length != 3 || parts[0] != 'credit-card') return null;

    final kind = switch (parts[2]) {
      'expiry' => CardReminderKind.expiry,
      'payment' => CardReminderKind.payment,
      _ => null,
    };
    if (kind == null || parts[1].isEmpty) return null;

    return CardReminderPayload(cardId: parts[1], kind: kind);
  }
}
