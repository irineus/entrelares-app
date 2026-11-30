import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

/// F-112 — the "Ajudar a entender o convite" sheet's rules: which tap opens
/// it, what it leads with, the route it travels on and the WhatsApp link.
void main() {
  group('helpInvitationId', () {
    test('only a not_opened or opened nudge with a real id opens the sheet',
        () {
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'not_opened', '42'), 42);
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'opened', 42), 42);
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'opened', 42.0), 42);
      // No invitation yet: Família, where ⋮ says "Convidar".
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'no_invite', '42'), isNull);
      expect(InviteHelpRules.helpInvitationId('invitation_expired', 'expired', '42'), isNull);
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'opened', ''), isNull);
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'opened', 'x'), isNull);
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'opened', '0'), isNull);
      expect(InviteHelpRules.helpInvitationId('invitation_nudge', 'opened', null), isNull);
    });
  });

  group('focus and order', () {
    test('opened leads with how to join; anything else with what it is for',
        () {
      expect(InviteHelpRules.focusFor('opened'), InviteHelpFocus.steps);
      expect(InviteHelpRules.focusFor('not_opened'), InviteHelpFocus.purpose);
      expect(InviteHelpRules.focusFor(null), InviteHelpFocus.purpose);
      expect(InviteHelpRules.messagesFor(InviteHelpFocus.steps).first,
          InviteHelpRules.steps);
      expect(InviteHelpRules.messagesFor(InviteHelpFocus.purpose).first,
          InviteHelpRules.purposeCalendar);
    });

    test('every message is always offered, whatever leads', () {
      for (final focus in InviteHelpFocus.values) {
        expect(InviteHelpRules.messagesFor(focus).toSet(),
            InviteHelpRules.all.toSet());
      }
    });

    test('message ids are analytics tokens, unique', () {
      final ids = InviteHelpRules.all.map((m) => m.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      for (final id in ids) {
        expect(RegExp(r'^[a-z]{1,32}$').hasMatch(id), isTrue, reason: id);
      }
    });
  });

  group('route', () {
    test('/family?help=<id>&kind=<kind>, read back the same way', () {
      expect(InviteHelpRules.familyLocation(null), '/family');
      expect(InviteHelpRules.familyLocation(7, kind: 'opened'),
          '/family?help=7&kind=opened');
      expect(InviteHelpRules.familyLocation(7, kind: 'weird'), '/family?help=7');
      final uri = Uri.parse(InviteHelpRules.familyLocation(7, kind: 'not_opened'));
      expect(InviteHelpRules.idFromQuery(
              uri.queryParameters[InviteHelpRules.routeParam]),
          7);
      expect(uri.queryParameters[InviteHelpRules.kindParam], 'not_opened');
      expect(InviteHelpRules.idFromQuery('abc'), isNull);
      expect(InviteHelpRules.idFromQuery(null), isNull);
    });
  });

  group('WhatsApp link', () {
    test('the whole message survives: spaces as %20, line break, link', () {
      const link = 'https://web.entrelares.app/register?invite=abc-123';
      final text = InviteFormRules.inviteShareMessage('Oi! Ação: abra', link);
      final uri = InviteHelpRules.whatsAppUri(text);
      expect(uri.host, 'wa.me');
      expect(uri.toString(), isNot(contains('+')));
      expect(uri.queryParameters['text'], text);
      expect(uri.queryParameters['text'], endsWith('\n$link'));
    });
  });

  group('copy', () {
    // The ready-made messages are claims about the product (S-15): no name
    // (F-63's share text rule until U-70), no typed number an operator could
    // change (U-57), and the same steps in both languages.
    test('every message exists in both languages and names nobody', () {
      final pt = Localization(AppLanguage.ptBr);
      final en = Localization(AppLanguage.en);
      for (final m in InviteHelpRules.all) {
        expect(pt[m.key], isNot(m.key));
        expect(en[m.key], isNot(m.key));
        expect(pt[m.key], isNot(contains('{0}')));
      }
      expect(pt[KApp.inviteHelpMsgSteps], contains('1)'));
      expect(en[KApp.inviteHelpMsgSteps], contains('1)'));
      expect(pt[KApp.inviteHelpMsgSteps], contains('3)'));
      expect(en[KApp.inviteHelpMsgSteps], contains('3)'));
    });
  });
}
