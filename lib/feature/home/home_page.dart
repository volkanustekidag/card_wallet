import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart' hide Trans;
import 'package:wallet_app/core/controllers/auth_controller.dart';
import 'package:wallet_app/core/domain/models/credit_card_model/credit_card.dart';
import 'package:wallet_app/core/services/add_card_funnel.dart';
import 'package:wallet_app/core/services/analytics_service.dart';
import 'package:wallet_app/core/services/card_reminder_service.dart';
import 'package:wallet_app/core/utils/data_reset_notice.dart';
import 'package:wallet_app/feature/auth/pin_action_page.dart';
import 'package:wallet_app/feature/home/controller/home_controller.dart';
import 'package:wallet_app/feature/home/wallet_home.dart';
import 'package:wallet_app/feature/home/widgets/sheets/credit_card_reminder_sheet.dart';
import 'package:wallet_app/feature/home/widgets/sheets/data_reset_notice_dialog.dart';
import 'package:wallet_app/ui/components/cw_button.dart';
import 'package:wallet_app/ui/components/cw_misc.dart';
import 'package:wallet_app/ui/cw_icons.dart';
import 'package:wallet_app/ui/tokens.dart';
import 'package:wallet_app/core/router/getx_routes.dart';

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final HomeController _homeController;
  StreamSubscription<CardReminderPayload>? _reminderTapSub;
  StreamSubscription<void>? _firstCardTapSub;
  DateTime? _lastBackPressTime;
  bool _isReminderSheetOpen = false;

  @override
  void initState() {
    super.initState();
    _homeController = Get.find<HomeController>();
    _reminderTapSub = CardReminderService().reminderPayloads.listen(
          _openReminderPayload,
        );
    // The first-card reminder lands here, on the empty wallet's prompt.
    _firstCardTapSub = CardReminderService()
        .firstCardReminderTaps
        .listen((_) => _firstCardReminderOpened());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (CardReminderService().takeFirstCardReminderOpen()) {
        _firstCardReminderOpened();
      }
      unawaited(_cancelFirstCardReminderIfCards());
      final payload = CardReminderService().takePendingPayload();
      if (payload != null) {
        _openReminderPayload(payload);
      }
      _maybeShowRecoveryPinResetPrompt();
      unawaited(_showStartupPrompts());
    });
  }

  void _firstCardReminderOpened() {
    CardReminderService().takeFirstCardReminderOpen();
    unawaited(AnalyticsService.instance.logFirstCardReminderOpened());
  }

  /// Cards that came in without an add flow (an import, a restore) still
  /// make the first-card reminder pointless.
  Future<void> _cancelFirstCardReminderIfCards() async {
    await _homeController.ensureLoaded();
    if (_homeController.walletItems.isNotEmpty) {
      unawaited(FirstCardReminder.cancel());
    }
  }

  Future<void> _showStartupPrompts() async {
    await _maybeShowDataResetNotice();
  }

  /// Card boxes open in the background, so wait for the first load — a
  /// replaced box sets the flag while opening.
  Future<bool> _maybeShowDataResetNotice() async {
    await _homeController.ensureLoaded();
    if (!mounted) return false;
    if (!await DataResetNotice().consumePending() || !mounted) return false;
    await showDataResetNoticeDialog(context);
    return true;
  }

  void _maybeShowRecoveryPinResetPrompt() {
    if (!mounted) return;
    if (!Get.isRegistered<AuthController>()) return;
    final auth = Get.find<AuthController>();
    if (!auth.consumeRecoveryPrompt()) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('resetPinPrompt'.tr()),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'resetPinNow'.tr(),
            onPressed: () => Get.to<bool>(
              () => const PinActionPage(), routeName: AppRoutes.pinAction,
              arguments: PinAction.create,
            ),
          ),
        ),
      );
  }

  @override
  void dispose() {
    _reminderTapSub?.cancel();
    _firstCardTapSub?.cancel();
    super.dispose();
  }

  void _handlePopInvoked(bool didPop) {
    if (didPop) return;
    final now = DateTime.now();
    final last = _lastBackPressTime;
    if (last == null || now.difference(last) > const Duration(seconds: 2)) {
      _lastBackPressTime = now;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('pressBackAgainToExit'.tr()),
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }
    SystemNavigator.pop();
  }

  Future<void> _openReminderPayload(CardReminderPayload payload) async {
    if (!mounted || _isReminderSheetOpen) return;
    CardReminderService().takePendingPayload();

    await _homeController.ensureLoaded();

    var card = _findCreditCard(payload.cardId);
    if (card == null) {
      await _homeController.loadHomeContent();
      card = _findCreditCard(payload.cardId);
    }
    if (card == null || !mounted) return;

    _isReminderSheetOpen = true;
    try {
      await showCreditCardReminderSheet(
        context,
        card: card,
        kind: payload.kind,
      );
    } finally {
      _isReminderSheetOpen = false;
    }
  }

  CreditCard? _findCreditCard(String id) {
    for (final card in _homeController.creditCards) {
      if (card.id.toString() == id) {
        return card;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return CwPageStyle(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) => _handlePopInvoked(didPop),
        child: Scaffold(
          backgroundColor: CwColors.of(context).bg,
          body: Obx(() {
            if (_homeController.isInitialLoading.value &&
                _homeController.walletItems.isEmpty) {
              // Boxes open in a few ms; a blank frame beats a spinner flash.
              return const SizedBox.expand();
            }
            // Never show a failed load as an empty wallet.
            if (_homeController.loadError.value &&
                _homeController.walletItems.isEmpty) {
              return _CardsLoadError(
                retrying: _homeController.isLoading.value,
                onRetry: _homeController.retryLoad,
              );
            }
            return WalletHome(controller: _homeController);
          }),
        ),
      ),
    );
  }
}

class _CardsLoadError extends StatelessWidget {
  final bool retrying;
  final VoidCallback onRetry;

  const _CardsLoadError({required this.retrying, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: CwEmptyState(
          icon: CwIcons.warning,
          title: 'cardsLoadError'.tr(),
          action: CwButton(
            'tryAgain'.tr(),
            key: const Key('cardsLoadRetry'),
            expand: false,
            loading: retrying,
            onPressed: retrying ? null : onRetry,
          ),
        ),
      ),
    );
  }
}
