// F-112 — "Ajudar a entender o convite": ready-made messages for the invited
// person, each sent on WhatsApp or copied, with THIS invitation's link. The
// sheet opens from the invitation card's ⋮ and, through `/family?help=<id>`,
// from the gentle nudge's tap; an "opened" nudge leads with how to join.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:entrelares_db_contracts/models/app_notification.dart';
import 'package:entrelares_db_contracts/models/family_invitation.dart';
import 'package:entrelares_app/deep_link_urls.dart';
import 'package:entrelares_app/screens/family_screen.dart';
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/services/sudo_service.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/invite_help_sheet.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource;
import 'family_page_test.dart';

final _pt = Localization(AppLanguage.ptBr);

class _Sent {
  final List<Uri> whatsApp = [];
  final List<String> copied = [];
}

Future<_Sent> _pump(
  WidgetTester tester,
  FakeCustodyDataSource ds, {
  int? helpId,
  String? helpKind,
  FakeFunnel? funnel,
}) async {
  final sent = _Sent();
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(AppL10n(
    l: _pt,
    setLanguage: (_) async {},
    child: MaterialApp(
      home: FamilyScreen(
        dataSource: ds,
        adminMode: AdminMode(),
        sudo: SudoService(ds),
        analytics: funnel?.service,
        inviteHelpId: helpId,
        inviteHelpKind: helpKind,
        onOpenWhatsApp: (uri) async => sent.whatsApp.add(uri),
        onCopyText: (text) async => sent.copied.add(text),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return sent;
}

String _linkOf(FamilyInvitation i) =>
    InviteFormRules.inviteLink(DeepLinkUrls.webOrigin, i.token);

void main() {
  testWidgets('the card ⋮ opens the sheet; WhatsApp gets message + link',
      (tester) async {
    final invite = pendingInvite();
    final funnel = FakeFunnel();
    final sent = await _pump(
        tester, source(members: const [admin], invitations: [invite]),
        funnel: funnel);

    await openMenu(tester, FamilyScreen.invitationMenuKey(invite.id));
    await tester.tap(find.text(_pt[KApp.famInviteHelpMenu]));
    await tester.pumpAndSettle();

    expect(find.text(_pt[KApp.inviteHelpTitle]), findsOneWidget);
    expect(find.text(_pt[KApp.inviteHelpIntro]), findsOneWidget);
    for (final m in InviteHelpRules.all) {
      expect(find.byKey(InviteHelpSheet.messageKey(m.id)), findsOneWidget);
    }

    // Opened from the card, "Como entrar" comes last — scroll to it.
    await tester.ensureVisible(find.byKey(InviteHelpSheet.whatsAppKey('steps')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(InviteHelpSheet.whatsAppKey('steps')));
    await tester.pumpAndSettle();
    expect(sent.whatsApp, hasLength(1));
    final text = sent.whatsApp.single.queryParameters['text']!;
    expect(sent.whatsApp.single.host, 'wa.me');
    expect(text, startsWith(_pt[KApp.inviteHelpMsgSteps]));
    expect(text, endsWith('\n${_linkOf(invite)}'));

    expect(funnel.dataOf(AnalyticsEvents.inviteHelpOpen), {'source': 'card'});
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpSend),
        {'channel': 'whatsapp', 'template': 'steps'});
  });

  testWidgets('"Copiar" copies the whole message, link last', (tester) async {
    final invite = pendingInvite();
    final sent = await _pump(
        tester, source(members: const [admin], invitations: [invite]));
    await openMenu(tester, FamilyScreen.invitationMenuKey(invite.id));
    await tester.tap(find.text(_pt[KApp.famInviteHelpMenu]));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(InviteHelpSheet.copyKey('calendar')));
    await tester.pumpAndSettle();
    expect(sent.copied, [
      InviteFormRules.inviteShareMessage(
          _pt[KApp.inviteHelpMsgPurposeCalendar], _linkOf(invite))
    ]);
    expect(find.text(_pt[KApp.inviteHelpCopied]), findsOneWidget);
  });

  testWidgets('an expired card offers no help — there is no link to send',
      (tester) async {
    final invite = expiredInvite();
    await _pump(tester, source(members: const [admin], invitations: [invite]));
    await openMenu(tester, FamilyScreen.invitationMenuKey(invite.id));
    expect(find.text(_pt[KApp.famInviteHelpMenu]), findsNothing);
  });

  testWidgets('the nudge route opens the sheet by itself, "opened" leads with '
      'how to join', (tester) async {
    final invite = pendingInvite();
    final funnel = FakeFunnel();
    await _pump(tester, source(members: const [admin], invitations: [invite]),
        helpId: invite.id, helpKind: 'opened', funnel: funnel);

    expect(find.text(_pt[KApp.inviteHelpTitle]), findsOneWidget);
    final steps = tester.getTopLeft(find.text(_pt[KApp.inviteHelpStepsHeading]));
    final purpose =
        tester.getTopLeft(find.text(_pt[KApp.inviteHelpPurposeHeading]));
    expect(steps.dy, lessThan(purpose.dy));
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpOpen), {'source': 'push'});
  });

  testWidgets('"not_opened" leads with what the invitation is for',
      (tester) async {
    final invite = pendingInvite();
    await _pump(tester, source(members: const [admin], invitations: [invite]),
        helpId: invite.id, helpKind: 'not_opened');
    final steps = tester.getTopLeft(find.text(_pt[KApp.inviteHelpStepsHeading]));
    final purpose =
        tester.getTopLeft(find.text(_pt[KApp.inviteHelpPurposeHeading]));
    expect(purpose.dy, lessThan(steps.dy));
  });

  testWidgets('a route to an invitation no longer open opens nothing',
      (tester) async {
    await _pump(tester,
        source(members: const [admin], invitations: [pendingInvite()]),
        helpId: 999, helpKind: 'opened');
    expect(find.text(_pt[KApp.inviteHelpTitle]), findsNothing);
  });

  group('the nudge row in Notificações', () {
    AppNotification row(int id, String kind, Map<String, dynamic> extra) =>
        AppNotification(
          id: id,
          recipientProfileId: admin.id,
          type: 'invitation_nudge',
          title: 'stored',
          message: 'stored',
          params: {'kind': kind, 'name': 'Bruno Lima', ...extra},
          createdAt: DateTime.now().toIso8601String(),
        );

    Future<(List<(int, String?)>, int)> pumpRow(
        WidgetTester tester, AppNotification n) async {
      final help = <(int, String?)>[];
      var family = 0;
      final ds = FakeCustodyDataSource(members: [admin], days: [])
        ..notifications = [n];
      await tester.pumpWidget(AppL10n(
        l: _pt,
        setLanguage: (_) async {},
        child: MaterialApp(
          home: NotificationsScreen(
            dataSource: ds,
            badge: NotificationBadge(ds),
            onOpenFamily: () => family++,
            onOpenInviteHelp: (id, kind) => help.add((id, kind)),
            landing: NotificationLanding.history,
            landingNonce: '1',
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(NotificationsScreen.familyActionKey(n.id)));
      await tester.pumpAndSettle();
      return (help, family);
    }

    testWidgets('an open invitation\'s nudge offers the ready-made messages',
        (tester) async {
      final (help, family) =
          await pumpRow(tester, row(41, 'opened', {'invitation_id': 7}));
      expect(find.text(_pt[KApp.notifInviteHelpAction]), findsOneWidget);
      expect(help, [(7, 'opened')]);
      expect(family, 0);
    });

    testWidgets('a pending member never invited opens Família to invite',
        (tester) async {
      final (help, family) =
          await pumpRow(tester, row(42, 'no_invite', {'profile_id': 9}));
      expect(find.text(_pt[KApp.notifSendInviteAction]), findsOneWidget);
      expect(help, isEmpty);
      expect(family, 1);
    });
  });
}
