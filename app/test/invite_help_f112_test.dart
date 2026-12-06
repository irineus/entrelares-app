// F-112 + U-70 + U-71 — the invitation's composer. F-112 opened it from the
// card's ⋮ and the gentle nudge with three name-less messages; U-70 makes it
// the one place an invitation leaves from, in the founder's voice: templates
// with the invited person's and the children's first names, editable, the
// link always alone on the last line, and a picture of the next days; U-71
// adds the calm tips, folded: the founder opens them only if they want.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:entrelares_db_contracts/models/app_notification.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_db_contracts/models/family_invitation.dart';
import 'package:entrelares_app/deep_link_urls.dart';
import 'package:entrelares_app/screens/family_screen.dart';
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/services/sudo_service.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/invite_days_picture.dart';
import 'package:entrelares_app/widgets/invite_help_sheet.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource;
import 'family_page_test.dart';

final _pt = Localization(AppLanguage.ptBr);

class _Sent {
  final List<Uri> whatsApp = [];
  final List<String> copied = [];
  final List<(String, int?)> shared = [];
}

/// A pending seat ("Eva Pendente") with its open link, and Lia as the child.
FakeCustodyDataSource _family({List<CareSchedule> days = const []}) {
  final ds = source(
      members: const [admin, pending], invitations: [_seatInvite()]);
  ds.children = [
    const Child(id: 1, familyId: 1, firstName: 'Lia', sortOrder: 0),
  ];
  ds.days = List.of(days);
  return ds;
}

FamilyInvitation _seatInvite() => pendingInvite(profileId: pending.id);

/// Two weeks alternating Ana and Eva from today, the family's clock.
List<CareSchedule> _twoWeeks() {
  final today = FamilyTime.today();
  return [
    for (var i = 0; i < 14; i++)
      CareSchedule(
        id: 100 + i,
        scheduleDate: today.add(Duration(days: i)),
        scheduledParentId: (i ~/ 7).isEven ? admin.id : pending.id,
      ),
  ];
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
        onShareInvite: (text, {image}) async =>
            sent.shared.add((text, image?.length)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return sent;
}

Future<void> _openFromCard(WidgetTester tester) async {
  await openMenu(tester, FamilyScreen.invitationMenuKey(_seatInvite().id));
  await tester.tap(find.text(_pt[KApp.famInviteHelpMenu]));
  await tester.pumpAndSettle();
}

String _linkOf(FamilyInvitation i) =>
    InviteFormRules.inviteLink(DeepLinkUrls.webOrigin, i.token);

String _field(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(InviteHelpSheet.fieldKey))
    .controller!
    .text;

Finder _sheetButton(String label) => find.descendant(
    of: find.byType(InviteHelpSheet), matching: find.text(label));

void main() {
  testWidgets('the card ⋮ opens the composer with names; WhatsApp gets the '
      'text and the link alone on the last line', (tester) async {
    final funnel = FakeFunnel();
    final sent = await _pump(tester, _family(), funnel: funnel);
    await _openFromCard(tester);

    expect(find.text(_pt.format(KApp.inviteHelpTitleNamed, ['Eva'])),
        findsOneWidget);
    for (final m in InviteHelpRules.all) {
      expect(find.byKey(InviteHelpSheet.chipKey(m.id)), findsOneWidget);
    }
    // The first template, with the seat's FIRST name and the child's.
    final draft = _field(tester);
    expect(draft, startsWith('Oi, Eva. '));
    expect(draft, contains(_pt.format(KApp.inviteHelpMsgShort, ['Lia'])));
    expect(draft, isNot(contains('http')),
        reason: 'the link is never in the editable text');
    expect(draft, isNot(contains('Pendente')),
        reason: 'only the first name leaves');

    await tester.tap(_sheetButton(_pt[KApp.inviteHelpWhatsApp]));
    await tester.pumpAndSettle();
    expect(sent.whatsApp, hasLength(1));
    expect(sent.whatsApp.single.host, 'wa.me');
    expect(sent.whatsApp.single.queryParameters['text'],
        '$draft\n${_linkOf(_seatInvite())}');

    expect(funnel.dataOf(AnalyticsEvents.inviteHelpOpen), {'source': 'card'});
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpSend), {
      'channel': 'whatsapp',
      'template': 'short',
      'image': 'no',
      'edited': 'no',
    });
  });

  testWidgets('an edited message is what leaves, the link still last',
      (tester) async {
    final funnel = FakeFunnel();
    final sent = await _pump(tester, _family(), funnel: funnel);
    await _openFromCard(tester);

    await tester.enterText(
        find.byKey(InviteHelpSheet.fieldKey), 'Eva, olha o calendário da Lia');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(InviteHelpSheet.copyKey));
    await tester.tap(find.byKey(InviteHelpSheet.copyKey));
    await tester.pumpAndSettle();

    expect(sent.copied,
        ['Eva, olha o calendário da Lia\n${_linkOf(_seatInvite())}']);
    expect(find.text(_pt[KApp.inviteHelpCopied]), findsOneWidget);
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpSend)?['edited'], 'yes');
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpSend)?['channel'], 'copy');
  });

  testWidgets('a chip puts its template in the field', (tester) async {
    await _pump(tester, _family());
    await _openFromCard(tester);

    await tester.tap(find.byKey(InviteHelpSheet.chipKey('steps')));
    await tester.pumpAndSettle();
    expect(_field(tester),
        'Oi, Eva. ${_pt.format(KApp.inviteHelpMsgSteps, ['Lia'])}');
    await tester.tap(find.byKey(InviteHelpSheet.chipKey('child')));
    await tester.pumpAndSettle();
    expect(_field(tester), contains('quem fica com Lia em cada dia'));
  });

  testWidgets('with days planned, "Enviar com a imagem" sends the picture; '
      'turned off, the buttons go back to Compartilhar / Enviar pelo WhatsApp '
      'and the text leaves alone (U-73)', (tester) async {
    final funnel = FakeFunnel();
    final sent =
        await _pump(tester, _family(days: _twoWeeks()), funnel: funnel);
    await _openFromCard(tester);

    expect(find.byKey(InviteHelpSheet.pictureKey), findsOneWidget);
    expect(find.byKey(InviteDaysPicture.stripKey(0)), findsOneWidget);
    // The legend says first names only.
    final legend = find.byKey(InviteDaysPicture.legendKey);
    expect(find.descendant(of: legend, matching: find.text('Ana')), findsOne);
    expect(find.descendant(of: legend, matching: find.text('Eva')), findsOne);
    expect(
        find.descendant(
            of: find.byType(InviteHelpSheet),
            matching: find.textContaining('Souza')),
        findsNothing);
    expect(find.text(_pt.format(KApp.inviteHelpImageTitle, ['Lia'])),
        findsOneWidget);
    // The window as dates — weekday letters alone do not say which week.
    final today = FamilyTime.today();
    expect(
        find.text(_pt.format(KApp.inviteHelpImageRange, [
          _pt.formatDateShort(today),
          _pt.formatDateShort(today.add(const Duration(days: 13))),
        ])),
        findsOneWidget);
    // Planned: the "plan first" tip has nothing to say.
    expect(find.text(_pt[KApp.inviteTipPlanFirst]), findsNothing);

    // U-73: the picture on — the pinned row says what each button carries.
    expect(_sheetButton(_pt[KApp.commonShare]), findsNothing);
    expect(_sheetButton(_pt[KApp.shareTextOnlyWhatsApp]), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(_sheetButton(_pt[KApp.shareWithImage]));
      for (var i = 0; i < 50 && sent.shared.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(sent.shared, hasLength(1));
    expect(sent.shared.single.$1, endsWith('\n${_linkOf(_seatInvite())}'));
    expect(sent.shared.single.$2, isNotNull,
        reason: 'the PNG of the thumbnail goes along');
    expect(sent.shared.single.$2, greaterThan(0));
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpSend)?['image'], 'yes');
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpSend)?['channel'], 'share');

    await tester.ensureVisible(find.byKey(InviteHelpSheet.imageToggleKey));
    await tester.tap(find.byKey(InviteHelpSheet.imageToggleKey));
    await tester.pumpAndSettle();
    expect(_sheetButton(_pt[KApp.shareWithImage]), findsNothing);
    expect(_sheetButton(_pt[KApp.inviteHelpWhatsApp]), findsOneWidget);
    await tester.tap(_sheetButton(_pt[KApp.commonShare]));
    await tester.pumpAndSettle();
    expect(sent.shared, hasLength(2));
    expect(sent.shared.last.$2, isNull);
  });

  testWidgets('nothing planned: no picture, and the tips say plan first',
      (tester) async {
    await _pump(tester, _family());
    await _openFromCard(tester);
    expect(find.byKey(InviteHelpSheet.pictureKey), findsNothing);
    expect(find.byKey(InviteHelpSheet.imageToggleKey), findsNothing);
    await tester.ensureVisible(find.text(_pt[KApp.inviteTipsTitle]));
    await tester.tap(find.text(_pt[KApp.inviteTipsTitle]));
    await tester.pumpAndSettle();
    expect(find.text(_pt[KApp.inviteTipPlanFirst]), findsOneWidget);
  });

  testWidgets('the tips open folded, always; one tap unfolds them',
      (tester) async {
    await _pump(tester, _family());
    await _openFromCard(tester);
    expect(find.text(_pt[KApp.inviteTipsTitle]), findsOneWidget);
    expect(find.text(_pt[KApp.inviteTipIfNot]), findsNothing);

    await tester.ensureVisible(find.text(_pt[KApp.inviteTipsTitle]));
    await tester.tap(find.text(_pt[KApp.inviteTipsTitle]));
    await tester.pumpAndSettle();
    expect(find.text(_pt.format(KApp.inviteTipChild, ['Lia'])), findsOneWidget);
    expect(find.text(_pt[KApp.inviteTipIfNot]), findsOneWidget);
  });

  testWidgets('an expired card offers no help — there is no link to send',
      (tester) async {
    final invite = expiredInvite();
    await _pump(tester, source(members: const [admin], invitations: [invite]));
    await openMenu(tester, FamilyScreen.invitationMenuKey(invite.id));
    expect(find.text(_pt[KApp.famInviteHelpMenu]), findsNothing);
  });

  testWidgets('the nudge route opens the composer by itself; "opened" leads '
      'with how to join, the tips still folded', (tester) async {
    final funnel = FakeFunnel();
    await _pump(tester, _family(),
        helpId: _seatInvite().id,
        helpKind: 'opened',
        funnel: funnel);

    expect(find.text(_pt.format(KApp.inviteHelpTitleNamed, ['Eva'])),
        findsOneWidget);
    expect(_field(tester), contains(_pt.format(KApp.inviteHelpMsgSteps, ['Lia'])));
    final steps = tester.getTopLeft(find.byKey(InviteHelpSheet.chipKey('steps')));
    final short = tester.getTopLeft(find.byKey(InviteHelpSheet.chipKey('short')));
    expect(steps.dx, lessThan(short.dx));
    expect(find.text(_pt[KApp.inviteTipIfNot]), findsNothing);
    expect(funnel.dataOf(AnalyticsEvents.inviteHelpOpen), {'source': 'push'});
  });

  testWidgets('"not_opened" leads with the short message', (tester) async {
    await _pump(tester, _family(),
        helpId: _seatInvite().id, helpKind: 'not_opened');
    expect(_field(tester), contains(_pt.format(KApp.inviteHelpMsgShort, ['Lia'])));
  });

  testWidgets('a route to an invitation no longer open opens nothing',
      (tester) async {
    await _pump(tester, _family(), helpId: 999, helpKind: 'opened');
    expect(find.byType(InviteHelpSheet), findsNothing);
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

  // U-70 follow-up (owner, 03/12/2026): the composer opening unasked right
  // after an e-mailed invitation made the founder wonder whether it had left.
  // The e-mail now says so first; the composer is "Mandar também".
  group('after inviting with an e-mail', () {
    FakeCustodyDataSource linkOn() => source(
        plan: 'premium', settings: const {'feature.invite_link': 'true'});

    Future<void> invite(WidgetTester tester) async {
      await enterInviteName(tester, _pt);
      await tester.enterText(
          find.widgetWithText(TextField, _pt[K.commonEmail]),
          'vovo@example.com');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mãe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_pt[K.famSendInvite]));
      await tester.pumpAndSettle();
    }

    testWidgets('the sheet says it left, to whom, and "Agora não" ends there',
        (tester) async {
      final ds = linkOn();
      await _pump(tester, ds);
      await invite(tester);

      expect(ds.mailedInvitations, [42]);
      expect(find.byKey(FamilyScreen.inviteMailedSheetKey), findsOne);
      expect(find.text(_pt[KApp.inviteMailedTitle]), findsOne);
      expect(
          find.text(_pt.format(KApp.inviteMailedTo, ['vovo@example.com'])),
          findsOne);
      expect(find.text(_pt[KApp.inviteMailedAlso]), findsOne);
      expect(find.byType(InviteHelpSheet), findsNothing,
          reason: 'the composer is an offer, not the next screen');

      await tester.tap(find.text(_pt[KApp.inviteMailedLater]));
      await tester.pumpAndSettle();
      expect(find.byKey(FamilyScreen.inviteMailedSheetKey), findsNothing);
      expect(find.byType(InviteHelpSheet), findsNothing);
      expect(find.text(_pt[K.famInviteEmailSent]), findsNothing,
          reason: 'one message, not two: the sheet replaced the snack');
    });

    testWidgets('"Mandar também" opens the composer for that invitation',
        (tester) async {
      final ds = linkOn();
      await _pump(tester, ds);
      await invite(tester);

      await tester.tap(find.text(_pt[KApp.inviteMailedShare]));
      await tester.pumpAndSettle();
      expect(find.byKey(FamilyScreen.inviteMailedSheetKey), findsNothing);
      expect(find.byType(InviteHelpSheet), findsOne);
      expect(find.text(_pt[KApp.inviteHelpIntro]), findsOne);
      expect(find.textContaining('born-0000-0000-0000-000000000042'),
          findsOne,
          reason: 'the composer carries the invitation just created');
    });

    testWidgets('an e-mail that failed opens the composer right away',
        (tester) async {
      final ds = linkOn()..inviteEmailSucceeds = false;
      await _pump(tester, ds);
      await invite(tester);

      expect(find.byKey(FamilyScreen.inviteMailedSheetKey), findsNothing);
      expect(find.byType(InviteHelpSheet), findsOne,
          reason: 'without the e-mail the link is the only way there');
    });
  });
}
