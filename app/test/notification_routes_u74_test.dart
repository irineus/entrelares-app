// U-74 (T-118 audit) — outcome notifications lead somewhere.
//
// In "Todas", a row whose outcome is final offers the place it is about:
// - a swap or revert outcome, and an automatic approval, open the day
//   ("Ver o dia"); a batch of approvals (no single day) offers nothing;
// - a relato or a reply to one opens the day on its relatos ("Ver o relato");
// - somebody joining or coming back opens THEIR profile ("Ver o perfil"),
//   or the Família for a row written before the id rode along;
// - the admin changing my role opens my own profile ("Ver meu perfil").
// The push side is PushRouting's, in core, with the service-worker mirror.
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/app_notification.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'calendar_slice_test.dart';

final _pt = Localization(AppLanguage.ptBr);

AppNotification _row(int id, String type, Map<String, dynamic> params) =>
    AppNotification(
      id: id,
      recipientProfileId: ana.id,
      type: type,
      title: 'stored title $id',
      message: 'stored $id',
      params: params,
      createdAt: DateTime.now().toIso8601String(),
    );

class _Opened {
  final days = <DateTime>[];
  final accountDays = <DateTime>[];
  final members = <int?>[];
  var ownProfile = 0;
}

Future<_Opened> _pump(WidgetTester tester, List<AppNotification> rows) async {
  final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
    ..notifications = rows;
  final opened = _Opened();
  await tester.pumpWidget(AppL10n(
    l: _pt,
    setLanguage: (_) async {},
    child: MaterialApp(
      home: NotificationsScreen(
        dataSource: ds,
        badge: NotificationBadge(ds),
        onOpenDay: opened.days.add,
        onOpenDayAccounts: opened.accountDays.add,
        onOpenMember: opened.members.add,
        onOpenOwnProfile: () => opened.ownProfile++,
        landing: NotificationLanding.history,
        landingNonce: '1',
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  testWidgets('a swap outcome opens its day', (tester) async {
    final opened = await _pump(tester, [
      _row(61, 'swap_approved', {'date': '2026-10-12', 'name': 'Bruno'}),
    ]);
    expect(find.text(_pt[KApp.notifAgendaSeeDay]), findsOneWidget);
    await tester.tap(find.byKey(NotificationsScreen.agendaActionKey(61)));
    await tester.pumpAndSettle();
    expect(opened.days, [DateTime(2026, 10, 12)]);
    expect(opened.accountDays, isEmpty);
  });

  testWidgets('a revert outcome and an automatic approval open their day',
      (tester) async {
    final opened = await _pump(tester, [
      _row(62, 'revert_rejected', {'date': '2026-10-13', 'name': 'Bruno'}),
      _row(63, 'auto_approved', {'date': '2026-10-14'}),
    ]);
    await tester.tap(find.byKey(NotificationsScreen.agendaActionKey(62)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(NotificationsScreen.agendaActionKey(63)));
    await tester.pumpAndSettle();
    expect(opened.days, [DateTime(2026, 10, 13), DateTime(2026, 10, 14)]);
  });

  testWidgets('a batch of automatic approvals (no single day) offers nothing',
      (tester) async {
    await _pump(tester, [
      _row(64, 'auto_approved',
          {'kind': 'batch', 'from': '2026-10-01', 'to': '2026-10-05'}),
    ]);
    expect(find.byKey(NotificationsScreen.agendaActionKey(64)), findsNothing);
    expect(find.text(_pt[KApp.notifAgendaSeeDay]), findsNothing);
  });

  testWidgets('a relato and a reply open the day on its relatos',
      (tester) async {
    final opened = await _pump(tester, [
      _row(71, 'day_account', {'date': '2026-10-10', 'name': 'Bruno'}),
      _row(72, 'day_account_reply', {'date': '2026-10-11', 'name': 'Bruno'}),
    ]);
    expect(find.text(_pt[KApp.dayAccountNotifSee]), findsNWidgets(2));
    expect(find.byKey(NotificationsScreen.agendaActionKey(71)), findsNothing);
    await tester.tap(find.byKey(NotificationsScreen.dayAccountActionKey(71)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(NotificationsScreen.dayAccountActionKey(72)));
    await tester.pumpAndSettle();
    expect(opened.accountDays, [DateTime(2026, 10, 10), DateTime(2026, 10, 11)]);
    expect(opened.days, isEmpty);
  });

  testWidgets('a member who joined or came back opens their profile',
      (tester) async {
    final opened = await _pump(tester, [
      _row(81, 'member_joined', {'name': 'Bruno', 'profile_id': bruno.id}),
      _row(82, 'member_returned', {'name': 'Bruno', 'profile_id': '${bruno.id}'}),
    ]);
    expect(find.text(_pt[KApp.notifSeeMemberProfile]), findsNWidgets(2));
    await tester.tap(find.byKey(NotificationsScreen.profileActionKey(81)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(NotificationsScreen.profileActionKey(82)));
    await tester.pumpAndSettle();
    expect(opened.members, [bruno.id, bruno.id]);
  });

  testWidgets('an older member row (no id) still leads — to the Família',
      (tester) async {
    final opened = await _pump(tester, [
      _row(83, 'member_joined', {'name': 'Bruno'}),
    ]);
    await tester.tap(find.byKey(NotificationsScreen.profileActionKey(83)));
    await tester.pumpAndSettle();
    expect(opened.members, [null]);
    expect(PushRouting.memberLocation(opened.members.single), '/family');
  });

  testWidgets('the admin changing my role opens my own profile',
      (tester) async {
    final opened = await _pump(tester, [
      _row(91, 'admin_changed', {'granted': true, 'name': 'Bruno'}),
    ]);
    expect(find.text(_pt[KApp.notifSeeOwnProfile]), findsOneWidget);
    await tester.tap(find.byKey(NotificationsScreen.profileActionKey(91)));
    await tester.pumpAndSettle();
    expect(opened.ownProfile, 1);
  });
}
