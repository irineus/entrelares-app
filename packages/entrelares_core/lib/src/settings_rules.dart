/// T-41 client mirror — the parse/fallback seam of the web's
/// `Entrelares/Services/SettingsService.cs`. The client reads the PUBLIC
/// `app_settings` rows (RLS exposes only those) for UX mirroring; enforcement
/// is ALWAYS server-side (triggers/functions read the true value), so these
/// values only shape the UI and a tampered client cannot gain anything.
///
/// The fetch/caching half lives in the app package; this file is the pure
/// lookup+parse seam so the fallback behaviour is tested without a client.
library;

import 'notice_rules.dart' show noticeMaxPerSenderPerDay;

/// The integer at [key], or [fallback] when the map is null (settings never
/// loaded), the key is missing, or the value is not a valid integer.
///
/// Mirrors `SettingsService.ParseSetting`, including .NET `int.TryParse`
/// semantics: surrounding whitespace and a sign are accepted, anything else
/// ("6.5", "6 meses", "0xFF") falls back. No range checking — `-1` and `0`
/// come back verbatim; callers own domain bounds.
int parseIntSetting(
    Map<String, String>? settings, String key, int fallback) {
  final raw = settings?[key];
  if (raw == null) return fallback;
  return int.tryParse(raw.trim(), radix: 10) ?? fallback;
}

/// Boolean twin of [parseIntSetting] — same fallback semantics.
///
/// Mirrors .NET `bool.TryParse` exactly: only `true`/`false`, case-insensitive,
/// surrounding whitespace tolerated. `"1"`, `"0"`, `"yes"` are NOT booleans
/// here, same as in the web client — do not loosen this.
bool parseBoolSetting(
    Map<String, String>? settings, String key, bool fallback) {
  final raw = settings?[key];
  if (raw == null) return fallback;
  return switch (raw.trim().toLowerCase()) {
    'true' => true,
    'false' => false,
    _ => fallback,
  };
}

/// The typed accessors over the public settings — the same 10 keys the web
/// client reads, with fallbacks mirroring the DB seeds so the UI is sane
/// before the load completes or if a key is ever missing.
///
/// The two `string`-typed public rows (`policy.current_version`,
/// `policy.enforce_from`) are deliberately NOT here — the web mirrors them as
/// compile-time `PolicyVersions` constants, and so will this client (lote 4).
class PublicSettings {
  /// The raw key→value rows, or null when the load never happened/failed —
  /// every accessor then yields its seeded fallback (fail to defaults).
  final Map<String, String>? values;

  const PublicSettings(this.values);

  /// The pre-load / load-failed state.
  static const PublicSettings unloaded = PublicSettings(null);

  int _int(String key, int fallback) => parseIntSetting(values, key, fallback);

  // F-39 horizon + F-37 seats.
  int get calendarMonthsFree => _int('calendar_months_free', 6);
  int get calendarMonthsPremium => _int('calendar_months_premium', 24);
  int get freeCaregivers => _int('free_caregivers', 2);
  int get maxCaregivers => _int('max_caregivers', 4);
  // F-50: the viewer caps, outside the caregiver seats.
  int get freeViewers => _int('free_viewers', 1);
  int get maxViewers => _int('max_viewers', 4);
  // F-07: the children caps — the free plan's, and the ceiling for all.
  int get childrenFreeMax => _int('children.free_max', 1);
  int get childrenMaxPerFamily => _int('children.max_per_family', 6);
  int get overrideFreeDays => _int('override_free_days', 7);
  int get overridePremiumMonths => _int('override_premium_months', 6);

  // F-67 relato do dia — the RPC reads the same three keys.
  int get dayAccountMaxDaysBack => _int('day_account.max_days_back', 30);
  int get dayAccountMaxChars => _int('day_account.max_chars', 1000);
  int get dayAccountDailyCap => _int('day_account.daily_cap', 10);

  // T-83: the F-68 message maximum — public so the form counts to it
  // (seed 2000; the column CHECK is 2000).
  int get supportMessageMaxChars => _int('support.message_max_chars', 2000);

  // T-83: the F-23 safety poll, in seconds (degraded 25, 10–120; healthy 120,
  // 0–600, 0 = off while the socket is up).
  int get pollSecondsDegraded => _int('sync.poll_seconds_degraded', 25);
  int get pollSecondsHealthy => _int('sync.poll_seconds_healthy', 120);

  // T-83: the S-04 inactivity sign-out, in minutes (seed 30, range 5–240).
  int get idleTimeoutMinutes => _int('session.idle_timeout_minutes', 30);

  // T-82: the F-52 aviso cap, an operator parameter since 24/09/2026 (default
  // 2, range 1–3). The constant is the fallback and equals the migration seed.
  int get dayNoticeDailyCap =>
      _int('day_notice.daily_cap', noticeMaxPerSenderPerDay);

  // T-84 phase-6 flags — dark by construction: seeded false in production,
  // turned on in dev; the SERVER refuses every write of a module whose flag
  // is off, the client only hides it.
  /// F-55 — the child entity and the day agenda.
  bool get viewersEnabled => parseBoolSetting(values, 'feature.viewers', false);
  bool get reportAttestationEnabled =>
      parseBoolSetting(values, 'feature.report_attestation', false);
  bool get reportAttestationPremiumOnly =>
      parseBoolSetting(values, 'report_attestation.premium_only', true);
  bool get childAgendaEnabled =>
      parseBoolSetting(values, 'feature.child_agenda', false);

  /// F-07 — the plan per child (`set_schedule_mode`).
  bool get perChildScheduleEnabled =>
      parseBoolSetting(values, 'feature.per_child_schedule', false);

  /// F-80 — family referral (`my_referral_code`, `attribute_referral`). Dark
  /// in production until the policy 2.1 ships with the flip; the server
  /// refuses both RPCs and drops a sign-up's code while it is off.
  bool get referralEnabled =>
      parseBoolSetting(values, 'feature.referral', false);

  /// F-108 — the caregiver invitation by LINK, no e-mail needed. Dark until
  /// the Android build that unlocks the invitee's e-mail is in Production:
  /// an older build locks the sign-up to the invitation's address, which a
  /// link does not have. The server refuses an address-less invitation while
  /// it is off; the client then keeps the e-mail-only flow.
  bool get inviteLinkEnabled =>
      parseBoolSetting(values, 'feature.invite_link', false);

  // F-08 — the export to another calendar is Premium while this is on. The
  // gate is the app's (like the PDF's): there is no server write to refuse.
  bool get calendarExportPremiumOnly =>
      parseBoolSetting(values, 'calendar_export.premium_only', true);

  // F-119 — the F-114 conveniences (preview, summary, approve all) are
  // Premium while this is on. ONE key for the three (owner); the server
  // reads it for the batch approval, the app for the three doors.
  bool get swapToolsPremiumOnly =>
      parseBoolSetting(values, 'swap_tools.premium_only', true);

  // F-55 PR 2 — the agenda's operator keys (the RPCs read the same ones).
  bool get agendaPremiumOnly =>
      parseBoolSetting(values, 'agenda.premium_only', true);
  int get agendaFreeNotesPerDay => _int('agenda.free_notes_per_day', 1);
  int get agendaMaxEventsPerDay => _int('agenda.max_events_per_day', 20);
  int get agendaTextMaxChars => _int('agenda.text_max_chars', 500);

  // F-34 — shared expenses (the RPCs read the same keys).
  bool get expensesEnabled =>
      parseBoolSetting(values, 'feature.expenses', false);
  bool get expensesPremiumOnly =>
      parseBoolSetting(values, 'expenses.premium_only', true);
  int get expenseDescriptionMaxChars =>
      _int('expenses.description_max_chars', 200);
  int get expenseMaxAmountCents =>
      _int('expenses.max_amount_cents', 10000000);

  // F-35 — the family's Conversa (the RPCs read the same keys).
  bool get chatEnabled => parseBoolSetting(values, 'feature.chat', false);

  /// F-75 — the reply to a relato: the module flag, the window (days since
  /// the relato was WRITTEN) and the text limit.
  bool get dayAccountRepliesEnabled =>
      parseBoolSetting(values, 'feature.day_account_replies', false);
  int get dayAccountReplyWindowDays =>
      _int('day_account_reply.window_days', 30);
  int get dayAccountReplyMaxChars => _int('day_account_reply.max_chars', 1000);

  /// F-73 — the Play review request (`ReviewPromptRules`): the switch, the
  /// account's minimum age and the interval between requests on one device.
  bool get reviewPromptEnabled =>
      parseBoolSetting(values, 'review_prompt.enabled', true);
  int get reviewPromptMinAccountDays =>
      _int('review_prompt.min_account_days', 14);
  int get reviewPromptIntervalDays => _int('review_prompt.interval_days', 120);
  bool get chatPremiumOnly =>
      parseBoolSetting(values, 'chat.premium_only', true);
  int get chatMessageMaxChars => _int('chat.message_max_chars', 2000);
  int get chatMessagesPerHour => _int('chat.messages_per_hour', 60);

  // T-39 billing (F-48 promotional prices: 549, not 490 — Asaas refuses
  // Pix/boleto charges under R$ 5,00). Enabled=false shows the waitlist.
  bool get billingEnabled => parseBoolSetting(values, 'billing.enabled', false);
  int get priceMonthlyCents => _int('billing.price_monthly_cents', 549);
  int get priceAnnualCents => _int('billing.price_annual_cents', 5490);
  // U-22: public so the overdue panel can show the real grace deadline.
  int get graceDays => _int('billing.grace_days', 7);

  /// T-48: the STORE rail's own master switch, independent of
  /// [billingEnabled] (which keeps ruling the web rail). It defaults to FALSE
  /// and stays false until the Play Console side exists — products created,
  /// RTDN wired, service account in place — because an offer the store cannot
  /// honor is worse than no offer: the app falls back to the T-38 neutral
  /// note, which Play always accepts.
  bool get storeBillingEnabled =>
      parseBoolSetting(values, 'billing.store_enabled', false);
}
