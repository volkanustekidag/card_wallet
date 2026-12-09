/// When the app may ask for a rating (the system's own review sheet).
///
/// The one welcome moment is right after the app has worked at the till:
/// a loyalty card's barcode was up long enough to be scanned and was
/// closed again. The first ask comes on the third such checkout; later
/// ones need [usesBetween] more checkouts and [minGap] since the last ask,
/// [maxPrompts] at most. Never on first launch or during onboarding, never
/// with the paywall open or within [paywallQuiet] of it closing, and never
/// again once the user rated from Settings.
class ReviewPolicy {
  ReviewPolicy._();

  static const int firstAfterUses = 3;
  static const int usesBetween = 10;
  static const Duration minGap = Duration(days: 30);
  static const int maxPrompts = 3;
  static const Duration minInstallAge = Duration(days: 2);
  static const Duration paywallQuiet = Duration(minutes: 1);

  /// [uses]: checkouts so far, this one included. [prompts]: asks so far;
  /// [usesAtLastPrompt] and [lastPromptAt] describe the latest one.
  static bool shouldAsk({
    required DateTime now,
    required DateTime installedAt,
    required bool onboardingDone,
    required int uses,
    required int prompts,
    DateTime? lastPromptAt,
    int usesAtLastPrompt = 0,
    bool ratedFromSettings = false,
    bool paywallOpen = false,
    DateTime? paywallClosedAt,
  }) {
    if (ratedFromSettings || !onboardingDone) return false;
    if (prompts >= maxPrompts) return false;
    if (now.difference(installedAt) < minInstallAge) return false;
    if (paywallOpen) return false;
    if (paywallClosedAt != null &&
        now.difference(paywallClosedAt) < paywallQuiet) {
      return false;
    }
    if (prompts == 0 || lastPromptAt == null) return uses >= firstAfterUses;
    return now.difference(lastPromptAt) >= minGap &&
        uses - usesAtLastPrompt >= usesBetween;
  }
}
