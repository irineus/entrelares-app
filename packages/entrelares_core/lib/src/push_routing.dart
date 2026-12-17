/// F-09 — where a tapped notification lands.
///
/// **Why this is not simply "the Notificações screen".** That screen has three
/// tabs and only one of them is right for a given notice. "Para você" lists
/// OPEN requests awaiting this person; a notification saying a swap was
/// approved is about a request that is now closed, so the tab it opens on is
/// empty — the person taps a notice and arrives at "nada pendente para você",
/// which reads as the app having lost what it just told them (owner, on the
/// first real device round, 29/08/2026).
///
/// **Why "Todas" and not "Enviadas".** Enviadas lists the requests this
/// person OPENED, so it holds the answer to a swap they asked for — and holds
/// nothing when the notice is about a request somebody else opened, or about a
/// day resolved automatically. Todas is the notification list itself, so
/// the row that was tapped is always in it, for every type this product pushes
/// and every type it may push later.
library;

import 'dart:convert';

import 'admin_change_rules.dart';

/// The tab the Notificações screen should open on.
enum NotificationLanding {
  /// "Para você" — there is something here for this person to DO.
  incoming,

  /// "Todas" — the notice is a receipt; this is the tab that always holds
  /// the row that was tapped.
  history,

  /// F-35 — the Conversa: a chat notice opens the conversation itself, where
  /// the text is, not the notification that announced it.
  chat,

  /// F-77 — the plan page (`/family/plan`): a notice about the Premium trial's
  /// end asks one thing, and the page that answers it is where the subscribe
  /// button is. The row stays in "Todas" with the same way in.
  plan,

  /// F-78 — the calendar with the wizard open on today: a family that never
  /// planned is asked to plan, and the wizard is where that happens.
  planFirst,

  /// F-81 — the calendar with ONE day's sheet open: an admin changed that day
  /// of the reader's, and the day itself answers "what changed?". The day
  /// rides in the payload (`date`); without a real one the tap falls back to
  /// "Todas", where the row always is.
  day,

  /// F-81 — Relatórios → Histórico: an admin changed SEVERAL of the reader's
  /// days in one action, and the Histórico is where that action reads as one
  /// entry (F-51's fold) with every day in it.
  auditTrail,

  /// F-101 — the Família page (`/family`): the invitation the reader sent
  /// expired, and the card there is where "Compartilhar de novo" makes a new
  /// link. The row stays in "Todas" with the same way in.
  family,

  /// U-65 — Despesas (`/expenses`): "Pedro diz que pagou R$ 300 a você" asks
  /// the reader to confirm, and the answer lives on the Despesas tab, not on
  /// a row in "Todas" with a second "Abrir Despesas" to tap (T-103 audit).
  expenses,

  /// U-74 — the profile of the member a notice is about
  /// (`/family/profile/<id>`): someone joined or came back, and the next
  /// thing to look at is who they are. The id rides in the payload
  /// (`profile`, from `params.profile_id`); a row written before U-74 has
  /// none, and the tap opens Família, where the roster holds them.
  member,

  /// U-74 — the reader's OWN profile (`/family/profile`): an admin granted or
  /// removed the reader's admin bit, and the profile is where the reader sees
  /// what they are now.
  ownProfile,
}

abstract final class PushRouting {
  /// The types that leave the recipient with an action pending.
  ///
  /// `auto_reminder` belongs here and it is the one worth reading twice: it
  /// goes to the APPROVER to say the request auto-approves in 24h if nobody
  /// replies. It is the most actionable notice the product sends — landing it
  /// in a read-only history would bury exactly the tap that still has a
  /// deadline attached.
  static const Set<String> _actionable = {
    'swap_requested',
    'revert_requested',
    'auto_reminder',
  };

  /// F-52 — the `kind`s of a `day_notice` that leave the reader with something
  /// to DO. The others (a courtesy note, an answer, a cancellation) are news,
  /// and news belongs in "Todas", where the row always is.
  ///
  /// **Why routing had to learn a second dimension** (18/09/2026). It used to
  /// take a type alone, so `day_notice` had to be all-actionable or
  /// all-receipt. Picking "actionable" meant a courtesy note would open an
  /// empty "Para você"; the first version avoided that by refusing to push a
  /// courtesy note at all — and the owner's first real round sent exactly
  /// that, twice, and no phone rang. "Vou atrasar 15 minutos" is the most
  /// common aviso there is and the one whose whole value is arriving before
  /// the other person leaves the house. So the payload carries `kind` now and
  /// both channels read it, which costs one field and settles the question in
  /// the only place where the answer is actually known.
  static const Set<String> _actionableNoticeKinds = {'pickup', 'keep'};

  /// Where a push of [type] (and, for F-52, [kind]) should land. Unknown
  /// types and kinds go to Todas: a
  /// future writer's notice is a receipt until someone decides otherwise, and
  /// the wrong guess in that direction merely shows a full list instead of an
  /// empty one.
  static NotificationLanding landingFor(String? type, {String? kind}) =>
      _chat.contains(type)
          ? NotificationLanding.chat
          : expenseTypes.contains(type)
          ? NotificationLanding.expenses
          : agendaTypes.contains(type) ||
                  outcomeDayTypes.contains(type) ||
                  handoffTypes.contains(type)
          ? NotificationLanding.day
          : memberTypes.contains(type)
          ? NotificationLanding.member
          : ownProfileTypes.contains(type)
          ? NotificationLanding.ownProfile
          : _plan.contains(type)
              ? NotificationLanding.plan
              : familyTypes.contains(type)
              ? NotificationLanding.family
              : type == 'plan_ending' && planFirstKinds.contains(kind)
                  ? NotificationLanding.planFirst
                  : type == adminChangeType && adminChangeDayKinds.contains(kind)
                      ? NotificationLanding.day
                      : type == adminChangeType &&
                              adminChangeTrailKinds.contains(kind)
                          ? NotificationLanding.auditTrail
                          : _landingForNotice(type, kind: kind);

  /// F-78: the `plan_ending` kinds whose tap opens the wizard.
  static const Set<String> planFirstKinds = {'unplanned'};

  /// F-81: an admin's direct change of the reader's days — one day opens
  /// that day, several open the Histórico. Any other kind is a future
  /// writer's shape and falls to "Todas".
  static const String adminChangeType = 'day_admin_change';
  static const Set<String> adminChangeDayKinds = {'single'};
  static const Set<String> adminChangeTrailKinds = {'batch'};

  /// F-35: the types that open the Conversa.
  static const Set<String> chatTypes = {'chat_message'};
  static const Set<String> _chat = chatTypes;

  /// F-77: the types that open the plan page.
  /// F-80 PR 3: the referral reward too — the new end shows there.
  static const Set<String> planTypes = {'premium_trial', 'referral_reward',
    // F-102: a member's ask for Premium — the plan page is where the
    // admin answers it.
    'premium_request',
  };
  static const Set<String> _plan = planTypes;

  /// F-101: the types that open the Família page.
  /// F-112: the gentle nudge too, every kind — the invitation card (or the
  /// pending member's ⋮ Convidar) is where the reader acts. U-71 moves
  /// `opened` to its tips when it ships.
  static const Set<String> familyTypes = {'invitation_expired', 'invitation_nudge'};

  /// U-65: the types that open Despesas — an expense the reader takes part in
  /// changed, a settle-up waits for the reader's confirmation, or the one who
  /// is owed reminded them. `settlement_answered` is a receipt of the
  /// reader's own settle-up and stays in "Todas".
  static const Set<String> expenseTypes = {
    'expense_changed',
    'settlement_requested',
    'settlement_reminder',
  };

  /// U-65: the agenda's notice and reminder open the calendar on the item's
  /// day — the payload carries `date` (F-55's params). Without a real day the
  /// tap falls to "Todas", the same fallback F-81's single change takes.
  static const Set<String> agendaTypes = {'agenda_notice', 'agenda_reminder'};

  /// F-122: the handoff reminder opens the day the child changes home.
  static const Set<String> handoffTypes = {'handoff_reminder'};

  /// U-74: the outcome of a swap or a revert — approved, refused, withdrawn
  /// or approved by the deadline — opens the day it was about. The request
  /// is closed, so "Todas" only repeated the sentence; the day shows what the
  /// outcome did to it. Every writer stores `date` (`SwapNotifications`,
  /// `auto_approve_expired`) and the push payload carries it. F-118's batch
  /// approval (`kind: batch`) names a range, not a day: with no `date` the
  /// tap falls to "Todas", the fallback every day landing takes.
  static const Set<String> outcomeDayTypes = {
    'swap_approved',
    'swap_rejected',
    'swap_cancelled',
    'auto_approved',
    'revert_approved',
    'revert_rejected',
    'revert_cancelled',
  };

  /// U-74: a relato about a past day, or a reply to one, opens that day with
  /// its relatos brought into view. In-app only (F-67/F-75: no push), so no
  /// worker mirror — the row's action is the only way in.
  static const Set<String> dayAccountTypes = {
    'day_account',
    'day_account_reply',
  };

  /// U-74: someone joined the family or came back — their profile.
  static const Set<String> memberTypes = {'member_joined', 'member_returned'};

  /// U-74: the reader's own admin bit changed (F-103) — their own profile.
  static const Set<String> ownProfileTypes = {'admin_changed'};

  /// U-65: an agenda row's day, read from its stored params — the same
  /// `date` the push payload carries. Null for any other type or a row
  /// whose params do not hold a real day: the row still renders, without
  /// the way in.
  static DateTime? agendaDayOf(String type, String? paramsJson) =>
      agendaTypes.contains(type) ? _paramDay(paramsJson) : null;

  /// U-74: the day a notice's row opens — an agenda item's (U-65), a swap or
  /// revert outcome's, or a relato's. Null for any other type and for a row
  /// whose params hold no real day (a batch approval, a row older than its
  /// params): the row still renders, without the way in.
  static DateTime? dayOf(String type, String? paramsJson) =>
      agendaTypes.contains(type) ||
              outcomeDayTypes.contains(type) ||
              handoffTypes.contains(type) ||
              dayAccountTypes.contains(type)
          ? _paramDay(paramsJson)
          : null;

  /// U-74: the member a `member_joined`/`member_returned` row is about, from
  /// `params.profile_id` (stored since U-74; a positive integer, as JSON
  /// number or string). Null for any other type or an older row — whose
  /// way in is Família.
  static int? memberIdOf(String type, String? paramsJson) =>
      memberTypes.contains(type) ? _paramId(paramsJson, 'profile_id') : null;

  /// U-74: the member id the PUSH payload carries (`profile`, always a
  /// string on the wire). Null when absent or not a positive integer.
  static int? memberIdFromPayload(String? raw) => _positiveInt(raw);

  /// U-74: where a member notice lands — that member's profile, or Família
  /// when the id is unknown. The same string the web worker builds.
  static String memberLocation(int? profileId) =>
      profileId == null ? '/family' : '/family/profile/$profileId';

  static DateTime? _paramDay(String? paramsJson) {
    if (paramsJson == null) return null;
    try {
      final p = jsonDecode(paramsJson);
      return p is Map ? AdminChangeRules.parseIsoDay(p['date']) : null;
    } catch (_) {
      return null;
    }
  }

  static int? _paramId(String? paramsJson, String key) {
    if (paramsJson == null) return null;
    try {
      final p = jsonDecode(paramsJson);
      return p is Map ? _positiveInt(p[key]) : null;
    } catch (_) {
      return null;
    }
  }

  static int? _positiveInt(Object? v) {
    if (v is int) return v > 0 ? v : null;
    if (v is String && RegExp(r'^[1-9]\d*$').hasMatch(v)) {
      return int.tryParse(v);
    }
    return null;
  }

  static NotificationLanding _landingForNotice(String? type, {String? kind}) =>
      _actionable.contains(type) ||
              (type == 'day_notice' &&
                  _actionableNoticeKinds.contains(kind))
          ? NotificationLanding.incoming
          : NotificationLanding.history;
}
