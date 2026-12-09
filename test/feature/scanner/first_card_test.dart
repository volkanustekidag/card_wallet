import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_app/core/services/add_card_funnel.dart';
import 'package:wallet_app/feature/home/widgets/sections/wallet_item.dart';
import 'package:wallet_app/feature/scanner/first_card.dart';
import 'package:wallet_app/feature/scanner/live_scanner_page.dart';
import 'package:wallet_app/feature/scanner/scan_analyzer.dart';

import '../../helpers/harness.dart';

void main() {
  final h = Harness();

  setUpAll(loadRealFonts);
  setUp(() async {
    await h.setUp();
    h.analytics.clear();
    AddCardFunnel.debugReset();
    FirstCardReminder.debugCancel = () async {};
  });
  tearDown(() async {
    FirstCardReminder.debugCancel = null;
    await h.tearDown();
  });

  group('add-card funnel', () {
    test('a screen closed without a card is an abandoned add', () {
      final opened = AddCardFunnel.now();
      AddCardFunnel.closed(
          openedAt: opened,
          cardType: 'loyalty',
          step: 'form',
          reason: AbandonReason.missing('barcode'));
      expect(h.analytics['add_card_abandoned'], {
        'card_type': 'loyalty',
        'step': 'form',
        'reason': 'missing_barcode',
      });
    });

    test('a card saved meanwhile is not', () {
      final opened = AddCardFunnel.now();
      AddCardFunnel.added();
      AddCardFunnel.closed(
          openedAt: opened,
          cardType: 'loyalty',
          step: 'scan',
          reason: AbandonReason.closed);
      expect(h.analytics.containsKey('add_card_abandoned'), isFalse);
    });

    test('started carries the type and the method', () async {
      AddCardFunnel.started(cardType: 'any', method: 'scan');
      await Future<void>.delayed(Duration.zero);
      expect(h.analytics['add_card_started'],
          {'card_type': 'any', 'method': 'scan'});
    });

    test('adding a card cancels the first-card reminder', () async {
      var cancelled = 0;
      FirstCardReminder.debugCancel = () async => cancelled++;
      AddCardFunnel.added();
      await Future<void>.delayed(Duration.zero);
      expect(cancelled, 1);
    });
  });

  group('ready moment', () {
    testWidgets('a loyalty card: big, with its barcode, "show at checkout"',
        (tester) async {
      await phoneSurface(tester);
      await pumpApp(tester,
          CardReadyPage(item: WalletItem.loyalty(loyalty('l', 'Migros'))));
      await tester.pumpAndSettle();
      expect(find.text('cwReadyTitle'.tr()), findsOneWidget);
      expect(find.text('cwReadyCheckout'.tr()), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a bank card: "it is in your wallet"', (tester) async {
      await phoneSurface(tester);
      await pumpApp(
          tester, CardReadyPage(item: WalletItem.credit(credit('c'))));
      await tester.pumpAndSettle();
      expect(find.text('cwReadyWallet'.tr()), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('scanner without a camera', () {
    void permission(int status) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (call) async => switch (call.method) {
          'requestPermissions' => {
              for (final p in (call.arguments as List).cast<int>()) p: status
            },
          _ => status,
        },
      );
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('flutter.baseflow.com/permissions/methods'),
              null));
    }

    testWidgets('denied: "type it in" is right there; the reason is logged',
        (tester) async {
      permission(4); // permanently denied
      await phoneSurface(tester);
      await pumpApp(
          tester, const LiveScannerPage(initialMode: ScanMode.barcode));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(find.text('cwCameraOff'.tr()), findsOneWidget);
      expect(find.text('cwTypeItIn'.tr()), findsWidgets);
      expect(h.analytics['scan_failed'], {
        'type': 'loyalty',
        'method': 'camera',
        'reason': 'camera_denied',
      });
    });
  });

  testWidgets('scan help: light, try again, type it in', (tester) async {
    await phoneSurface(tester);
    var typed = 0, retried = 0, torch = 0;
    await pumpApp(
      tester,
      ColoredBox(
        color: const Color(0xFF0B0C0F),
        child: Center(
          child: ScanHelpPanel(
            torchOn: false,
            onTorch: () => torch++,
            onRetry: () => retried++,
            onTypeIn: () => typed++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('cwTorchOn'.tr()));
    await tester.tap(find.text('tryAgain'.tr()));
    await tester.tap(find.text('cwTypeItIn'.tr()));
    expect([torch, retried, typed], [1, 1, 1]);
    expect(find.text('cwScanHelpTitle'.tr()), findsOneWidget);
  });
}
