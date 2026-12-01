import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

/// F-112 — the "Ajudar a entender o convite" sheet's rules: which tap opens
/// it, what it leads with, the route it travels on and the WhatsApp link.
/// U-70 + U-71 — the templates with names, the editable draft, the link that
/// no edit can lose, the picture's window and the calm tips.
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
          InviteHelpRules.short);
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

  group('names (U-70)', () {
    final pt = Localization(AppLanguage.ptBr);
    final en = Localization(AppLanguage.en);

    String draft(Localization l, InviteHelpMessage m,
        {String invitee = 'Bruno', List<String> children = const ['Lia']}) {
      final hello = InviteHelpRules.greeting(invitee);
      final body = InviteHelpRules.body(m,
          childNames: children, and: l[KApp.childAnd]);
      return InviteHelpRules.draft(
          l.format(hello.key, hello.args), l.format(body.key, body.args));
    }

    test('only the first word of the seat leaves', () {
      expect(InviteHelpRules.inviteeFirstName('Bruno Lima Souza'), 'Bruno');
      expect(InviteHelpRules.inviteeFirstName('  Ana  '), 'Ana');
      expect(InviteHelpRules.inviteeFirstName(''), '');
      expect(InviteHelpRules.inviteeFirstName(null), '');
    });

    test('every template greets by name and says whose calendar it is', () {
      for (final m in InviteHelpRules.all) {
        final p = draft(pt, m);
        expect(p, startsWith('Oi, Bruno. '), reason: m.id);
        expect(p, contains('Lia'), reason: m.id);
        final e = draft(en, m);
        expect(e, startsWith('Hi Bruno. '), reason: m.id);
        expect(e, contains("Lia's"), reason: m.id);
      }
    });

    test('two children are joined; none falls back to "da criança"', () {
      expect(draft(pt, InviteHelpRules.short, children: ['Lia', 'Theo']),
          contains('de Lia e Theo'));
      expect(draft(en, InviteHelpRules.short, children: ['Lia', 'Theo']),
          contains("Lia and Theo's"));
      for (final m in InviteHelpRules.all) {
        final p = draft(pt, m, children: const []);
        expect(p, contains('da criança'), reason: m.id);
        expect(p, isNot(contains('{0}')), reason: m.id);
        expect(draft(en, m, children: const []), contains("the child's"),
            reason: m.id);
      }
    });

    test('no seat name: "Oi!" and nothing left dangling', () {
      expect(draft(pt, InviteHelpRules.explain, invitee: ''), startsWith('Oi! '));
      expect(draft(en, InviteHelpRules.explain, invitee: '  '), startsWith('Hi! '));
    });

    test('the link is never in the draft, always alone on the last line', () {
      const link = 'https://web.entrelares.app/register?invite=abc-123';
      final text = draft(pt, InviteHelpRules.short);
      expect(text, isNot(contains('http')));
      final out = InviteHelpRules.compose('$text\n\n', link);
      expect(out.split('\n').last, link);
      expect(out, startsWith(text));
      // An emptied field still sends the invitation, never nothing.
      expect(InviteHelpRules.compose('   ', link), link);
      // Whatever the founder writes, the link stays whole on its own line.
      expect(InviteHelpRules.compose('veja: ', link).split('\n').last, link);
    });

    test('edited is yes/no against the draft, whitespace aside', () {
      expect(InviteHelpRules.isEdited('Oi, Bruno. x ', 'Oi, Bruno. x'), isFalse);
      expect(InviteHelpRules.isEdited('Oi, Bruno. y', 'Oi, Bruno. x'), isTrue);
    });

    test('the picture covers the same window as the U-69 page', () {
      // invitation_preview_data paints 14 days; the picture says the same.
      expect(InviteHelpRules.imageHorizonDays, 14);
    });
  });

  group('tips (U-71)', () {
    final pt = Localization(AppLanguage.ptBr);
    List<String> render(Localization l,
            {List<String> children = const ['Lia'], bool planned = true}) =>
        [
          for (final t in InviteHelpRules.tips(
              childNames: children,
              and: l[KApp.childAnd],
              hasPlannedDays: planned))
            l.format(t.key, t.args),
        ];

    test('plan-first only while nothing is planned', () {
      expect(render(pt, planned: false).first, pt[KApp.inviteTipPlanFirst]);
      expect(render(pt), isNot(contains(pt[KApp.inviteTipPlanFirst])));
    });

    test('the child tip names the children, or says "da criança"', () {
      expect(render(pt), contains('Fale da rotina de Lia, não de vocês dois.'));
      expect(render(pt, children: const []),
          contains(pt[KApp.inviteTipChildNoName]));
    });

    test('unfolded the first time, and whenever the link was opened', () {
      expect(InviteHelpRules.tipsOpen(
              seenBefore: false, focus: InviteHelpFocus.purpose),
          isTrue);
      expect(InviteHelpRules.tipsOpen(
              seenBefore: true, focus: InviteHelpFocus.purpose),
          isFalse);
      expect(InviteHelpRules.tipsOpen(
              seenBefore: true, focus: InviteHelpFocus.steps),
          isTrue);
    });
  });

  group('copy', () {
    // The ready-made messages are claims about the product (S-15): no typed
    // number an operator could change (U-57), the same steps in both
    // languages, and every key filled in both catalogs.
    test('every message and tip exists in both languages', () {
      final pt = Localization(AppLanguage.ptBr);
      final en = Localization(AppLanguage.en);
      final keys = [
        for (final m in InviteHelpRules.all) ...[m.key, m.noChildKey, m.labelKey],
        KApp.inviteTipPlanFirst,
        KApp.inviteTipTalkFirst,
        KApp.inviteTipChild,
        KApp.inviteTipChildNoName,
        KApp.inviteTipFree,
        KApp.inviteTipTime,
        KApp.inviteTipIfNot,
      ];
      for (final k in keys) {
        expect(pt[k], isNot(k), reason: k);
        expect(en[k], isNot(k), reason: k);
      }
      for (final m in InviteHelpRules.all) {
        expect(pt[m.noChildKey], isNot(contains('{0}')), reason: m.id);
        expect(pt[m.key], contains('{0}'), reason: m.id);
        expect(en[m.key], contains('{0}'), reason: m.id);
      }
      for (final k in [KApp.inviteHelpMsgSteps, KApp.inviteHelpMsgStepsNoChild]) {
        expect(pt[k], contains('1)'));
        expect(en[k], contains('1)'));
        expect(pt[k], contains('3)'));
        expect(en[k], contains('3)'));
      }
    });

    test('calm and child-centred: no "casal", no "nossa família"', () {
      final pt = Localization(AppLanguage.ptBr);
      for (final m in InviteHelpRules.all) {
        for (final k in [m.key, m.noChildKey]) {
          expect(pt[k].toLowerCase(), isNot(contains('casal')), reason: k);
          expect(pt[k].toLowerCase(), isNot(contains('nossa família')), reason: k);
        }
      }
    });
  });
}
