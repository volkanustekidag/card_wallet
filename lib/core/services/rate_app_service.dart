import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wallet_app/core/services/analytics_service.dart';
import 'package:wallet_app/core/services/app_lock_service.dart';
import 'package:wallet_app/core/services/review_policy.dart';
import 'package:wallet_app/core/utils/session_prompt_gate.dart';
import 'package:wallet_app/feature/onboarding/onboarding_page.dart';

/// Asks for a rating with the system's review sheet at the moment the app
/// has just worked (see [ReviewPolicy] for when), and routes the manual
/// "Rate App" tap in Settings to the store.
///
/// Never on launch or resume: the app is often opened at the till, and a
/// dialog over the barcode is the worst moment there is.
class RateAppService {
  RateAppService._();
  static final RateAppService instance = RateAppService._();

  static const String _boxName = 'rate_app_box';
  static const String _kFirstLaunch = 'first_launch_ms';
  static const String _kLastPromptAt = 'last_prompt_ms';
  static const String _kCheckoutShows = 'checkout_shows';
  static const String _kPrompts = 'prompt_count';
  static const String _kUsesAtLastPrompt = 'uses_at_last_prompt';
  static const String _kRatedInSettings = 'rated_in_settings';

  static const String _appStoreId = '6755343533';
  static const String _androidPackageName = 'com.volkan.wallet_app';

  /// A checkout counts once the barcode was up this long (a scan, not a peek).
  static const Duration minCheckoutShown = Duration(seconds: 3);

  /// Lets the card's close animation finish and the user settle before the
  /// system sheet appears.
  static const Duration afterCloseDelay = Duration(milliseconds: 1500);

  final InAppReview _review = InAppReview.instance;
  Box? _box;

  bool _paywallOpen = false;
  DateTime? _paywallClosedAt;

  /// The paywall's own lifecycle: no rating ask while it is up or within
  /// [ReviewPolicy.paywallQuiet] of it closing.
  void paywallOpened() => _paywallOpen = true;
  void paywallClosed() {
    _paywallOpen = false;
    _paywallClosedAt = DateTime.now();
  }

  Future<void> init() async {
    _box = await Hive.openBox(_boxName);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!_box!.containsKey(_kFirstLaunch)) {
      await _box!.put(_kFirstLaunch, now);
    }
    final firstLaunchMs = _box!.get(_kFirstLaunch, defaultValue: now) as int;
    final daysSinceInstall = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(firstLaunchMs))
        .inDays;
    unawaited(
      AnalyticsService.instance.setDaysSinceInstall(daysSinceInstall),
    );
  }

  /// A loyalty card's checkout was just closed after [shownFor] on screen.
  /// Counts real checkouts and asks when [ReviewPolicy] says so.
  Future<void> onCheckoutClosed(Duration shownFor) async {
    final box = _box;
    if (box == null || shownFor < minCheckoutShown) return;
    final checkouts = (box.get(_kCheckoutShows, defaultValue: 0) as int) + 1;
    await box.put(_kCheckoutShows, checkouts);
    if (!await _allowed(checkouts)) return;
    await Future<void>.delayed(afterCloseDelay);
    await _attemptReview(trigger: 'checkout', uses: checkouts);
  }

  /// A card was just saved and it is the third: asked under the same rules
  /// (a checkout count of three is still required). True when it asked.
  Future<bool> requestAfterMilestone({required String milestone}) async {
    final box = _box;
    if (box == null) return false;
    final checkouts = box.get(_kCheckoutShows, defaultValue: 0) as int;
    if (!await _allowed(checkouts)) return false;
    await Future<void>.delayed(afterCloseDelay);
    return _attemptReview(trigger: milestone, uses: checkouts);
  }

  /// Settings' "Rate App": straight to the store, and no automatic ask
  /// ever again.
  Future<void> rateFromSettings() async {
    await _box?.put(_kRatedInSettings, true);
    await openStoreListing();
  }

  int _prompts(Box box) {
    final stored = box.get(_kPrompts) as int?;
    if (stored != null) return stored;
    // Before the count was kept, one ask was remembered by its time.
    return box.get(_kLastPromptAt) == null ? 0 : 1;
  }

  Future<bool> _allowed(int uses) async {
    final box = _box;
    if (box == null) return false;
    final firstLaunchMs = box.get(_kFirstLaunch) as int?;
    if (firstLaunchMs == null) return false;
    final lastMs = box.get(_kLastPromptAt) as int?;
    return ReviewPolicy.shouldAsk(
      now: DateTime.now(),
      installedAt: DateTime.fromMillisecondsSinceEpoch(firstLaunchMs),
      onboardingDone: !await OnboardingPage.shouldShow(),
      uses: uses,
      prompts: _prompts(box),
      lastPromptAt:
          lastMs == null ? null : DateTime.fromMillisecondsSinceEpoch(lastMs),
      usesAtLastPrompt: box.get(_kUsesAtLastPrompt, defaultValue: 0) as int,
      ratedFromSettings: box.get(_kRatedInSettings) == true,
      paywallOpen: _paywallOpen,
      paywallClosedAt: _paywallClosedAt,
    );
  }

  Future<bool> _attemptReview({
    required String trigger,
    required int uses,
  }) async {
    final box = _box;
    if (box == null) return false;
    // Another prompt (PIN nudge, widget tutorial) already ran this session,
    // or the paywall came up during the delay.
    if (SessionPromptGate.isUsed || !await _allowed(uses)) return false;

    try {
      if (!await _review.isAvailable()) return false;
      SessionPromptGate.markUsed();
      final n = _prompts(box) + 1;
      // Written before the prompt so a crash between requestReview() and
      // the next launch still counts as "we tried": better to under-ask.
      await box.putAll({
        _kLastPromptAt: DateTime.now().millisecondsSinceEpoch,
        _kPrompts: n,
        _kUsesAtLastPrompt: uses,
      });
      await _review.requestReview();
      // Only once the system sheet was really asked for.
      unawaited(
          AnalyticsService.instance.logReviewPrompt(n: n, trigger: trigger));
      return true;
    } catch (e, st) {
      debugPrint('RateAppService._attemptReview failed: $e\n$st');
      return false;
    }
  }

  /// Routes the user to the platform store (bypasses the OS quota that
  /// limits requestReview).
  Future<void> openStoreListing() async {
    try {
      await AppLockService.guard(() => _review.openStoreListing(appStoreId: _appStoreId));
      return;
    } catch (e) {
      debugPrint('RateAppService.openStoreListing fallback: $e');
    }

    final fallback = Platform.isIOS
        ? Uri.parse('https://apps.apple.com/app/id$_appStoreId')
        : Uri.parse(
            'https://play.google.com/store/apps/details?id=$_androidPackageName',
          );
    await AppLockService.guard(() => launchUrl(fallback, mode: LaunchMode.externalApplication));
  }
}
