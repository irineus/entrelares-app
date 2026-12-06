// F-118 — "Aprovar os N pedidos" on "Para você" (owner, 06/12/2026): the
// door only with two or more open requests waiting for me, never for a viewer
// or offline; the confirmation lists every day as it will be after approving
// (F-115's mirror, the reader as "você"); one call with the ids the reader
// saw; a request answered in between is skipped and reported.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/services/connectivity_status.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';

import 'calendar_slice_test.dart';
import 'notifications_test.dart' show notifApp;

final pt = Localization(AppLanguage.ptBr);

// Ana (1) is the reader; Bruno (2) asked.
final _d1 = DateTime(2030, 1, 12); // a Saturday
final _d2 = DateTime(2030, 1, 13);
final _d3 = DateTime(2030, 1, 15);

SwapRequest _req(int id, DateTime date,
        {int? scheduleId,
        int proposed = 2,
        int target = 1,
        String status = 'pending'}) =>
    SwapRequest.fromJson({
      'id': id,
      'schedule_date': CareSchedule.isoDate(date),
      'schedule_id': scheduleId,
      'requesting_profile_id': 2,
      'target_profile_id': target,
      'proposed_actual_parent_id': proposed,
      'status': status,
    });

Finder get _door => find.byKey(NotificationsScreen.approveAllKey);

Future<void> _open(WidgetTester tester, FakeCustodyDataSource ds,
    {ConnectivityStatus? connectivity}) async {
  final badge = NotificationBadge(ds);
  await tester.pumpWidget(connectivity == null
      ? notifApp(ds, badge)
      : AppL10n(
          l: pt,
          setLanguage: (_) async {},
          child: MaterialApp(
            home: NotificationsScreen(
                dataSource: ds, badge: badge, connectivity: connectivity),
          ),
        ));
  await tester.pumpAndSettle();
}

void main() {
  group('the door', () {
    testWidgets('two open requests for me: "Aprovar os 2 pedidos"',
        (tester) async {
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..pendingForMe = [_req(10, _d2), _req(11, _d1)];
      await _open(tester, ds);
      expect(_door, findsOneWidget);
      expect(find.text(pt.format(KApp.approveAllAction, [2])), findsOneWidget);
    });

    testWidgets('one request has its own Aprovar — no door', (tester) async {
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..pendingForMe = [_req(10, _d1)];
      await _open(tester, ds);
      expect(_door, findsNothing);
      expect(find.byKey(const ValueKey('swap-request-approve-10')),
          findsOneWidget);
    });

    testWidgets('a viewer approves nothing (F-50)', (tester) async {
      const viewer = Member(
          id: 1,
          fullName: 'Ana Souza',
          colorSlot: 1,
          userId: 'u1',
          membershipType: 'viewer');
      final ds = FakeCustodyDataSource(members: [viewer, bruno], days: [])
        ..pendingForMe = [_req(10, _d1), _req(11, _d2)];
      await _open(tester, ds);
      expect(_door, findsNothing);
    });

    testWidgets('offline: no door', (tester) async {
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..pendingForMe = [_req(10, _d1), _req(11, _d2)];
      final connectivity = ConnectivityStatus()..lostServer();
      await _open(tester, ds, connectivity: connectivity);
      expect(_door, findsNothing);
    });
  });

  testWidgets('the confirmation lists each day as it will be, and one call '
      'carries the ids in date order and the note', (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: [
      // Ana's Saturday: approving gives it to Bruno.
      row(70, _d1, ana.id),
      // Bruno's Sunday, swapped to Ana: the revert gives it back to Bruno.
      row(71, _d2, bruno.id, actual: ana.id),
    ])
      ..pendingForMe = [
        _req(11, _d2, scheduleId: 71, status: 'revert_pending'),
        _req(10, _d1, scheduleId: 70),
      ];
    await _open(tester, ds);
    await tester.tap(_door);
    await tester.pumpAndSettle();

    expect(find.text(pt.format(KApp.approveAllTitle, [2])), findsOneWidget);
    expect(find.text('sáb, 12/01 — fica com Bruno'), findsOneWidget);
    expect(find.text('dom, 13/01 — volta para Bruno, como planejado'),
        findsOneWidget);

    await tester.enterText(find.byType(TextField), 'combinado');
    ds.pendingForMe = [];
    await tester.tap(find.widgetWithText(
        FilledButton, pt.format(KApp.approveAllAction, [2])).last);
    await tester.pumpAndSettle();

    expect(ds.approvedBatches.single.ids, [10, 11]);
    expect(ds.approvedBatches.single.note, 'combinado');
    expect(ds.approvedSwaps, isEmpty, reason: 'not N single calls');
    expect(find.text('2 pedidos aprovados.'), findsOneWidget);
    expect(_door, findsNothing);
  });

  testWidgets('the reader keeping a day reads "fica com você"', (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: [
      row(70, _d1, bruno.id),
      row(72, _d3, bruno.id),
    ])
      ..pendingForMe = [
        _req(10, _d1, scheduleId: 70, proposed: 1),
        _req(12, _d3, scheduleId: 72, proposed: 1),
      ];
    await _open(tester, ds);
    await tester.tap(_door);
    await tester.pumpAndSettle();
    expect(find.text('sáb, 12/01 — fica com você'), findsOneWidget);
    expect(find.text('ter, 15/01 — fica com você'), findsOneWidget);
  });

  testWidgets('pula e informa: a request answered in between is reported',
      (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
      ..pendingForMe = [_req(10, _d1), _req(11, _d2), _req(12, _d3)]
      ..alreadyAnswered = {12};
    await _open(tester, ds);
    await tester.tap(_door);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(
        FilledButton, pt.format(KApp.approveAllAction, [3])).last);
    await tester.pumpAndSettle();
    expect(
        find.text(
            '2 pedidos aprovados. Outro já tinha sido respondido ou cancelado.'),
        findsOneWidget);
  });

  testWidgets('Cancelar approves nothing', (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
      ..pendingForMe = [_req(10, _d1), _req(11, _d2)];
    await _open(tester, ds);
    await tester.tap(_door);
    await tester.pumpAndSettle();
    await tester.tap(find.text(pt[K.commonCancel]));
    await tester.pumpAndSettle();
    expect(ds.approvedBatches, isEmpty);
    expect(_door, findsOneWidget);
  });

  testWidgets('a refused call stays in the sheet, in the server\'s words',
      (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
      ..pendingForMe = [_req(10, _d1), _req(11, _d2)];
    await _open(tester, ds);
    await tester.tap(_door);
    await tester.pumpAndSettle();
    ds.throwOnWrite = Exception('{"code":"42501","message":'
        '"Só quem recebeu a solicitação pode respondê-la."}');
    await tester.tap(find.widgetWithText(
        FilledButton, pt.format(KApp.approveAllAction, [2])).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Só quem recebeu'), findsOneWidget);
    expect(find.text(pt.format(KApp.approveAllTitle, [2])), findsOneWidget,
        reason: 'the sheet is still open');
  });
}
