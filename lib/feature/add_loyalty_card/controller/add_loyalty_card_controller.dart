import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart' hide Trans;
import 'package:wallet_app/core/components/dialog/delete_dialog.dart';
import 'package:wallet_app/ui/cw_icons.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet_app/core/controllers/premium_controller.dart';
import 'package:wallet_app/core/data/local_services/card_services/credi_card/credit_card_service.dart';
import 'package:wallet_app/core/data/local_services/card_services/iban_card/iban_card_service.dart';
import 'package:wallet_app/core/data/local_services/card_services/loyalty_card/loyalty_card_service.dart';
import 'package:wallet_app/core/data/storage/card_photo_store.dart';
import 'package:wallet_app/core/dialogs/card_limit_dialog.dart';
import 'package:wallet_app/core/domain/models/loyalty_card_model/loyalty_card.dart';
import 'package:wallet_app/core/enums/card_limit_type.dart';
import 'package:wallet_app/core/extensions/snack_bars.dart';
import 'package:wallet_app/core/services/analytics_service.dart';
import 'package:wallet_app/core/services/add_card_funnel.dart';
import 'package:wallet_app/core/utils/session_prompt_gate.dart';
import 'package:wallet_app/feature/loyalty_card/controller/loyalty_card_controller.dart';
import 'package:wallet_app/feature/loyalty_card/loyalty_barcode_formats.dart';
import 'package:wallet_app/feature/loyalty_card/loyalty_barcode_validator.dart';

class AddLoyaltyCardController extends GetxController {
  static const _uuid = Uuid();
  final LoyaltyCardService _service = LoyaltyCardService();

  final currentCard = LoyaltyCard(
    id: '',
    name: '',
    barcode: '',
    barcodeFormat: 'CODE_128',
    colorId: 0,
  ).obs;
  final isLoading = false.obs;
  final isEditMode = false.obs;
  LoyaltyCard? _originalCard;

  /// Photos taken in this form. Those the saved card doesn't keep are
  /// deleted when the form closes (cancelled, or replaced before saving).
  final Set<String> _newPhotos = {};
  final Set<String> _committedPhotos = {};

  /// A name, and a barcode or at least a front photo to show instead.
  bool get isFormValid {
    final c = currentCard.value;
    return c.name.trim().isNotEmpty &&
        (c.barcode.trim().isNotEmpty || c.frontPhoto != null);
  }

  /// Where the form stood, for `add_card_abandoned` when it closes without
  /// a card: what stopped the last save, or the first required field the
  /// save button is still waiting on.
  String abandonReason() {
    final block = saveBlock;
    if (block != null) return block;
    final c = currentCard.value;
    final hasCode = c.barcode.trim().isNotEmpty || c.frontPhoto != null;
    if (c.name.trim().isEmpty && !hasCode) return AbandonReason.empty;
    if (!hasCode) return AbandonReason.missing('barcode');
    if (c.name.trim().isEmpty) return AbandonReason.missing('name');
    return AbandonReason.notSaved;
  }

  void setPhoto({required bool front, String? id}) {
    if (id != null) _newPhotos.add(id);
    updateField(front ? 'frontPhoto' : 'backPhoto', id);
  }

  @override
  void onClose() {
    for (final id in _newPhotos.difference(_committedPhotos)) {
      unawaited(CardPhotoStore.instance.delete(id));
    }
    _newPhotos.clear();
    super.onClose();
  }

  /// After a save: keeps the card's photos, drops those an edit replaced.
  void _commitPhotos(LoyaltyCard saved, LoyaltyCard? original) {
    _committedPhotos.addAll(saved.photoIds);
    if (original == null) return;
    for (final id in original.photoIds) {
      if (!saved.photoIds.contains(id)) {
        unawaited(CardPhotoStore.instance.delete(id));
      }
    }
  }

  /// Why the last save stopped short ([AbandonReason]); null when it
  /// wasn't tapped since the form opened, or went through.
  String? saveBlock;

  void initializeForCreate() {
    _originalCard = null;
    saveBlock = null;
    currentCard.value = LoyaltyCard(
      id: _uuid.v4(),
      name: '',
      brand: null,
      barcode: '',
      barcodeFormat: 'CODE_128',
      colorId: 0,
      logoAsset: null,
    );
    isEditMode.value = false;
    currentCard.refresh();
  }

  void initializeForEdit(LoyaltyCard card) {
    _originalCard = card;
    currentCard.value = LoyaltyCard(
      id: card.id,
      name: card.name,
      brand: card.brand,
      barcode: card.barcode,
      barcodeFormat: card.barcodeFormat,
      colorId: card.colorId,
      notes: card.notes,
      createdAt: card.createdAt,
      logoAsset: card.logoAsset,
      tags: card.tags == null ? null : List<String>.from(card.tags!),
      website: card.website,
      brandColor: card.brandColor,
      frontPhoto: card.frontPhoto,
      backPhoto: card.backPhoto,
    );
    isEditMode.value = true;
    currentCard.refresh();
  }

  void updateField(String field, dynamic value) {
    final c = currentCard.value;
    switch (field) {
      case 'name':
        c.name = value as String;
        break;
      case 'brand':
        c.brand = value as String?;
        break;
      case 'barcode':
        c.barcode = value as String;
        break;
      case 'barcodeFormat':
        c.barcodeFormat = value as String;
        break;
      case 'colorId':
        c.colorId = value as int;
        break;
      case 'notes':
        c.notes = value as String?;
        break;
      case 'logoAsset':
        c.logoAsset = value as String?;
        break;
      case 'tags':
        c.tags = value as List<String>?;
        break;
      case 'brandColor':
        c.brandColor = value as int?;
        break;
      case 'website':
        c.website = value as String?;
        break;
      case 'frontPhoto':
        c.frontPhoto = value as String?;
        break;
      case 'backPhoto':
        c.backPhoto = value as String?;
        break;
    }
    currentCard.refresh();
  }

  /// The saved card for an edit: identity, creation date and usage stats
  /// from [original], everything the form can change from [draft] — including
  /// tags, which carry the favourite flag.
  @visibleForTesting
  static LoyaltyCard mergeEdit(LoyaltyCard original, LoyaltyCard draft) {
    return LoyaltyCard(
      id: original.id,
      name: draft.name,
      brand: draft.brand,
      barcode: draft.barcode,
      barcodeFormat: draft.barcodeFormat,
      colorId: draft.colorId,
      notes: draft.notes,
      createdAt: original.createdAt ?? DateTime.now(),
      logoAsset: draft.logoAsset,
      tags: draft.tags,
      website: draft.website,
      lastUsedAt: original.lastUsedAt,
      useCount: original.useCount,
      usageLog: original.usageLog,
      brandColor: draft.brandColor,
      frontPhoto: draft.frontPhoto,
      backPhoto: draft.backPhoto,
    );
  }

  /// True when saving can go ahead. A value its format can't encode (wrong
  /// length or check digit, letters in EAN…) would save fine but never show
  /// or scan, so the user either switches to a format that fits or goes
  /// back to fix the number.
  Future<bool> _resolveInvalidBarcode() async {
    final card = currentCard.value;
    // No barcode: the card shows its photo (the form requires one).
    if (card.barcode.trim().isEmpty) return card.frontPhoto != null;
    final format = card.barcodeFormat;
    final check = LoyaltyBarcodeValidator.validate(card.barcode, format);
    if (check.isValid) return true;

    final ctx = Get.context;
    if (ctx == null) return false;
    final suggested =
        LoyaltyBarcodeValidator.suggestFormat(card.barcode, format);
    final reason = describeBarcodeIssue(check, format);
    final body = [
      'loyaltyBarcodeInvalidBody'
          .tr(namedArgs: {'format': barcodeFormatLabel(format)}),
      if (reason != null) reason,
      if (suggested != null)
        'loyaltyBarcodeSuggestFormat'
            .tr(namedArgs: {'format': barcodeFormatLabel(suggested)}),
    ].join('\n\n');
    final useSuggested = suggested == null
        ? await showConfirmActionSheet(
            context: ctx,
            title: 'loyaltyBarcodeInvalidTitle'.tr(),
            content: body,
            confirmText: 'loyaltyBarcodeEditValue'.tr(),
            cancelText: 'cancel'.tr(),
            destructive: false,
            glyph: CwIcons.barcode,
          ).then((_) => false)
        : await showConfirmActionSheet(
            context: ctx,
            title: 'loyaltyBarcodeInvalidTitle'.tr(),
            content: body,
            confirmText: 'loyaltyBarcodeUseFormat'
                .tr(namedArgs: {'format': barcodeFormatLabel(suggested)}),
            cancelText: 'loyaltyBarcodeEditValue'.tr(),
            destructive: false,
            glyph: CwIcons.barcode,
          );
    if (useSuggested != true || suggested == null) return false;
    updateField('barcodeFormat', suggested);
    return true;
  }

  /// Saves and pops the form. True when a card was written.
  Future<bool> saveCard() async {
    var saved = false;
    // Ignore a second tap that lands before the button rebuilds disabled.
    if (isLoading.value) return false;
    saveBlock = null;
    try {
      isLoading.value = true;
      final wasEditMode = isEditMode.value;
      if (!await _resolveInvalidBarcode()) {
        saveBlock = AbandonReason.invalidBarcode;
        return false;
      }
      await _service.openBox();

      if (!wasEditMode) {
        final premium = Get.find<PremiumController>();
        final count = await premium.getStoredCardCount(CardLimitType.loyalty);
        if (!premium.canAddMoreLoyaltyCards(count)) {
          final ctx = Get.context;
          if (ctx == null) {
            saveBlock = AbandonReason.limit;
            Get.toNamed('/premium');
            return false;
          }
          final unlocked =
              await showCardLimitDialog(ctx, CardLimitType.loyalty);
          if (!unlocked) {
            saveBlock = AbandonReason.limit;
            return false;
          }
        }
      }

      if (wasEditMode && _originalCard != null) {
        final updated = mergeEdit(_originalCard!, currentCard.value);
        await _service.updateLoyaltyCard(_originalCard!, updated);
        _commitPhotos(updated, _originalCard);
        saved = true;
        HapticFeedback.mediumImpact();
        Get.back();
        Get.context?.showSuccessSnackBar('loyaltyCardUpdated');
      } else {
        final newCard = LoyaltyCard(
          id: currentCard.value.id.isEmpty ? _uuid.v4() : currentCard.value.id,
          name: currentCard.value.name,
          brand: currentCard.value.brand,
          barcode: currentCard.value.barcode,
          barcodeFormat: currentCard.value.barcodeFormat,
          colorId: currentCard.value.colorId,
          notes: currentCard.value.notes,
          createdAt: DateTime.now(),
          logoAsset: currentCard.value.logoAsset,
          tags: currentCard.value.tags,
          website: currentCard.value.website,
          brandColor: currentCard.value.brandColor,
          frontPhoto: currentCard.value.frontPhoto,
          backPhoto: currentCard.value.backPhoto,
        );
        await _service.addLoyaltyCard(newCard);
        _commitPhotos(newCard, null);
        saved = true;
        unawaited(
          AnalyticsService.instance.logCardAdded(AnalyticsCardType.loyalty),
        );
        AddCardFunnel.added();
        HapticFeedback.mediumImpact();
        Get.back();
        Get.context?.showSuccessSnackBar('loyaltyCardAdded');
      }

      if (Get.isRegistered<LoyaltyCardController>()) {
        Get.find<LoyaltyCardController>().loadLoyaltyCards();
      }

      if (!wasEditMode) {
        // Trigger the post-add PIN nudge once the user has their very first
        // card. Read boxes directly so the count is correct ahead of the
        // HomeController debounce.
        try {
          final cc = await CreditCardService().getAllCreditCards();
          final iban = await IbanCardService().getAllIbanCards();
          final loyalty = await _service.getAllLoyaltyCards();
          final total = cc.length + iban.length + loyalty.length;
          unawaited(AnalyticsService.instance.setCardCountTotal(total));
          // One prompt per session: PIN > widget tutorial > rating.
          await PostAddPrompts().run(
            totalCards: total,
            loyaltyCount: loyalty.length,
          );
        } catch (_) {
          // Best-effort prompt; never break the save.
        }
      }
    } catch (e) {
      saveBlock = AbandonReason.saveError;
      debugPrint('Error saving loyalty card: $e');
      Get.context?.showErrorSnackBar('failedToSaveLoyaltyCard');
    } finally {
      isLoading.value = false;
    }
    return saved;
  }
}
