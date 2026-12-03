// F-113 — a respectful "no" on the invitation page.
//
// Owner's decisions (30/11 and 03/12/2026), pinned on the screen:
// * "Não quero participar" sits under "Agora não", as quiet as it, and only
//   asks: the question names who will know and that nothing else follows;
//   "Voltar ao convite" (and the system back) return to the page;
// * the confirmed "no" calls the server once and ends on a calm line naming
//   the inviter ("Pronto: Ana vai saber, sem detalhes.") — no reason asked;
// * the e-mail's link (`decline=1`) opens straight on the question;
// * a link opened again after the "no" is a calm page with "peça um novo
//   convite a Ana", never "Convite inválido";
// * a failure keeps the question up with a retry line; a token that closed
//   meanwhile reads as invalid;
// * `invite-preview-decline` once, with a closed `channel` and no name.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:entrelares_db_contracts/models/invite_info.dart';
import 'package:entrelares_app/widgets/invite_preview_view.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource;
import 'family_page_test.dart' as fam;
import 'register_test.dart' as reg;

const _token = '11111111-2222-3333-4444-555555555555';

const _caregiverInvite = InviteInfo(
  familyName: 'Souza',
  inviterName: 'Ana Souza',
  invitedEmail: '',
  roleName: 'father',
  inviteeName: 'Bruno',
);

InvitationPreview _preview() {
  final now = DateTime.now();
  final today = DateTime.utc(now.year, now.month, now.day);
  return InvitationPreview(
    familyName: 'Souza',
    inviterName: 'Ana',
    inviteeId: 3,
    inviteeName: 'Bruno',
    roleName: 'father',
    expiresAt: DateTime.utc(2026, 12, 8, 15),
    scheduleMode: 'single',
    today: today,
    horizonDays: 14,
    children: const [PreviewChild(id: 1, firstName: 'Lia')],
    members: const [
      PreviewMember(id: 1, firstName: 'Ana', colorSlot: 1),
      PreviewMember(id: 3, firstName: 'Bruno', colorSlot: 2),
    ],
    days: [
      for (var i = 0; i < 14; i++)
        PreviewDay(date: today.add(Duration(days: i)), profileId: i < 7 ? 1 : 3),
    ],
  );
}

void main() {
  final l = Localization(AppLanguage.ptBr);
  const ask = ValueKey('invite-decline-ask');
  const done = ValueKey('invite-decline-done');
  const again = ValueKey('invite-decline-again');

  FakeCustodyDataSource source() => reg.source()
    ..inviteInfo = _caregiverInvite
    ..invitationPreview = _preview();

  testWidgets('the button only asks; "Voltar ao convite" and the system back '
      'return to the page', (tester) async {
    final ds = source();
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);

    expect(find.text(l[KApp.invitePreviewDecline]), findsOne);
    await reg.tapVisible(tester, find.byKey(InvitePreviewView.declineKey));
    await tester.pumpAndSettle();
    expect(find.byKey(ask), findsOne);
    expect(find.text(l.format(KApp.invitePreviewDeclineAskBody, ['Ana'])),
        findsOne);
    expect(ds.declinedTokens, isEmpty, reason: 'nothing declined yet');

    await reg.tapVisible(tester, find.byKey(InviteDeclineView.backKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-preview')), findsOne);

    await reg.tapVisible(tester, find.byKey(InvitePreviewView.declineKey));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-preview')), findsOne);
    expect(ds.declinedTokens, isEmpty);
  });

  testWidgets('the confirmed "no" calls once and ends on the calm line',
      (tester) async {
    final funnel = fam.FakeFunnel();
    final ds = source();
    await reg.pumpRegister(tester,
        dataSource: ds, inviteToken: _token, analytics: funnel.service);

    await reg.tapVisible(tester, find.byKey(InvitePreviewView.declineKey));
    await tester.pumpAndSettle();
    await reg.tapVisible(tester, find.byKey(InviteDeclineView.confirmKey));
    await tester.pumpAndSettle();

    expect(ds.declinedTokens, [_token]);
    expect(find.byKey(done), findsOne);
    expect(find.text(l.format(KApp.invitePreviewDeclinedBody, ['Ana'])),
        findsOne);
    expect(find.byType(TextField), findsNothing);

    expect(funnel.count(AnalyticsEvents.invitePreviewDecline), 1);
    expect(funnel.dataOf(AnalyticsEvents.invitePreviewDecline),
        {'channel': 'android'});
    expect(funnel.payloads.toString(), isNot(contains('Bruno')));
    expect(funnel.payloads.toString(), isNot(contains('Ana')));
  });

  testWidgets('the e-mail\'s link opens on the question', (tester) async {
    await reg.pumpRegister(tester,
        dataSource: source(), inviteToken: _token, declineRequested: true);
    expect(find.byKey(ask), findsOne);
    expect(find.byKey(const ValueKey('invite-preview')), findsNothing);
  });

  testWidgets('a link opened again after the "no" is a calm page, never '
      '"inválido"', (tester) async {
    final ds = reg.source()
      ..inviteInfo = null
      ..inviteTokenStatus = 'declined'
      ..declinedInviter = 'Ana';
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);

    expect(find.byKey(again), findsOne);
    expect(find.text(l.format(KApp.invitePreviewDeclinedAgainBody, ['Ana'])),
        findsOne);
    expect(find.text(l[K.registerInviteInvalidTitle]), findsNothing);
  });

  testWidgets('with no name, the sentences still read', (tester) async {
    final ds = reg.source()
      ..inviteInfo = null
      ..inviteTokenStatus = 'declined'
      ..declinedInviter = '';
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);
    expect(
        find.text(l.format(KApp.invitePreviewDeclinedAgainBody,
            [l[KApp.invitePreviewDeclineSomeone]])),
        findsOne);
  });

  testWidgets('a failure keeps the question with a retry line; a token that '
      'closed meanwhile reads as invalid', (tester) async {
    final ds = source()..declineFails = true;
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);
    await reg.tapVisible(tester, find.byKey(InvitePreviewView.declineKey));
    await tester.pumpAndSettle();
    await reg.tapVisible(tester, find.byKey(InviteDeclineView.confirmKey));
    await tester.pumpAndSettle();
    expect(find.byKey(ask), findsOne);
    expect(find.text(l[KApp.invitePreviewDeclineError]), findsOne);

    ds
      ..declineFails = false
      ..declineAnswer = null;
    await reg.tapVisible(tester, find.byKey(InviteDeclineView.confirmKey));
    await tester.pumpAndSettle();
    expect(find.text(l[K.registerInviteInvalidTitle]), findsOne);
  });
}
