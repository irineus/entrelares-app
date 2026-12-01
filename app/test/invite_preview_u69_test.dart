// U-69 — the invitation opens on a warm page, not a form.
//
// Owner's decisions (30/11 and 01/12/2026), pinned on the screen:
// * a caregiver invitation for a pending member opens on the preview — the
//   names (who invited, the child, the invitee's seat), the next days in the
//   family's colours, what changes, what the other side sees, "you pay
//   nothing" — BEFORE any field;
// * "Aceitar e entrar" leads to the existing form, and the system back on the
//   form returns to the page; "Agora não" says the link stays valid;
// * a per-child family gets one strip per child, headed by the name;
// * no preview (a viewer's or legacy invitation, or a failed read) leaves the
//   form exactly as it was;
// * `invite-preview-view` once per session and `invite-preview-accept` per
//   tap, with a closed `channel` and never a name.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:entrelares_db_contracts/models/invite_info.dart';
import 'package:entrelares_app/deep_link_urls.dart';
import 'package:entrelares_app/screens/register_screen.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/cycle_strip.dart';
import 'package:entrelares_app/widgets/invite_preview_view.dart';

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

DateTime get _today {
  final now = DateTime.now();
  return DateTime.utc(now.year, now.month, now.day);
}

InvitationPreview preview({
  List<PreviewChild> children = const [PreviewChild(id: 1, firstName: 'Lia')],
  String mode = 'single',
  List<PreviewDay>? days,
}) =>
    InvitationPreview(
      familyName: 'Souza',
      inviterName: 'Ana',
      inviteeId: 3,
      inviteeName: 'Bruno',
      roleName: 'father',
      expiresAt: DateTime.utc(2026, 12, 8, 15),
      scheduleMode: mode,
      today: _today,
      horizonDays: 14,
      children: children,
      members: const [
        PreviewMember(id: 1, firstName: 'Ana', colorSlot: 1),
        PreviewMember(id: 3, firstName: 'Bruno', colorSlot: 2),
      ],
      days: days ??
          [
            for (var i = 0; i < 14; i++)
              PreviewDay(
                  date: _today.add(Duration(days: i)), profileId: i < 7 ? 1 : 3),
          ],
    );

void main() {
  final l = Localization(AppLanguage.ptBr);

  testWidgets('a caregiver invitation opens on the warm page, names first',
      (tester) async {
    final ds = reg.source()
      ..inviteInfo = _caregiverInvite
      ..invitationPreview = preview();
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);

    expect(find.byKey(const ValueKey('invite-preview')), findsOne);
    expect(find.text(l.format(KApp.invitePreviewHello, ['Bruno'])), findsOne);
    expect(find.text(l.format(KApp.invitePreviewLeadChild, ['Ana', 'Lia'])),
        findsOne);
    expect(find.text(l.format(KApp.invitePreviewYourDays, ['Bruno'])), findsOne);
    expect(find.byKey(InvitePreviewView.stripKey(0)), findsOne);
    for (final key in [
      ...InvitePreviewRules.changeKeys,
      KApp.invitePreviewSeen,
      KApp.invitePreviewFree,
    ]) {
      expect(find.text(l[key]), findsOne, reason: key);
    }
    expect(find.byType(TextField), findsNothing,
        reason: 'no field before the page is read');
  });

  testWidgets('"Aceitar e entrar" opens the form; the system back returns',
      (tester) async {
    final ds = reg.source()
      ..inviteInfo = _caregiverInvite
      ..invitationPreview = preview();
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);

    await reg.tapVisible(tester, find.byKey(InvitePreviewView.acceptKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-preview')), findsNothing);
    expect(find.widgetWithText(TextField, l[K.registerFullName]), findsOne);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-preview')), findsOne);
  });

  testWidgets('"Agora não" says the link stays valid, and leads back',
      (tester) async {
    final ds = reg.source()
      ..inviteInfo = _caregiverInvite
      ..invitationPreview = preview();
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);

    await reg.tapVisible(tester, find.byKey(InvitePreviewView.laterKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-preview-later-state')), findsOne);
    expect(find.textContaining(l[KApp.invitePreviewLaterBody].split('{0}').first),
        findsOne);

    await reg.tapVisible(tester, find.byKey(InvitePreviewLaterView.backKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-preview')), findsOne);
  });

  testWidgets('a per-child family gets one strip per child, headed by the '
      'name', (tester) async {
    final ds = reg.source()
      ..inviteInfo = _caregiverInvite
      ..invitationPreview = preview(
        mode: 'per_child',
        children: const [
          PreviewChild(id: 1, firstName: 'Lia'),
          PreviewChild(id: 2, firstName: 'Theo'),
        ],
        days: [
          PreviewDay(date: _today, childId: 1, profileId: 1),
          PreviewDay(date: _today, childId: 2, profileId: 3),
        ],
      );
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);

    expect(find.byKey(InvitePreviewView.stripKey(0)), findsOne);
    expect(find.byKey(InvitePreviewView.stripKey(1)), findsOne);
    expect(find.text(l.format(KApp.invitePreviewStripChild, ['Lia'])), findsOne);
    expect(find.text(l.format(KApp.invitePreviewStripChild, ['Theo'])), findsOne);
    expect(find.text(l.format(KApp.invitePreviewLeadChild, ['Ana', 'Lia e Theo'])),
        findsOne);
  });

  testWidgets('nothing planned: the page says nothing about a calendar',
      (tester) async {
    final ds = reg.source()
      ..inviteInfo = _caregiverInvite
      ..invitationPreview = preview(days: const []);
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);

    expect(find.byKey(const ValueKey('invite-preview')), findsOne);
    expect(find.text(l[KApp.invitePreviewCalendarTitle]), findsNothing);
    expect(find.byKey(InvitePreviewView.stripKey(0)), findsNothing);
  });

  testWidgets('no preview keeps today\'s form, and an address-bound '
      'invitation never asks for one', (tester) async {
    final ds = reg.source()..inviteInfo = _caregiverInvite;
    await reg.pumpRegister(tester, dataSource: ds, inviteToken: _token);
    expect(find.byKey(const ValueKey('invite-preview')), findsNothing);
    expect(find.widgetWithText(TextField, l[K.registerFullName]), findsOne);

    final bound = reg.source()
      ..inviteInfo = reg.invite // legacy: no placeholder
      ..invitationPreview = preview();
    await reg.pumpRegister(tester, dataSource: bound, inviteToken: _token);
    expect(bound.previewLookups, 0);
    expect(find.byKey(const ValueKey('invite-preview')), findsNothing);
  });

  testWidgets('view once and accept per tap, with a closed channel and no '
      'name', (tester) async {
    final funnel = fam.FakeFunnel();
    final ds = reg.source()
      ..inviteInfo = _caregiverInvite
      ..invitationPreview = preview();
    await reg.pumpRegister(tester,
        dataSource: ds, inviteToken: _token, analytics: funnel.service);
    await reg.tapVisible(tester, find.byKey(InvitePreviewView.acceptKey));
    await tester.pumpAndSettle();

    expect(funnel.count(AnalyticsEvents.invitePreviewView), 1);
    expect(funnel.count(AnalyticsEvents.invitePreviewAccept), 1);
    expect(funnel.dataOf(AnalyticsEvents.invitePreviewAccept), {'channel': 'android'});
    expect(funnel.payloads.toString(), isNot(contains('Bruno')));
    expect(funnel.payloads.toString(), isNot(contains(_token)));
  });

  testWidgets('with reduced motion everything is there at once, and the '
      'reader\'s own days wear the ring', (tester) async {
    final ds = reg.source()
      ..inviteInfo = _caregiverInvite
      ..invitationPreview = preview();
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: AppL10n(
        l: l,
        setLanguage: (_) async {},
        child: MaterialApp(
          home: RegisterScreen(
            dataSource: ds,
            inviteToken: _token,
            onSignIn: (_, _) async {},
            onBackToLogin: () {},
          ),
        ),
      ),
    ));
    await tester.pump(); // the invitation resolves
    await tester.pump();
    final accept = find.byKey(InvitePreviewView.acceptKey);
    expect(accept, findsOne);
    final fades = tester.widgetList<FadeTransition>(find.ancestor(
        of: accept, matching: find.byType(FadeTransition)));
    expect(fades.every((f) => f.opacity.value == 1), isTrue,
        reason: 'no block waits for an animation the reader turned off');

    // Days 7..13 are Bruno's (id 3): ringed; day 0 is Ana's: not.
    BoxDecoration? ring(int i) => tester
        .widget<Container>(find.byKey(CycleStrip.cellKey(i)))
        .foregroundDecoration as BoxDecoration?;
    expect(ring(0), isNull);
    expect(ring(7)?.border, isNotNull);
  });

  test('the learn-more link names L-54\'s page in the reader\'s language', () {
    expect(DeepLinkUrls.invitedPage(AppLanguage.ptBr),
        'https://entrelares.app/convidado');
    expect(DeepLinkUrls.invitedPage(AppLanguage.en),
        'https://entrelares.app/en/invited');
  });
}
