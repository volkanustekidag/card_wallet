import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart' hide Trans;
import 'package:wallet_app/core/brands/brand_catalog.dart';
import 'package:wallet_app/core/data/local_services/card_services/credi_card/credit_card_service.dart';
import 'package:wallet_app/core/data/local_services/card_services/iban_card/iban_card_service.dart';
import 'package:wallet_app/core/data/local_services/card_services/loyalty_card/loyalty_card_service.dart';
import 'package:wallet_app/core/domain/models/credit_card_model/credit_card.dart';
import 'package:wallet_app/core/domain/models/iban_card_model/iban_card.dart';
import 'package:wallet_app/core/domain/models/loyalty_card_model/loyalty_card.dart';
import 'package:wallet_app/core/enums/card_limit_type.dart';
import 'package:wallet_app/core/router/getx_bindings.dart';
import 'package:wallet_app/core/services/add_card_funnel.dart';
import 'package:wallet_app/core/services/analytics_service.dart';
import 'package:wallet_app/core/utils/session_prompt_gate.dart';
import 'package:wallet_app/core/widgets/bank_logo.dart';
import 'package:wallet_app/feature/add_loyalty_card/add_loyalty_card_page.dart';
import 'package:wallet_app/feature/home/controller/home_controller.dart';
import 'package:wallet_app/feature/home/widgets/sections/add_card_navigator.dart';
import 'package:wallet_app/feature/home/widgets/sections/wallet_item.dart';
import 'package:wallet_app/feature/loyalty_card/widgets/barcode_renderer.dart';
import 'package:wallet_app/feature/scanner/add_flows.dart';
import 'package:wallet_app/feature/scanner/brand_picker_sheet.dart';
import 'package:wallet_app/feature/scanner/scan_analyzer.dart';
import 'package:wallet_app/ui/card/wallet_card_faces.dart';
import 'package:wallet_app/ui/components/cw_button.dart';
import 'package:wallet_app/ui/cw_icons.dart';
import 'package:wallet_app/ui/tokens.dart';
import 'package:wallet_app/ui/typography.dart';
import 'package:wallet_app/core/router/getx_routes.dart';

/// How many of the country's best-known brands the first-card panel shows.
const int kFirstCardBrands = 8;

/// The first card in about ten seconds, the same on the onboarding's last
/// step and on the empty wallet: the country's best-known brands (one tap,
/// then the camera for its barcode), a big "Scan the barcode", and "Type it
/// in". A card added from here gets a short "ready" moment.
class FirstCardPanel extends StatefulWidget {
  /// `onboarding` or `empty_state`, for `first_card_prompt_shown`.
  final String source;

  /// What the scanner starts in (the onboarding's "what do you carry").
  final ScanMode scanMode;

  /// After a card was added and its ready moment closed.
  final VoidCallback? onAdded;

  const FirstCardPanel({
    super.key,
    required this.source,
    this.scanMode = ScanMode.barcode,
    this.onAdded,
  });

  @override
  State<FirstCardPanel> createState() => _FirstCardPanelState();
}

class _FirstCardPanelState extends State<FirstCardPanel> {
  static final Set<String> _shownThisSession = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The empty wallet rebuilds often; count it once a session.
    if (_shownThisSession.add(widget.source)) {
      unawaited(
          AnalyticsService.instance.logFirstCardPromptShown(widget.source));
    }
    if (!BrandCatalog.instance.isLoaded) {
      BrandCatalog.instance.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _run(Future<void> Function() flow) async {
    if (_busy) return;
    _busy = true;
    try {
      final added = await runFirstCardFlow(context, flow);
      if (added) widget.onAdded?.call();
    } finally {
      _busy = false;
    }
  }

  void _brand(BrandEntry brand) {
    HapticFeedback.selectionClick();
    AddCardFunnel.started(
        cardType: AnalyticsCardType.loyalty, method: 'catalog');
    _run(() async {
      await Get.to<void>(
        () => AddLoyaltyCardPage(brand: brand), routeName: AppRoutes.addLoyaltyCard,
        binding: AddLoyaltyCardBindings(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = CwColors.of(context);
    final brands = BrandCatalog.instance.popular(limit: kFirstCardBrands);
    final country = BrandCatalog.instance.country;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (brands.isNotEmpty) ...[
          Text(
            country == null
                ? 'cwPopularBrands'.tr()
                : 'cwPopularIn'.tr(args: [countryName(country)]),
            style: CwType.footnote
                .copyWith(color: c.mute, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          // Rows of four, not a GridView: the panel also sits in layouts
          // that measure their children (the onboarding's step).
          for (var row = 0; row < brands.length; row += 4) ...[
            if (row > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = row; i < row + 4; i++) ...[
                  if (i > row) const SizedBox(width: 8),
                  Expanded(
                    child: i < brands.length
                        ? _BrandTile(
                            key: ValueKey('firstCardBrand_${brands[i].name}'),
                            brand: brands[i],
                            onTap: () => _brand(brands[i]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 14),
        ],
        CwButton(
          'cwScanBarcode'.tr(),
          key: const ValueKey('firstCardScan'),
          icon: CwIcons.scan,
          height: 58,
          onPressed: () => _run(() => openScanner(mode: widget.scanMode)),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: CwButton.secondary(
                'cwTypeItIn'.tr(),
                key: const ValueKey('firstCardManual'),
                icon: CwIcons.keyboard,
                onPressed: () => _run(() => pickManualEntry(context)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CwButton.secondary(
                'cwAllBrands'.tr(),
                key: const ValueKey('firstCardAllBrands'),
                icon: CwIcons.search,
                onPressed: () => _run(() =>
                    goToAddCard(context: context, type: CardLimitType.loyalty)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BrandTile extends StatelessWidget {
  final BrandEntry brand;
  final VoidCallback onTap;
  const _BrandTile({super.key, required this.brand, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = CwColors.of(context);
    const size = 52.0;
    final bg = Color(brand.color);
    final initial = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(15),
      ),
      alignment: Alignment.center,
      child: Text(
        brand.name.characters.take(1).toString().toUpperCase(),
        style: CwType.title.copyWith(
          color: bg.computeLuminance() > 0.55 ? Colors.black : Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Semantics(
      button: true,
      label: brand.name,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(CwRadius.m),
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            CachedNetworkImage(
              imageUrl: BankLogo.logoUrlFor(brand.domain),
              cacheManager: BankLogo.cacheManager,
              memCacheWidth: px,
              width: size,
              height: size,
              placeholder: (_, __) => initial,
              errorWidget: (_, __, ___) => initial,
              imageBuilder: (_, img) => Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: c.line),
                ),
                child: Image(image: img, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              brand.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CwType.caption
                  .copyWith(color: c.ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

/// Runs an add flow and, if it saved a card, shows that card's ready
/// moment. True when a card was added. The ready moment is this session's
/// one prompt: no PIN or rating sheet stacks on it.
Future<bool> runFirstCardFlow(
    BuildContext context, Future<void> Function() flow) async {
  SessionPromptGate.markUsed();
  final before = await _cardIds();
  await flow();
  final added = await _newCard(before);
  if (Get.isRegistered<HomeController>()) {
    Get.find<HomeController>().refreshData();
  }
  if (added == null) return false;
  await showCardReady(added);
  return true;
}

Future<Set<String>> _cardIds() async {
  final items = await _allItems();
  return {for (final i in items) _idOf(i)};
}

Future<WalletItem?> _newCard(Set<String> before) async {
  for (final i in await _allItems()) {
    if (!before.contains(_idOf(i))) return i;
  }
  return null;
}

String _idOf(WalletItem i) => '${i.kind.name}:${switch (i.card) {
      LoyaltyCard c => c.id,
      CreditCard c => c.id,
      IbanCard c => c.id,
      _ => '',
    }}';

Future<List<WalletItem>> _allItems() async {
  try {
    final List<LoyaltyCard> loyalty =
        await LoyaltyCardService().getAllLoyaltyCards();
    final List<CreditCard> credit =
        await CreditCardService().getAllCreditCards();
    final List<IbanCard> iban = await IbanCardService().getAllIbanCards();
    return [
      for (final c in loyalty) WalletItem.loyalty(c),
      for (final c in credit) WalletItem.credit(c),
      for (final c in iban) WalletItem.iban(c),
    ];
  } catch (_) {
    return const [];
  }
}

/// The "ready" moment: the new card, big, and what to do with it.
Future<void> showCardReady(WalletItem item) async {
  await Get.to<void>(
    () => CardReadyPage(item: item), routeName: AppRoutes.cardReady,
    fullscreenDialog: true,
    transition: Transition.fadeIn,
    duration: CwMotion.slow,
  );
}

class CardReadyPage extends StatelessWidget {
  final WalletItem item;
  const CardReadyPage({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final c = CwColors.of(context);
    final loyalty =
        item.kind == WalletItemKind.loyalty ? item.card as LoyaltyCard : null;
    final barcode = loyalty != null && loyalty.hasBarcode;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.86, end: 1),
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutBack,
                builder: (_, s, child) =>
                    Transform.scale(scale: s, child: child),
                child: WalletCardFace(item: item),
              ),
              if (barcode) ...[
                const SizedBox(height: 16),
                Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(CwRadius.l),
                    border: Border.all(color: c.line),
                  ),
                  alignment: Alignment.center,
                  child: BarcodeRenderer(
                    data: loyalty.barcode,
                    format: loyalty.barcodeFormat,
                    qrSize: 150,
                    barcodeHeight: 90,
                  ),
                ),
              ],
              const SizedBox(height: 26),
              Text('cwReadyTitle'.tr(),
                  key: const ValueKey('cardReadyTitle'),
                  textAlign: TextAlign.center,
                  style: CwType.display.copyWith(color: c.ink, fontSize: 32)),
              const SizedBox(height: 6),
              Text(
                barcode ? 'cwReadyCheckout'.tr() : 'cwReadyWallet'.tr(),
                textAlign: TextAlign.center,
                style: CwType.callout.copyWith(color: c.ink2),
              ),
              const Spacer(),
              CwButton(
                'cwContinue'.tr(),
                key: const ValueKey('cardReadyDone'),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
