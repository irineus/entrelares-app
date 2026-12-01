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
/// U-70 + U-71 (owner, 01/12/2026) made it the ONE place a caregiver
/// invitation leaves from: every "Compartilhar" opens it too. The messages
/// now carry names — the invited person's first name and the children's —
/// because familiarity is what helps someone in conflict accept what the
/// other did (this REVISES F-63's "a sentence with no names"); the founder
/// picks a template and edits it. The invitation link is never part of the
/// editable text: it goes last, on its own line ([compose]), so every
/// messenger detects it whole and no edit can break it. Below the messages,
/// a picture of the next days and a few calm tips. The sheet never says
/// whether the link was opened (owner, 30/11: no "visto em" on the card) —
/// the kind only decides which template leads and whether the tips open.
library;

import 'account_rules.dart';
import 'child_rules.dart';
import 'localization/k_app.dart';

/// What the sheet leads with.
enum InviteHelpFocus {
  /// Not opened yet (or the founder is sharing it now): what a shared
  /// calendar is for.
  purpose,

  /// Opened, not joined: how to get in.
  steps,
}

/// U-70 — one ready-made message: the catalog keys of its body (with the
/// children's names, and the child-less fallback) and the short token
/// analytics may carry (never the text, never the link).
class InviteHelpMessage {
  /// The body when the family has at least one child: `{0}` = the names.
  final String key;

  /// The body when it has none ("da criança" / "the child's").
  final String noChildKey;

  /// The chip's label ("Curta", "Como entrar"…).
  final String labelKey;
  final String id;
  const InviteHelpMessage(this.key, this.noChildKey, this.labelKey, this.id);
}

abstract final class InviteHelpRules {
  /// The push type and the kinds whose tap opens the sheet. `no_invite` is
  /// about a pending member with no invitation at all — there is no link to
  /// send yet, so it opens Família, where the member's ⋮ says "Convidar".
  static const String nudgeType = 'invitation_nudge';
  static const Set<String> helpKinds = {'not_opened', 'opened'};

  // U-70 (owner, 01/12/2026): four templates in the founder's voice, with
  // the invited person's and the child's first names. Calm and child-centred
  // — the two parents may be in conflict; no "nós", no "casal" (F-101).
  static const InviteHelpMessage short = InviteHelpMessage(
      KApp.inviteHelpMsgShort, KApp.inviteHelpMsgShortNoChild,
      KApp.inviteHelpChipShort, 'short');
  static const InviteHelpMessage explain = InviteHelpMessage(
      KApp.inviteHelpMsgExplain, KApp.inviteHelpMsgExplainNoChild,
      KApp.inviteHelpChipExplain, 'explain');
  static const InviteHelpMessage child = InviteHelpMessage(
      KApp.inviteHelpMsgChild, KApp.inviteHelpMsgChildNoChild,
      KApp.inviteHelpChipChild, 'child');
  static const InviteHelpMessage steps = InviteHelpMessage(
      KApp.inviteHelpMsgSteps, KApp.inviteHelpMsgStepsNoChild,
      KApp.inviteHelpChipSteps, 'steps');

  /// Every message the sheet offers, in a stable order — the analytics
  /// vocabulary for `invite-help-send`'s `template`.
  static const List<InviteHelpMessage> all = [short, explain, child, steps];

  /// The chips in the order the sheet shows them; the first is the one the
  /// field opens with. Every message is always offered.
  static List<InviteHelpMessage> messagesFor(InviteHelpFocus focus) =>
      switch (focus) {
        InviteHelpFocus.purpose => const [short, explain, child, steps],
        InviteHelpFocus.steps => const [steps, short, explain, child],
      };

  /// The invited person's FIRST name — the seat's name as the founder typed
  /// it ("Bruno Lima" → "Bruno"); empty when there is no seat (a legacy
  /// invitation) or no name. Only the first word ever leaves: the U-69 page
  /// says the same name the same way.
  static String inviteeFirstName(String? fullName) {
    final words = (fullName ?? '').trim().split(RegExp(r'\s+'));
    return words.first;
  }

  /// The message's opening, in the reader's language: "Oi, Bruno." or "Oi!".
  static ({String key, List<String> args}) greeting(String inviteeFirstName) {
    final name = inviteeFirstName.trim();
    return name.isEmpty
        ? (key: KApp.inviteHelpHelloAnon, args: const [])
        : (key: KApp.inviteHelpHello, args: [name]);
  }

  /// The body of [message]: with the children's names joined ("Lia e Theo")
  /// when there are any, the child-less wording otherwise.
  static ({String key, List<String> args}) body(
    InviteHelpMessage message, {
    required List<String> childNames,
    required String and,
  }) {
    final children = ChildRules.joinNames(childNames, and: and);
    return children == null
        ? (key: message.noChildKey, args: const [])
        : (key: message.key, args: [children]);
  }

  /// The editable text the field opens with: the greeting, then the body.
  /// The link is NOT part of it — it is appended on its own last line when
  /// the message leaves ([compose]), so no edit can break or lose it.
  static String draft(String greeting, String body) =>
      '${greeting.trim()} ${body.trim()}';

  /// What leaves: the founder's text, then the link alone on the last line
  /// (F-63's shape, [InviteFormRules.inviteShareMessage]). An emptied field
  /// sends the link alone — never nothing.
  static String compose(String text, String link) {
    final t = text.trim();
    return t.isEmpty ? link : InviteFormRules.inviteShareMessage(t, link);
  }

  /// `edited` for analytics: whether the founder changed the draft at all
  /// (whitespace aside). A yes/no — the text itself never leaves the device.
  static bool isEdited(String text, String draft) => text.trim() != draft.trim();

  /// U-70 — the picture of the next days: the same window as the U-69 page
  /// and the invitation e-mail, so the three show the same calendar.
  static const int imageHorizonDays = 14;

  /// U-71 — "Como convidar com tranquilidade", in reading order. Each line is
  /// a claim about the CODE (S-15): joining costs nothing and the member sees
  /// the same calendar (RLS family-scoped); an expired invitation is told to
  /// the inviter (F-101) and can be shared again; a pending member keeps the
  /// days planned for them (F-56). The child line takes the children's names.
  static List<({String key, List<String> args})> tips({
    required List<String> childNames,
    required String and,
    required bool hasPlannedDays,
  }) {
    final children = ChildRules.joinNames(childNames, and: and);
    return [
      // Plan first (U-61's order): a calendar already planned says what the
      // app is for better than any message — only while there is none.
      if (!hasPlannedDays) (key: KApp.inviteTipPlanFirst, args: const []),
      (key: KApp.inviteTipTalkFirst, args: const []),
      children == null
          ? (key: KApp.inviteTipChildNoName, args: const [])
          : (key: KApp.inviteTipChild, args: [children]),
      (key: KApp.inviteTipFree, args: const []),
      (key: KApp.inviteTipTime, args: const []),
      (key: KApp.inviteTipIfNot, args: const []),
    ];
  }

  /// Whether the tips open unfolded: the first time this device shows them,
  /// and whenever the nudge says the link was opened and nobody joined —
  /// the moment the founder most needs them. Folded otherwise.
  static bool tipsOpen({required bool seenBefore, required InviteHelpFocus focus}) =>
      !seenBefore || focus == InviteHelpFocus.steps;

  /// The device-local key that remembers the tips were shown once.
  static const String tipsSeenPref = 'invite_help.tips_seen';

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

  /// The focus a nudge's kind asks for; the card's ⋮ and every share (no
  /// kind) lead with what the invitation is for.
  static InviteHelpFocus focusFor(String? kind) =>
      kind == 'opened' ? InviteHelpFocus.steps : InviteHelpFocus.purpose;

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
