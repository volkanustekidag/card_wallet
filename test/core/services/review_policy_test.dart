import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_app/core/services/review_policy.dart';

void main() {
  final installed = DateTime(2026, 12, 1, 9);
  final day3 = installed.add(const Duration(days: 3));

  bool ask({
    DateTime? now,
    bool onboardingDone = true,
    int uses = 3,
    int prompts = 0,
    DateTime? lastPromptAt,
    int usesAtLastPrompt = 0,
    bool ratedFromSettings = false,
    bool paywallOpen = false,
    DateTime? paywallClosedAt,
  }) =>
      ReviewPolicy.shouldAsk(
        now: now ?? day3,
        installedAt: installed,
        onboardingDone: onboardingDone,
        uses: uses,
        prompts: prompts,
        lastPromptAt: lastPromptAt,
        usesAtLastPrompt: usesAtLastPrompt,
        ratedFromSettings: ratedFromSettings,
        paywallOpen: paywallOpen,
        paywallClosedAt: paywallClosedAt,
      );

  group('first ask', () {
    test('on the third checkout', () {
      expect(ask(uses: 2), isFalse);
      expect(ask(uses: 3), isTrue);
    });

    test('not on first launch or during onboarding', () {
      expect(ask(now: installed.add(const Duration(hours: 1))), isFalse);
      expect(ask(onboardingDone: false), isFalse);
    });
  });

  group('later asks', () {
    final last = day3;

    test('need 10 more checkouts and 30 days', () {
      final day33 = last.add(const Duration(days: 30));
      expect(
          ask(now: day33, uses: 12, prompts: 1, lastPromptAt: last,
              usesAtLastPrompt: 3),
          isFalse,
          reason: '9 checkouts since');
      expect(
          ask(now: last.add(const Duration(days: 29)), uses: 13, prompts: 1,
              lastPromptAt: last, usesAtLastPrompt: 3),
          isFalse,
          reason: '29 days since');
      expect(
          ask(now: day33, uses: 13, prompts: 1, lastPromptAt: last,
              usesAtLastPrompt: 3),
          isTrue);
    });

    test('three at most', () {
      final later = last.add(const Duration(days: 400));
      expect(
          ask(now: later, uses: 99, prompts: 2, lastPromptAt: last,
              usesAtLastPrompt: 20),
          isTrue);
      expect(
          ask(now: later, uses: 99, prompts: 3, lastPromptAt: last,
              usesAtLastPrompt: 20),
          isFalse);
    });
  });

  test('never again after rating from Settings', () {
    expect(ask(ratedFromSettings: true), isFalse);
  });

  test('not with the paywall open, nor within a minute of it closing', () {
    expect(ask(paywallOpen: true), isFalse);
    expect(ask(paywallClosedAt: day3.subtract(const Duration(seconds: 59))),
        isFalse);
    expect(ask(paywallClosedAt: day3.subtract(const Duration(seconds: 61))),
        isTrue);
  });
}
