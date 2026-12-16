// F-137 — a solo family (one caregiver with an account) answers ONE question
// about a day: the answer rewrites the plan, and "Marcar como dia trocado"
// keeps the plan and marks the day. No request, no admin mode, no S-09
// question, in the day sheet and in the bulk sheet alike.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/screens/day_sheet.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_db_contracts/models/member.dart';

import 'bulk_edit_test.dart' show longPressDay, twoFutureDays;
import 'calendar_slice_test.dart';

const _ana = Member(
    id: 1, fullName: 'Ana Souza', colorSlot: 1, userId: 'u1', isAdmin: true);

/// A name only: no account, so nobody to ask.
const _eva = Member(id: 5, fullName: 'Eva Pendente', colorSlot: 3, roleId: 2);

final _pt = Localization(AppLanguage.ptBr);

Finder _chip(String first) => find.descendant(
    of: find.byKey(const ValueKey('solo-carer')),
    matching: find.textContaining(first));

void main() {
  Future<void> pump(WidgetTester tester, FakeCustodyDataSource ds) async {
    await tester.pumpWidget(app(ds, adminMode: AdminMode()));
    await tester.pumpAndSettle();
  }

  testWidgets('the other has the day: the plan is rewritten, with no mode, no '
      'question and no request', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
        members: [_ana, _eva], days: [row(7, dayOfMonth(day), 1)]);
    await pump(tester, ds);

    await openDayEditor(tester, day);
    expect(find.text(_pt[KApp.soloCarerLabel]), findsOneWidget);
    expect(find.text(_pt[K.editorActualParent]), findsNothing);
    expect(find.byKey(daySheetAskSwapKey), findsNothing);
    expect(find.byKey(daySheetMarkSwappedKey), findsNothing,
        reason: 'the planned carer has the day: nothing to mark');

    await tapSheet(tester, _chip('Eva'));
    expect(find.byKey(daySheetMarkSwappedKey), findsOneWidget);
    expect(find.text(_pt[KApp.editorSendRequest]), findsNothing);
    await tapSheet(tester, find.text(_pt[K.commonSave]));

    final sent = ds.updated.single;
    expect(sent.scheduledParentId, 5);
    expect(sent.actualParentId, isNull);
    expect(ds.createdSwapRequests, isEmpty);
    await settleSnack(tester);
  });

  testWidgets('marked as swapped: the plan stays and the real carer is '
      'written directly', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
        members: [_ana, _eva], days: [row(7, dayOfMonth(day), 1)]);
    await pump(tester, ds);

    await openDayEditor(tester, day);
    await tapSheet(tester, _chip('Eva'));
    await tapSheet(tester, find.byKey(daySheetMarkSwappedKey));
    await tapSheet(tester, find.text(_pt[K.commonSave]));

    final sent = ds.updated.single;
    expect(sent.scheduledParentId, 1);
    expect(sent.actualParentId, 5);
    expect(ds.createdSwapRequests, isEmpty);
    await settleSnack(tester);
  });

  testWidgets("the pending member's own day is as free, and a marked day "
      'goes back with one tap, no revert', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
        members: [_ana, _eva], days: [row(7, dayOfMonth(day), 5, actual: 1)]);
    await pump(tester, ds);

    await openDayEditor(tester, day);
    expect(
        tester
            .widget<CheckboxListTile>(find.byKey(daySheetMarkSwappedKey))
            .value,
        isTrue);
    await tapSheet(tester, _chip('Eva'));
    await tapSheet(tester, find.text(_pt[K.commonSave]));

    final sent = ds.updated.single;
    expect(sent.scheduledParentId, 5);
    expect(sent.actualParentId, isNull);
    expect(ds.revertRequests, isEmpty);
    await settleSnack(tester);
  });

  testWidgets('two accounts: the two-party sheet is untouched', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
        members: [_ana, bruno], days: [row(7, dayOfMonth(day), 1)]);
    await pump(tester, ds);
    await openDayEditor(tester, day);
    expect(find.text(_pt[KApp.soloCarerLabel]), findsNothing);
    expect(find.text(_pt[K.editorActualParent]), findsOneWidget);
    expect(find.byKey(daySheetAskSwapKey), findsOneWidget);
  });

  testWidgets('the ⋮ offers no swap request to a solo family', (tester) async {
    for (final (members, matcher) in [
      ([_ana, _eva], findsNothing),
      ([_ana, bruno], findsOneWidget),
    ]) {
      final ds = FakeCustodyDataSource(members: members, days: []);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, ds);
      await tester.tap(find.byTooltip(_pt[K.calActionsMenu]));
      await tester.pumpAndSettle();
      expect(find.byKey(CalendarScreen.askSwapMenuKey), matcher);
      await tester.tapAt(const Offset(5, 400));
      await tester.pumpAndSettle();
    }
  });

  group('bulk', () {
    Future<void> openBulk(WidgetTester tester, (int, int) days) async {
      await longPressDay(tester, days.$1);
      await longPressDay(tester, days.$2);
      await tester.tap(find.text(_pt.format(K.selectionEdit, [2])));
      await tester.pumpAndSettle();
    }

    Future<void> pick(WidgetTester tester, String name) async {
      await tapSheet(tester, find.byKey(const Key('bulkSoloCarer')));
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    testWidgets('rewrites the plan of every selected day by default',
        (tester) async {
      final days = twoFutureDays;
      if (days == null) return;
      final ds = FakeCustodyDataSource(members: [_ana, _eva], days: [
        row(7, dayOfMonth(days.$1), 1),
        row(8, dayOfMonth(days.$2), 1),
      ]);
      await pump(tester, ds);
      await openBulk(tester, days);
      expect(find.byKey(const Key('bulkAdminOffer')), findsNothing);
      expect(find.byKey(const Key('bulkActual')), findsNothing);
      await pick(tester, 'Eva Pendente');
      await tapSheet(tester, find.text(_pt[K.commonSave]));

      expect([for (final d in ds.updated) (d.scheduledParentId, d.actualParentId)],
          [(5, null), (5, null)]);
      expect(ds.createdSwapRequests, isEmpty);
      await settleSnack(tester);
    });

    testWidgets('marks them instead when asked', (tester) async {
      final days = twoFutureDays;
      if (days == null) return;
      final ds = FakeCustodyDataSource(members: [_ana, _eva], days: [
        row(7, dayOfMonth(days.$1), 1),
        row(8, dayOfMonth(days.$2), 1),
      ]);
      await pump(tester, ds);
      await openBulk(tester, days);
      await pick(tester, 'Eva Pendente');
      await tapSheet(tester, find.byKey(const Key('bulkMarkSwapped')));
      await tapSheet(tester, find.text(_pt[K.commonSave]));

      expect([for (final d in ds.updated) (d.scheduledParentId, d.actualParentId)],
          [(1, 5), (1, 5)]);
      expect(ds.createdSwapRequests, isEmpty);
      await settleSnack(tester);
    });

    testWidgets('a mixed selection starts at "keep": a note changes no plan '
        'and no mark', (tester) async {
      final days = twoFutureDays;
      if (days == null) return;
      final ds = FakeCustodyDataSource(members: [_ana, _eva], days: [
        row(7, dayOfMonth(days.$1), 5),
        row(8, dayOfMonth(days.$2), 1, actual: 5),
      ]);
      await pump(tester, ds);
      await openBulk(tester, days);
      expect(find.text(_pt[KApp.soloBulkKeep]), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Levar casaco');
      await tester.pumpAndSettle();
      await tapSheet(tester, find.text(_pt[K.commonSave]));

      expect([for (final d in ds.updated) (d.scheduledParentId, d.actualParentId)],
          [(5, null), (1, 5)]);
      expect({for (final d in ds.updated) d.notes}, {'Levar casaco'});
      await settleSnack(tester);
    });
  });
}
