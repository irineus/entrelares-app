/// U-13 — renders a notification in the READER's language. Ported from
/// `entrelares-app` `Entrelares/Localization/NotificationRenderer.cs`.
///
/// **Why this exists.** `notifications.title`/`.message` are rendered PT-BR
/// sentences, written at INSERT time by SQL triggers and by the swap service.
/// Each row is read by SOMEONE ELSE, whose language may differ from the
/// writer's — so there is no language the writer could pick that is right.
/// The fix is to store the DATA (`params`) and build the sentence here, on
/// the reader's device.
///
/// **Legacy rows are not a special case to fear.** Every row written before
/// the item has `params = NULL`, and this returns the stored text unchanged.
/// Nothing in history is rewritten, and no backfill fabricates a translation
/// that never existed.
///
/// **Unknown types and malformed params also fall back.** A trigger shipped
/// ahead of the client, or a payload missing a field, must never blank out a
/// notification — the stored sentence is always a truthful last resort. The
/// same applies to an unknown `kind`/`tier` discriminator: it is the shape a
/// FUTURE writer takes, and guessing one of the current wordings for it would
/// state something false.
///
/// **The PT-BR catalog entries are byte-identical to the stored sentences**
/// (owner decision, Aug 2026). A Portuguese reader's history must not appear
/// to change retroactively; `notification_renderer_test.dart` keeps them from
/// drifting apart.
library;

import 'dart:convert';

import '../expense_rules.dart';
import '../notice_rules.dart';
import 'date_formats.dart';
import 'k.dart';
import '../premium_ask_rules.dart';
import 'localization.dart';

abstract final class NotificationRenderer {
  /// The notification's body in the reader's language, or the stored sentence
  /// when it cannot be rebuilt.
  static String message(
    String type,
    String? paramsJson,
    String storedMessage,
    Localization l,
  ) {
    final p = _parse(paramsJson);
    if (p == null) return storedMessage;

    // Values used by many branches. `name` is USER DATA (a caregiver's own
    // name) and is substituted as plain text, never translated — same rule
    // as the F-41 custom roles. Each branch supplies its OWN fallback,
    // because the stored sentences say "Outro responsável", "O outro
    // responsável" and "o responsável planejado" in different positions.
    // U-24: `params.date` is ISO 8601 since that item, so the day is stated
    // in the READER's format; `formatIsoDate` returns anything that does not
    // parse as ISO unchanged — precisely a row written before U-24.
    final isoDate = p['date'];
    final date = isoDate != null ? l.formatIsoDate(isoDate) : null;
    final kind = p['kind'];
    final name = p['name'];

    // The free text (F-44 requester message / approval note / rejection
    // reason) is the LAST placeholder of every text that accepts one — see
    // the catalog comment. Absent or blank collapses to "", so no dangling
    // "Mensagem:" label can ever render.
    final msg = p['msg'];
    final suffix = (msg == null || msg.trim().isEmpty)
        ? ''
        : l.format(K.notifRenderMsgSuffix, [msg]);

    // F-118: several requests approved in one action. Placed before every
    // `date`-based branch on purpose — a batch row carries `from`, never
    // `date`, so a build older than F-118 (which reads `swap_approved` from
    // `date` without looking at `kind`) falls back to the stored sentence.
    final approvedBatch = _approvedBatch(type, p);
    if (approvedBatch != null) {
      final (count, from, to) = approvedBatch;
      final first = l.formatIsoDate(from);
      final last = l.formatIsoDate(to);
      return switch (type) {
        'swap_approved' => l.format(K.notifRenderSwapApprovedBatch,
            [name ?? l[K.notifRenderFbOtherCap], count, first, last, suffix]),
        'swap_approved_self' =>
          l.format(K.notifRenderSwapApprovedSelfBatch, [count, first, last]),
        _ => l.format(K.notifRenderFamilyBatch,
            [name ?? l[K.notifRenderFbOtherCap], count, first, last]),
      };
    }

    switch (type) {
      // ── Automatic resolution ──
      // F-60: the deadline is an INSTANT, not a window. `params.deadline` is
      // the `YYYY-MM-DDTHH:MM` wall clock of `America/Sao_Paulo` the RPC
      // already computes (`expiry + 48h`); the sentence places its own
      // preposition around the two halves, so no formatter has to know how a
      // language joins a day to an hour. A row written before this item has
      // no `deadline` and renders the window-free sentence — still in the
      // READER's language, which a fallback to the stored PT-BR would not be.
      // F-94: the eve reminder (19:00 the day before) — who asked, and the
      // day; it states no deadline, the request's row does.
      case 'auto_reminder' when date != null && kind == 'eve':
        return l.format(
            K.notifRenderAutoReminderEve, [name ?? l[K.notifRenderFbOtherCap], date]);

      case 'auto_reminder' when date != null:
        final deadline = _parseDeadline(p['deadline']);
        if (deadline == null) return l.format(K.notifRenderAutoReminder, [date]);
        // U-63: "até sábado, 10/10, à 0h" — the deadline said as a person
        // says it, in the reader's language (`formatDeadline`).
        return l.format(K.notifRenderAutoReminderDeadline,
            [date, l.formatDeadline(deadline)]);

      case 'auto_approved' when date != null:
        return l.format(
            p['role'] == 'approver'
                ? K.notifRenderAutoApprovedApprover
                : K.notifRenderAutoApprovedRequester,
            [date]);

      // ── F-28 family fan-out: FOUR wordings under one type ──
      case 'swap_family_info' when date != null:
        return switch (kind) {
          'auto_swap' => l.format(K.notifRenderFamilyAutoSwap,
              [name ?? l[K.notifRenderFbOtherCap], date]),
          'auto_revert' => l.format(K.notifRenderFamilyAutoRevert,
              [name ?? l[K.notifRenderFbPlanned], date]),
          'revert' => l.format(K.notifRenderFamilyRevert,
              [name ?? l[K.notifRenderFbPlanned], date]),
          'swap' => l.format(K.notifRenderFamilySwap, [
              name ?? l[K.notifRenderFbOtherCap],
              date,
              p['requester'] ?? l[K.notifRenderFbSomeone],
              p['approver'] ?? l[K.calOtherCaregiver],
            ]),
          _ => storedMessage,
        };

      // ── Swap workflow ──
      case 'swap_sent' when date != null && name != null:
        return l.format(K.notifRenderSwapSent, [date, name]);

      // `proposed` is the scenario-A/B discriminator. Reading it wrong
      // inverts the request's meaning — hence its own branch, not a shared
      // default.
      case 'swap_requested' when date != null:
        return l.format(
            p['proposed'] == 'target'
                ? K.notifRenderSwapRequestedTarget
                : K.notifRenderSwapRequestedRequester,
            [name ?? l[K.notifRenderFbOtherThe], date, suffix]);

      case 'swap_approved' when date != null:
        return l.format(
            p['proposed'] == 'target'
                ? K.notifRenderSwapApprovedTarget
                : K.notifRenderSwapApprovedRequester,
            [name ?? l[K.notifRenderFbOtherThe], date, suffix]);

      case 'swap_approved_self' when date != null:
        return p['proposed'] == 'target'
            ? l.format(K.notifRenderSwapApprovedSelfTarget, [date])
            : l.format(K.notifRenderSwapApprovedSelfRequester,
                [name ?? l[K.notifRenderFbOtherLower], date]);

      case 'swap_rejected' when date != null:
        return l.format(K.notifRenderSwapRejected,
            [name ?? l[K.notifRenderFbOtherThe], date, suffix]);

      // Two writers, one type: the swap service cancels a request,
      // request_account_deletion cancels it BECAUSE someone left.
      case 'swap_cancelled' when date != null:
        return switch (kind) {
          'by_requester' =>
            l.format(K.notifRenderSwapCancelledByRequester, [date]),
          'member_left' => l.format(K.notifRenderSwapCancelledMemberLeft,
              [name ?? l[K.notifRenderFbOtherCap], date]),
          _ => storedMessage,
        };

      // ── Revert workflow ──
      case 'revert_sent' when date != null && name != null:
        return l.format(K.notifRenderRevertSent, [date, name]);

      case 'revert_requested' when date != null:
        return l.format(K.notifRenderRevertRequested,
            [name ?? l[K.notifRenderFbOtherThe], date, suffix]);

      case 'revert_approved' when date != null:
        return l.format(K.notifRenderRevertApproved,
            [name ?? l[K.notifRenderFbOtherThe], date, suffix]);

      case 'revert_approved_self' when date != null:
        return l.format(K.notifRenderRevertApprovedSelf, [date]);

      case 'revert_rejected' when date != null:
        return l.format(K.notifRenderRevertRejected,
            [name ?? l[K.notifRenderFbOtherThe], date, suffix]);

      case 'revert_cancelled' when date != null:
        return l.format(K.notifRenderRevertCancelled, [date]);

      // ── Membership ──
      case 'member_joined' when name != null:
        return l.format(K.notifRenderMemberJoined, [name]);

      // F-101: the invitation the reader sent expired unanswered.
      case 'invitation_expired' when name != null:
        return l.format(K.notifRenderInvitationExpired, [name]);

      // F-112: the one gentle nudge — to the inviter, by whether the link was
      // opened; to the admins, about a pending member never invited.
      // Both name the family the invitation joins (`family`).
      case 'invitation_nudge'
          when name != null && p['family'] != null && kind == 'not_opened':
        return l.format(
            K.notifRenderInvitationNudgeNotOpened, [name, p['family']!]);
      case 'invitation_nudge'
          when name != null && p['family'] != null && kind == 'opened':
        return l.format(
            K.notifRenderInvitationNudgeOpened, [name, p['family']!]);
      case 'invitation_nudge' when name != null && kind == 'no_invite':
        return l.format(K.notifRenderInvitationNudgeNoInvite, [name]);
      // F-113: the invitee declined — to the inviter, once, no reason given.
      case 'invitation_nudge' when name != null && kind == 'declined':
        return l.format(K.notifRenderInvitationNudgeDeclined, [name]);

      // F-103: an admin granted or removed the reader's admin bit.
      case 'admin_changed' when name != null && kind == 'granted':
        return l.format(K.notifRenderAdminGranted, [name]);
      case 'admin_changed' when name != null && kind == 'revoked':
        return l.format(K.notifRenderAdminRevoked, [name]);

      case 'member_returned' when name != null:
        return l.format(K.notifRenderMemberReturned, [name]);

      // ── Individual departure (S-11) ──
      case 'account_deletion':
        return switch (kind) {
          'self' => l[K.notifRenderLeaveSelf],
          'self_last' => l[K.notifRenderLeaveSelfLast],
          'other_left' => l.format(K.notifRenderLeaveOther,
              [name ?? l[K.notifRenderFbOtherCap]]),
          _ => storedMessage,
        };

      // ── Family deletion (S-11): SEVEN wordings under one type ──
      case 'family_deletion':
        return switch (kind) {
          'requested_self' when date != null =>
            l.format(K.notifRenderFamDelRequestedSelf, [date]),
          'requested_other' when date != null =>
            l.format(K.notifRenderFamDelRequestedOther,
                [name ?? l[K.notifRenderFbOtherCap], date]),
          'agreed' => l.format(
              K.notifRenderFamDelAgreed, [name ?? l[K.notifRenderFbOtherCap]]),
          'agreement_undone' => l.format(K.notifRenderFamDelAgreementUndone,
              [name ?? l[K.notifRenderFbOtherCap]]),
          'refused' => l.format(
              K.notifRenderFamDelRefused, [name ?? l[K.notifRenderFbOtherCap]]),
          'withdrawn' => l.format(K.notifRenderFamDelWithdrawn,
              [name ?? l[K.notifRenderFbOtherCap]]),
          'reminder' when date != null =>
            l.format(K.notifRenderFamDelReminder, [date]),
          _ => storedMessage,
        };

      // ── Aviso de imprevisto (F-52) ──
      // The reason and the estimate are VALUES; the sentence is composed by
      // `noticeSentence`, the one the Hoje card's banner also reads. An
      // unknown `reason` falls back like every other unknown discriminator:
      // it is the shape a future writer takes, and inventing "teve um
      // imprevisto" for it would state something we were not told.
      case 'day_notice' when date != null:
        if (kind == 'cancelled') {
          return l.format(K.notifRenderDayNoticeCancelled,
              [name ?? l[K.notifRenderFbOtherCap]]);
        }
        // PR 2: the two answers ride the same type, discriminated by `kind`
        // like every other multi-wording notification here.
        final outcome = NoticeOutcome.fromWire(kind);
        if (outcome == NoticeOutcome.helping ||
            outcome == NoticeOutcome.keeping) {
          return noticeAnswerSentence(
            l: l,
            answererName: name ?? l[K.notifRenderFbOtherCap],
            outcome: outcome!,
            note: p['note'],
          );
        }
        final request = NoticeRequest.fromWire(kind);
        final reason = NoticeReason.fromWire(p['reason']);
        if (request == null || reason == null) return storedMessage;
        return noticeSentence(
          l: l,
          senderName: name ?? l[K.notifRenderFbOtherCap],
          reason: reason,
          etaMinutes: int.tryParse(p['eta'] ?? ''),
          request: request,
          note: p['note'],
        );

      // ── Relato do dia (F-67) ──
      // In-app only. `kind` says whether it is a first account or a
      // correction; an unknown one falls back like every other discriminator.
      case 'day_account' when date != null && kind == 'new':
        return l.format(K.notifRenderDayAccountNew,
            [name ?? l[K.notifRenderFbOtherCap], date]);
      case 'day_account' when date != null && kind == 'correction':
        return l.format(K.notifRenderDayAccountCorrection,
            [name ?? l[K.notifRenderFbOtherCap], date]);
      // F-75: a reply to the reader's relato — in-app only, to its author.
      case 'day_account_reply' when date != null && kind == 'new':
        return l.format(K.notifRenderDayAccountReplyNew,
            [name ?? l[K.notifRenderFbOtherCap], date]);
      case 'day_account_reply' when date != null && kind == 'correction':
        return l.format(K.notifRenderDayAccountReplyCorrection,
            [name ?? l[K.notifRenderFbOtherCap], date]);

      // ── E-mail quota (F-38) ──
      case 'email_cap_reached':
        return switch (p['tier']) {
          'premium' => l[K.notifRenderEmailCapPremium],
          'free' => l[K.notifRenderEmailCapFree],
          _ => storedMessage,
        };
      case 'email_cap_last':
        return l[K.notifRenderEmailCapLast];
      // T-82: the threshold is `email_quota.warn_percent`; a row written before
      // it carries no `percent` and was written at 80.
      case 'email_cap_80':
        return l.format(K.notifRenderEmailCap80, [p['percent'] ?? '80']);

      // ── Billing grace period (S-15) ──
      case 'billing' when kind == 'grace_warning' && date != null:
        return l.format(K.notifRenderBillingGrace, [date]);

      // ── The plan runs out (F-70) ──
      case 'plan_ending' when kind == 'ending' && date != null:
        return l.format(K.notifRenderPlanEnding, [date]);
      case 'plan_ending' when kind == 'ended' && date != null:
        return l.format(K.notifRenderPlanEnded, [date]);
      // F-78: the plan never started.
      case 'plan_ending' when kind == 'unplanned' && date != null:
        return l[K.notifRenderPlanUnplanned];

      // ── The Premium trial runs out (F-77) ──
      case 'premium_trial' when kind == 'ending' && date != null:
        return l.format(K.notifRenderTrialEnding, [date]);
      case 'premium_trial' when kind == 'ended' && date != null:
        return l.format(K.notifRenderTrialEnded, [date]);
      // F-125: a paid Premium ended — the plan column went back to free.
      case 'premium_trial' when kind == 'subscription_ended' && date != null:
        return l.format(K.notifRenderSubscriptionEnded, [date]);

      // ── A referral earned the family a free month (F-80 PR 3) ──
      // No day and no name: the referred family is never identified.
      case 'referral_reward' when kind == 'granted':
        return l[K.notifRenderReferralReward];

      // F-102: a member asked the admins for Premium; the gate names what
      // for, through a closed map (an unknown token reads as "a família").
      case 'premium_request' when kind == 'ask' && name != null:
        return l.format(K.notifRenderPremiumRequest, [
          name,
          l[PremiumAskRules.gateLabelKey(p['gate'])],
        ]);

      // ── An admin changed the reader's days directly (F-81) ──
      // One day names it; several name the first, the last and how many. The
      // name is the admin's own (user data, never translated).
      case 'day_admin_change' when date != null && kind == 'single':
        return l.format(K.notifRenderDayAdminChangeSingle,
            [name ?? l[K.notifRenderFbOtherCap], date]);
      case 'day_admin_change'
          when date != null && kind == 'batch' && _adminBatch(p) != null:
        final (count, to) = _adminBatch(p)!;
        return l.format(K.notifRenderDayAdminChangeBatch, [
          name ?? l[K.notifRenderFbOtherCap],
          count,
          date,
          l.formatIsoDate(to),
        ]);

      // ── Shared expenses (F-34) ──
      // The amount travels in cents and is printed in the reader's money
      // format; the category is a closed key; the description stays as typed.
      case 'expense_changed'
          when date != null &&
              _money(p, l) != null &&
              _expenseCategory(p['category']) != null &&
              _expenseKind(kind) != null:
        return l.format(_expenseKind(kind)!, [
          name ?? l[K.notifRenderFbOtherCap],
          _money(p, l)!,
          date,
          l[_expenseCategory(p['category'])!],
          p['msg'] ?? '',
        ]);
      case 'settlement_requested' when date != null && _money(p, l) != null:
        return l.format(K.notifRenderSettlementRequested,
            [name ?? l[K.notifRenderFbOtherCap], date, _money(p, l)!]);
      case 'settlement_answered'
          when date != null &&
              _money(p, l) != null &&
              (kind == 'confirmed' || kind == 'rejected'):
        return l.format(
            kind == 'confirmed'
                ? K.notifRenderSettlementConfirmed
                : K.notifRenderSettlementRejected,
            [name ?? l[K.notifRenderFbOtherCap], _money(p, l)!, date]);
      // Who reminded, and nothing else: the amount stays inside the app.
      case 'settlement_reminder':
        return l.format(K.notifRenderSettlementReminder,
            [name ?? l[K.notifRenderFbOtherCap]]);

      // ── The family chat (F-35) ──
      // Who wrote, and the text as they wrote it (already cut by the server
      // at 140 characters for the notice; the Conversa holds the whole).
      case 'chat_message' when p['msg'] != null:
        return l.format(K.notifRenderChatMessage,
            [name ?? l[K.notifRenderFbOtherCap], p['msg']!]);

      // ── The agenda speaks (F-55 PR 4) ──
      // "What" is the item as the day sheet heads it — time, kind, child —
      // and the item's own text follows as written. An unknown `kind` is a
      // future writer's: the stored sentence, never a guess.
      case 'agenda_notice' when date != null && _agendaKind(kind) != null:
        return l.format(
            p['routine'] == '1'
                ? K.notifRenderAgendaRoutineNotice
                : K.notifRenderAgendaNotice,
            [
              name ?? l[K.notifRenderFbOtherCap],
              date,
              _agendaWhat(p, l),
              _agendaText(p, l),
            ]);
      case 'agenda_reminder' when date != null && _agendaKind(kind) != null:
        return l.format(K.notifRenderAgendaReminder,
            [_agendaWhat(p, l), date, _agendaText(p, l)]);

      // ── The handoff reminder (F-122) ──
      case 'handoff_reminder'
          when date != null &&
              _handoffLead(p, l) != null &&
              (kind == 'receive' || kind == 'give'):
        final lead = _handoffLead(p, l)!;
        final who = name ?? l[K.notifRenderFbOtherCap];
        final child = p['child_name']?.trim() ?? '';
        final receives = kind == 'receive';
        return child.isEmpty
            ? l.format(
                receives
                    ? K.notifRenderHandoffReceive
                    : K.notifRenderHandoffGive,
                [lead, who])
            : l.format(
                receives
                    ? K.notifRenderHandoffReceiveChild
                    : K.notifRenderHandoffGiveChild,
                [lead, child, who]);

      default:
        return storedMessage;
    }
  }

  /// F-122: "Hoje às 18:00", "Amanhã" — when the handoff is, as the reminder
  /// said it. Null for a `when` this client does not know.
  static String? _handoffLead(Map<String, String> p, Localization l) {
    final time = p['time'];
    return switch (p['when']) {
      'today' => time == null
          ? l[K.notifRenderHandoffToday]
          : l.format(K.notifRenderHandoffTodayAt, [l.formatTimeString(time)]),
      'tomorrow' => time == null
          ? l[K.notifRenderHandoffTomorrow]
          : l.format(
              K.notifRenderHandoffTomorrowAt, [l.formatTimeString(time)]),
      _ => null,
    };
  }

  /// F-55: the catalog key of an agenda kind, or null for one this client
  /// does not know.
  static String? _agendaKind(String? kind) => switch (kind) {
        'school' => K.notifRenderAgendaKindSchool,
        'health' => K.notifRenderAgendaKindHealth,
        'medicine' => K.notifRenderAgendaKindMedicine,
        'activity' => K.notifRenderAgendaKindActivity,
        'free' => K.notifRenderAgendaKindFree,
        'note' => K.notifRenderAgendaKindNote,
        'other' => K.notifRenderAgendaKindOther,
        _ => null,
      };

  /// "14:00 · Remédio · Lia" — the pieces the payload carries, in order.
  static String _agendaWhat(Map<String, String> p, Localization l) => [
        if (p['time'] case final t?) l.formatTimeString(t),
        l[_agendaKind(p['kind'])!],
        ?p['child'],
      ].join(' · ');

  static String _agendaText(Map<String, String> p, Localization l) {
    final text = p['msg'];
    return text == null || text.trim().isEmpty
        ? ''
        : l.format(K.notifRenderAgendaTextSuffix, [text]);
  }

  /// F-81: a batch's count and last day, or null when either is missing or
  /// off-shape — the row then keeps its stored sentence and heading.
  /// F-118: the three types `approve_swap_requests` writes with kind
  /// `batch` — (count, first day, last day) when the payload is whole, else
  /// null and the stored sentence stands.
  static (String, String, String)? _approvedBatch(
      String type, Map<String, String> p) {
    if (type != 'swap_approved' &&
        type != 'swap_approved_self' &&
        type != 'swap_family_info') {
      return null;
    }
    if (p['kind'] != 'batch') return null;
    final count = p['count'];
    final from = p['from'];
    final to = p['to'];
    if (count == null || int.tryParse(count) == null || from == null || to == null) {
      return null;
    }
    return (count, from, to);
  }

  static (String, String)? _adminBatch(Map<String, String> p) {
    final count = p['count'];
    final to = p['to'];
    if (count == null || int.tryParse(count) == null || to == null) {
      return null;
    }
    return (count, to);
  }

  /// F-34: `params.amount` (cents) in the reader's money format, or null.
  static String? _money(Map<String, String> p, Localization l) {
    final cents = int.tryParse(p['amount'] ?? '');
    return cents == null ? null : ExpenseRules.brl(cents, english: l.isEnglish);
  }

  static String? _expenseKind(String? kind) => switch (kind) {
        'added' => K.notifRenderExpenseAdded,
        'updated' => K.notifRenderExpenseUpdated,
        'deleted' => K.notifRenderExpenseDeleted,
        _ => null,
      };

  static String? _expenseCategory(String? wire) => switch (wire) {
        'school' => K.notifRenderExpenseCategorySchool,
        'health' => K.notifRenderExpenseCategoryHealth,
        'clothes' => K.notifRenderExpenseCategoryClothes,
        'activities' => K.notifRenderExpenseCategoryActivities,
        'food' => K.notifRenderExpenseCategoryFood,
        'transport' => K.notifRenderExpenseCategoryTransport,
        'other' => K.notifRenderExpenseCategoryOther,
        _ => null,
      };

  /// F-60: `params.deadline` as the instant it claims to be, or null.
  ///
  /// The shape is `YYYY-MM-DDTHH:MM` — the wall clock of
  /// `America/Sao_Paulo`, which is where the F-24 clock runs. Every component
  /// must ROUND-TRIP: `DateTime` rolls a bad one over (`T24:99` becomes 01:39
  /// of the next day), and a deadline the reader could act on is exactly the
  /// wrong place to silently invent an hour. Null falls the caller back to the
  /// sentence with no instant in it, which is always true.
  static DateTime? _parseDeadline(String? value) {
    if (value == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::\d{2})?$')
        .firstMatch(value);
    if (m == null) return null;
    final parts = [for (var i = 1; i <= 5; i++) int.parse(m.group(i)!)];
    final parsed = DateTime(parts[0], parts[1], parts[2], parts[3], parts[4]);
    if (parsed.year != parts[0] ||
        parsed.month != parts[1] ||
        parsed.day != parts[2] ||
        parsed.hour != parts[3] ||
        parsed.minute != parts[4]) {
      return null;
    }
    return parsed;
  }

  /// A pictograph or marker glyph with its presentation selector; a
  /// zero-width-joined run of them (👨‍👩‍👧) is ONE mark.
  static const _glyph = r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}'
      r'\u{2B00}-\u{2BFF}\u{231A}-\u{23FF}\u{2139}\u{21A9}\u{21AA}]'
      r'\u{FE0F}?';
  static const _mark = '$_glyph(?:\\u{200D}$_glyph)*';
  static final _leadingMark =
      RegExp('^((?:\\[[^\\]]+\\] )?)$_mark ', unicode: true);
  static final _trailingMark = RegExp(' $_mark\$', unicode: true);

  /// U-31: a stored title as it can be shown today. Rows written before
  /// 16/09/2026 carry the emoji every writer used to put at the start ("✅
  /// Solicitação aprovada automaticamente") or the end ("Troca aprovada! ✅")
  /// of the sentence, and a row with no usable `params` renders that sentence
  /// raw. The title is always OUR sentence — names and custom roles ride in
  /// the message — so dropping that one mark changes no fact, and the rows
  /// themselves are never rewritten. Everything else is kept byte for byte,
  /// the environment prefix included.
  static String legacyTitle(String storedTitle) => storedTitle
      .replaceFirstMapped(_leadingMark, (m) => m[1]!)
      .replaceFirst(_trailingMark, '');

  /// The notification's title in the reader's language, or the stored one.
  ///
  /// The environment prefix the writers add to the stored title (e.g.
  /// "[Dev] ") is deliberately NOT reproduced: it is a deploy-time marker,
  /// not something the reader's language changes. The URGENCY prefix is the
  /// opposite case — it is content, it rides in `params.tag`, and it is
  /// translated (owner decision, Aug 2026), because dropping it would leave
  /// the English reader with less information than the Portuguese one.
  static String title(
    String type,
    String? paramsJson,
    String storedTitle,
    Localization l,
  ) {
    final p = _parse(paramsJson);
    if (p == null) return legacyTitle(storedTitle);

    final kind = p['kind'];

    final key = switch (type) {
      'auto_reminder' => kind == 'eve'
          ? K.notifRenderTitleAutoReminderEve
          : K.notifRenderTitleAutoReminder,
      'auto_approved' => K.notifRenderTitleAutoApproved,
      'swap_family_info' => p['kind'] == 'batch'
          ? (_approvedBatch(type, p) == null
              ? null
              : K.notifRenderTitleCalendarUpdated)
          : K.notifRenderTitleCalendarUpdated,
      'swap_sent' => K.notifRenderTitleSwapSent,
      'swap_requested' => K.notifRenderTitleSwapRequested,
      // F-118: a batch heading only where the batch body is rebuilt too.
      'swap_approved' => p['kind'] == 'batch'
          ? (_approvedBatch(type, p) == null
              ? null
              : K.notifRenderTitleSwapApprovedBatch)
          : K.notifRenderTitleSwapApproved,
      'swap_approved_self' => p['kind'] == 'batch'
          ? (_approvedBatch(type, p) == null
              ? null
              : K.notifRenderTitleSwapApprovedSelfBatch)
          : K.notifRenderTitleSwapApprovedSelf,
      'swap_rejected' => K.notifRenderTitleSwapRejected,
      'revert_sent' => K.notifRenderTitleRevertSent,
      'revert_requested' => K.notifRenderTitleRevertRequested,
      'revert_approved' => K.notifRenderTitleRevertApproved,
      'revert_approved_self' => K.notifRenderTitleRevertApprovedSelf,
      'revert_rejected' => K.notifRenderTitleRevertRejected,
      'revert_cancelled' => K.notifRenderTitleRevertCancelled,
      'member_joined' => K.notifRenderTitleMemberJoined,
      'invitation_expired' =>
        p['name'] == null ? null : K.notifRenderTitleInvitationExpired,
      'invitation_nudge' => p['name'] == null
          ? null
          : switch (kind) {
              'not_opened' => K.notifRenderTitleInvitationNudgeNotOpened,
              'opened' => K.notifRenderTitleInvitationNudgeOpened,
              'no_invite' => K.notifRenderTitleInvitationNudgeNoInvite,
              'declined' => K.notifRenderTitleInvitationNudgeDeclined,
              _ => null,
            },
      'admin_changed' => switch (kind) {
          'granted' => K.notifRenderTitleAdminGranted,
          'revoked' => K.notifRenderTitleAdminRevoked,
          _ => null,
        },
      'member_returned' => K.notifRenderTitleMemberReturned,
      'email_cap_last' => K.notifRenderTitleEmailCapLast,
      'email_cap_80' => K.notifRenderTitleEmailCap80,
      'email_cap_reached' => switch (p['tier']) {
          'premium' => K.notifRenderTitleEmailCapPremium,
          'free' => K.notifRenderTitleEmailCapFree,
          _ => null,
        },
      // Both known kinds share one title, but the switch still reads `kind`:
      // a title must never render from a branch whose MESSAGE fell back, or
      // the reader gets an English heading over a Portuguese body.
      'swap_cancelled' => (kind == 'by_requester' || kind == 'member_left')
          ? K.notifRenderTitleSwapCancelled
          : null,
      'account_deletion' => switch (kind) {
          'self' => K.notifRenderTitleLeaveRequested,
          'self_last' => K.notifRenderTitleFamilyDeletionRequested,
          'other_left' => K.notifRenderTitleMemberLeft,
          _ => null,
        },
      'family_deletion' => switch (kind) {
          'requested_self' ||
          'requested_other' =>
            K.notifRenderTitleFamilyDeletionRequested,
          'agreed' ||
          'agreement_undone' =>
            K.notifRenderTitleFamilyDeletionAnswer,
          'refused' => K.notifRenderTitleFamilyDeletionCancelled,
          'withdrawn' => K.notifRenderTitleFamilyDeletionWithdrawn,
          'reminder' => K.notifRenderTitleFamilyDeletionNear,
          _ => null,
        },
      // F-67: one heading for both kinds — the body says which it is.
      'day_account' => p['date'] != null &&
              (kind == 'new' || kind == 'correction')
          ? K.notifRenderTitleDayAccount
          : null,
      'day_account_reply' => p['date'] != null &&
              (kind == 'new' || kind == 'correction')
          ? K.notifRenderTitleDayAccountReply
          : null,
      'billing' =>
        kind == 'grace_warning' ? K.notifRenderTitleBillingGrace : null,
      // F-70: the heading only when the body can be rebuilt too — never an
      // English heading over the stored Portuguese sentence.
      'plan_ending' => p['date'] == null
          ? null
          : switch (kind) {
              'ending' => K.notifRenderTitlePlanEnding,
              'ended' => K.notifRenderTitlePlanEnded,
              'unplanned' => K.notifRenderTitlePlanUnplanned,
              _ => null,
            },
      // F-77: same shape as F-70's.
      'premium_trial' => p['date'] == null
          ? null
          : switch (kind) {
              'ending' => K.notifRenderTitleTrialEnding,
              'ended' => K.notifRenderTitleTrialEnded,
              'subscription_ended' => K.notifRenderTitleSubscriptionEnded,
              _ => null,
            },
      // F-80 PR 3: the heading only for the kind the body rebuilds.
      'referral_reward' =>
        kind == 'granted' ? K.notifRenderTitleReferralReward : null,
      'premium_request' => kind == 'ask' && p['name'] != null
          ? K.notifRenderTitlePremiumRequest
          : null,
      // F-81: the heading only where the body is rebuilt too.
      'day_admin_change' => p['date'] == null
          ? null
          : kind == 'single'
              ? K.notifRenderTitleDayAdminChangeSingle
              : kind == 'batch' && _adminBatch(p) != null
                  ? K.notifRenderTitleDayAdminChangeBatch
                  : null,
      // F-55: the heading only where the body is rebuilt too.
      'agenda_notice' => p['date'] != null && _agendaKind(kind) != null
          ? K.notifRenderTitleAgendaNotice
          : null,
      'agenda_reminder' => p['date'] != null && _agendaKind(kind) != null
          ? K.notifRenderTitleAgendaReminder
          : null,
      // F-122: the heading only where the body is rebuilt too.
      'handoff_reminder' => p['date'] != null &&
              _handoffLead(p, l) != null &&
              (kind == 'receive' || kind == 'give')
          ? K.notifRenderTitleHandoffReminder
          : null,
      // F-35: the chat's heading is the same for every text.
      'chat_message' =>
        p['msg'] != null ? K.notifRenderTitleChatMessage : null,
      // F-34: the heading only where the body is rebuilt too.
      'expense_changed' => p['date'] != null && p['amount'] != null
          ? switch (kind) {
              'added' => K.notifRenderTitleExpenseAdded,
              'updated' => K.notifRenderTitleExpenseUpdated,
              'deleted' => K.notifRenderTitleExpenseDeleted,
              _ => null,
            }
          : null,
      'settlement_requested' => p['date'] != null && p['amount'] != null
          ? K.notifRenderTitleSettlementRequested
          : null,
      'settlement_reminder' => K.notifRenderTitleSettlementReminder,
      'settlement_answered' => p['date'] != null && p['amount'] != null
          ? switch (kind) {
              'confirmed' => K.notifRenderTitleSettlementConfirmed,
              'rejected' => K.notifRenderTitleSettlementRejected,
              _ => null,
            }
          : null,
      // F-52: three request kinds share one heading — the body is what says
      // whether anything is being asked of the reader. A cancellation gets its
      // own, because "Aviso de imprevisto" over "X cancelou o aviso" would
      // announce the opposite of what happened. The `reason` is read here too
      // and not only in the message: the heading must never render from a
      // branch whose BODY fell back, or the reader gets an English heading
      // over a Portuguese sentence.
      'day_notice' => kind == 'cancelled'
          ? K.notifRenderTitleDayNoticeCancelled
          : kind == 'helping'
          ? K.notifRenderTitleDayNoticeHelping
          : kind == 'keeping'
          ? K.notifRenderTitleDayNoticeKeeping
          : (NoticeRequest.fromWire(kind) != null &&
                  NoticeReason.fromWire(p['reason']) != null
              ? K.notifRenderTitleDayNotice
              : null),
      _ => null,
    };

    if (key == null) return legacyTitle(storedTitle);

    // T-82: the one heading that carries a number.
    if (type == 'email_cap_80') {
      return l.format(key, [p['percent'] ?? '80']);
    }

    // F-122: the heading that carries a day — the row outlives its "Hoje".
    if (type == 'handoff_reminder') {
      return l.format(key, [l.formatIsoDate(p['date']!)]);
    }

    final heading = switch (p['tag']) {
      'urgent' => l[K.notifRenderTagUrgent] + l[key],
      'overdue' => l[K.notifRenderTagOverdue] + l[key],
      _ => l[key],
    };
    return withChild(heading, p['child']);
  }

  /// F-07 — in a per-child plan a swap's notification names its child after
  /// the heading ("Nova solicitação de troca · Lia"). The name is family
  /// data (never translated) and `params.child` is stamped by the database
  /// (`stamp_notification_child`), so every writer — app, cron, aviso — gets
  /// it; `_shared/push.ts` appends it the same way.
  static String withChild(String heading, String? child) {
    final name = child?.trim() ?? '';
    return name.isEmpty ? heading : '$heading · $name';
  }

  /// Flat string map from the JSONB payload. Returns null for absent, blank
  /// or malformed JSON — every caller treats that as "fall back to the stored
  /// sentence".
  static Map<String, String>? _parse(String? json) {
    if (json == null || json.trim().isEmpty) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;

    final map = <String, String>{};
    for (final entry in decoded.entries) {
      // A null JSON value (e.g. a name we could not resolve) is treated as
      // absent, so the caller's own default applies.
      final value = entry.value;
      if (value == null) continue;
      map[entry.key] = value is String ? value : value.toString();
    }
    return map;
  }
}
