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
import 'wizard_test.dart' show answerNoFixedTime, generate, openWizard;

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

  group('no admin mode (PR 2)', () {
    testWidgets('the shield and its menu item are gone, "Limpar mês" stays',
        (tester) async {
      final ds = FakeCustodyDataSource(members: [_ana, _eva], days: []);
      await pump(tester, ds);
      expect(find.byTooltip(_pt[K.navAdminEnter]), findsNothing);
      await tester.tap(find.byTooltip(_pt[K.calActionsMenu]));
      await tester.pumpAndSettle();
      expect(find.text(_pt[K.navAdminEnter]), findsNothing);
      expect(find.text(_pt[K.calClearMonth]), findsOneWidget);
    });

    testWidgets('"Limpar dia" asks once — about the deletion, not the mode',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [_ana, _eva], days: [row(7, dayOfMonth(day), 1)]);
      await pump(tester, ds);
      await openDayEditor(tester, day);
      await tapSheet(tester, find.text(_pt[K.editorClearDay]));
      expect(find.text(_pt[KApp.editorClearDayConfirm]), findsOneWidget);
      expect(ds.deleted, isEmpty);
      await tapSheet(tester, find.text(_pt[K.editorClearDay]).first);
      expect(ds.deleted, [7]);
      await settleSnack(tester);
    });

    testWidgets('"Limpar mês" goes straight to its own question and counts '
        'the marked day', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [_ana, _eva], days: [row(7, dayOfMonth(day), 1, actual: 5)]);
      await pump(tester, ds);
      await tester.tap(find.byTooltip(_pt[K.calActionsMenu]));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_pt[K.calClearMonth]));
      await tester.pumpAndSettle();
      expect(find.text(_pt[K.calClearMonthTitle]), findsOneWidget);
      expect(find.textContaining('mesmo se marcado como trocado'),
          findsOneWidget);
      expect(ds.clearedRanges, isEmpty);
      await tester.tap(find.text(_pt[K.bulkYesDelete]));
      await tester.pumpAndSettle();
      expect(ds.clearedRanges, hasLength(1));
      await settleSnack(tester);
    });

    testWidgets('the wizard replaces with no mode, and still asks before '
        'rewriting', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [_ana, _eva], days: [row(7, dayOfMonth(day), 1, actual: 5)]);
      await pump(tester, ds);
      await openWizard(tester);
      final box = find.byKey(const Key('wizReplaceExisting'));
      await tapSheet(tester, box);
      expect(tester.widget<Checkbox>(box).value, isTrue);
      expect(find.text(_pt[KApp.soloWizReplaceHint]), findsOneWidget);
      await answerNoFixedTime(tester);
      await generate(tester);
      expect(find.text(_pt.format(K.bulkOverwriteWarningOne, [1])),
          findsOneWidget,
          reason: 'the marked day is counted: nothing spares it');
      expect(ds.replacedRanges, isEmpty);
      await tapSheet(tester, find.text(_pt[K.editorYesChange]));
      expect(ds.replacedRanges, hasLength(1));
    });

    testWidgets('a past day opens in its summary and is corrected with no '
        'mode and no request', (tester) async {
      final day = today.day == 1 ? null : today.day - 1;
      if (day == null) return;
      final mode = AdminMode();
      final ds = FakeCustodyDataSource(
          members: [_ana, _eva], days: [row(7, dayOfMonth(day), 1)]);
      await tester.pumpWidget(app(ds, adminMode: mode));
      await tester.pumpAndSettle();
      await openDay(tester, day);
      await tapSheet(tester, find.byKey(daySheetCorrectPlanKey));
      expect(find.text(_pt[K.editorAdminOverride]), findsNothing);
      await tapSheet(tester, _chip('Eva'));
      await tapSheet(tester, find.byKey(daySheetMarkSwappedKey));
      await tapSheet(tester, find.text(_pt[K.commonSave]));

      final sent = ds.updated.single;
      expect((sent.scheduledParentId, sent.actualParentId), (1, 5));
      expect(mode.isActive, isFalse);
      expect(ds.createdSwapRequests, isEmpty);
      await settleSnack(tester);
    });

    testWidgets('in bulk, "Limpar dias" takes the marked day too',
        (tester) async {
      final days = twoFutureDays;
      if (days == null) return;
      final ds = FakeCustodyDataSource(members: [_ana, _eva], days: [
        row(7, dayOfMonth(days.$1), 1),
        row(8, dayOfMonth(days.$2), 1, actual: 5),
      ]);
      await pump(tester, ds);
      await longPressDay(tester, days.$1);
      await longPressDay(tester, days.$2);
      await tester.tap(find.text(_pt.format(K.selectionEdit, [2])));
      await tester.pumpAndSettle();
      await tapSheet(tester, find.text(_pt[K.bulkClearDaysAction]));
      expect(find.text(_pt[K.bulkDeleteAllWarning]), findsOneWidget);
      await tapSheet(tester, find.text(_pt[K.bulkYesDelete]));
      expect(ds.deleted, unorderedEquals([7, 8]));
      await settleSnack(tester);
    });

    testWidgets('in bulk, a past day beyond the free window is skipped, not '
        'refused halfway', (tester) async {
      if (today.day < 10) return;
      final ds = FakeCustodyDataSource(members: [_ana, _eva], days: [
        row(7, dayOfMonth(1), 1),
        row(8, dayOfMonth(today.day - 1), 1),
      ]);
      await pump(tester, ds);
      await longPressDay(tester, 1);
      await longPressDay(tester, today.day - 1);
      await tester.tap(find.text(_pt.format(K.selectionEdit, [2])));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bulkAdminOffer')), findsNothing);
      await tapSheet(tester, find.byKey(const Key('bulkSoloCarer')));
      await tester.tap(find.text('Eva Pendente').last);
      await tester.pumpAndSettle();
      await tapSheet(tester, find.text(_pt[K.commonSave]));
      expect([for (final d in ds.updated) d.id], [8]);
      expect(find.textContaining('1 dia ignorado'), findsOneWidget);
      await settleSnack(tester);
    });
  });
}
