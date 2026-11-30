/// F-112 — the "help them understand the invitation" sheet.
///
/// The owner (30/11/2026): a founder whose invitation was not opened, or was
/// opened and not accepted, should not be told only THAT — they should get
/// something to send. The other person may not have understood what the
/// invitation is for, or how to get in; a calm conversation helps. So the
/// gentle nudge (kinds `not_opened` / `opened`) opens a sheet of ready-made
/// messages, each with "Enviar pelo WhatsApp" and "Copiar", and the same sheet
/// sits behind the invitation card's ⋮.
///
/// The messages carry no names (F-63's share text rule — U-70 revisits it
/// with the founder's own voice); the invitation link goes last, on its own
/// line ([InviteFormRules.inviteShareMessage]), so every messenger detects it
/// whole. The sheet never says whether the link was opened (owner, 30/11:
/// no "visto em" on the card) — the kind only decides which messages come
/// FIRST.
library;

import 'localization/k_app.dart';

/// What the sheet leads with.
enum InviteHelpFocus {
  /// Not opened yet: what a shared calendar is for.
  purpose,

  /// Opened, not joined: how to get in.
  steps,
}

/// One ready-made message: its catalog key and the short token analytics
/// may carry (never the text, never the link).
class InviteHelpMessage {
  final String key;
  final String id;
  const InviteHelpMessage(this.key, this.id);
}

abstract final class InviteHelpRules {
  /// The push type and the kinds whose tap opens the sheet. `no_invite` is
  /// about a pending member with no invitation at all — there is no link to
  /// send yet, so it opens Família, where the member's ⋮ says "Convidar".
  static const String nudgeType = 'invitation_nudge';
  static const Set<String> helpKinds = {'not_opened', 'opened'};

  static const InviteHelpMessage purposeCalendar =
      InviteHelpMessage(KApp.inviteHelpMsgPurposeCalendar, 'calendar');
  static const InviteHelpMessage purposeTogether =
      InviteHelpMessage(KApp.inviteHelpMsgPurposeTogether, 'together');
  static const InviteHelpMessage steps =
      InviteHelpMessage(KApp.inviteHelpMsgSteps, 'steps');

  /// Every message the sheet offers, in a stable order — the analytics
  /// vocabulary for `invite-help-send`'s `template`.
  static const List<InviteHelpMessage> all = [
    purposeCalendar,
    purposeTogether,
    steps,
  ];

  /// The invitation whose help a tap on [type]/[kind] should open, or null
  /// (then the tap opens Família as before). [invitation] is the payload's
  /// `invitation` (push) or the row's `params.invitation_id` (in-app) — a
  /// string or a number, anything else is ignored.
  static int? helpInvitationId(String? type, String? kind, Object? invitation) {
    if (type != nudgeType || !helpKinds.contains(kind)) return null;
    final id = switch (invitation) {
      int v => v,
      num v when v == v.truncateToDouble() => v.toInt(),
      String v => int.tryParse(v.trim()),
      _ => null,
    };
    return id != null && id > 0 ? id : null;
  }

  /// The focus a nudge's kind asks for; the card's ⋮ (no kind) leads with
  /// what the invitation is for.
  static InviteHelpFocus focusFor(String? kind) =>
      kind == 'opened' ? InviteHelpFocus.steps : InviteHelpFocus.purpose;

  /// The messages in the order the sheet shows them: the focus first, the
  /// rest after it — every message is always offered.
  static List<InviteHelpMessage> messagesFor(InviteHelpFocus focus) =>
      switch (focus) {
        InviteHelpFocus.purpose => const [purposeCalendar, purposeTogether, steps],
        InviteHelpFocus.steps => const [steps, purposeCalendar, purposeTogether],
      };

  /// The query parameters `/family` reads to open the sheet: the invitation,
  /// and the nudge's kind (which section leads).
  static const String routeParam = 'help';
  static const String kindParam = 'kind';

  /// `/family?help=<id>&kind=<kind>` — what both the app router and the web
  /// service worker open for a help nudge; `/family` without an id.
  static String familyLocation(int? invitationId, {String? kind}) {
    if (invitationId == null) return '/family';
    final k = helpKinds.contains(kind) ? '&$kindParam=$kind' : '';
    return '/family?$routeParam=$invitationId$k';
  }

  /// The id in `/family?help=<id>`, or null.
  static int? idFromQuery(String? raw) {
    final id = int.tryParse((raw ?? '').trim());
    return id != null && id > 0 ? id : null;
  }

  /// WhatsApp's own "click to chat" link with the text prefilled and no
  /// number — the founder picks the contact. Percent-encoded (`%20`, never
  /// `+`, which WhatsApp would print), so line breaks and the link survive.
  static Uri whatsAppUri(String message) =>
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}');
}
