// U-76 — a hole in the middle of the plan is told under the Hoje card:
// "N dias sem responsável entre X e Y", whose "Planejar" opens the bulk
// editor with the hole's days chosen (owner, 16/12/2026), a ✕ on U-54's
// rhythm, never for a viewer, never for a plan that has not begun.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/plan_hole_prefs.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/member.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource, row, tapSheet, today;

final _pt = Localization(AppLanguage.ptBr);

// The reader is the FIRST member (the fake's own profile): a caregiver who
// is not an admin, so U-55's admin strip never takes the one slot.
const _bruno = Member(
    id: 2, fullName: 'Bruno Lima', colorSlot: 2, userId: 'u2', familyId: 7);
const _ana = Member(
    id: 1,
    fullName: 'Ana Souza',
    colorSlot: 1,
    userId: 'u1',
    isAdmin: true,
    familyId: 7);
const _viewer = Member(
    id: 3,
    fullName: 'Vera Dias',
    colorSlot: 0,
    userId: 'u3',
    familyId: 7,
    membershipType: 'viewer');

DateTime _day(int offset) {
  final t = dateOnly(today);
  return DateTime(t.year, t.month, t.day + offset);
}

/// Planned days from [from] to [to] (offsets from today), alternating Ana
/// and Bruno week by week, every one with a handoff time.
List<CareSchedule> _run(int from, int to) => [
      for (var i = from; i <= to; i++)
        row(1000 + i, _day(i), (i ~/ 7).isEven ? 1 : 2,
            handoffTime: '18:00:00'),
    ];

class _MemoryPrefs implements PlanHolePrefs {
  final byFamily = <int, InstallHintDismissals>{};
  @override
  InstallHintDismissals read(int familyId) =>
      byFamily[familyId] ?? InstallHintDismissals.none;
  @override
  Future<void> dismiss(int familyId, DateTime now) async =>
      byFamily[familyId] = read(familyId).next(now);
}

Widget _app(FakeCustodyDataSource ds, {PlanHolePrefs? prefs}) => AppL10n(
      l: _pt,
      setLanguage: (_) async {},
      child: MaterialApp(
        home: CalendarScreen(
          dataSource: ds,
          adminMode: AdminMode(),
          planHolePrefs: prefs,
        ),
      ),
    );

Finder get _strip => find.byKey(CalendarScreen.planHoleStripKey);

String _many(int n, int from, int to) => _pt.format(KApp.calPlanHoleMany, [
      '$n',
      _pt.formatDateShort(_day(from)),
      _pt.formatDateShort(_day(to)),
    ]);

void main() {
  testWidgets('a caregiver sees the hole, and "Planejar" fills exactly its '
      'days through the bulk editor', (tester) async {
    final ds = FakeCustodyDataSource(
        members: [_bruno, _ana], days: [..._run(-1, 9), ..._run(20, 91)]);
    await tester.pumpWidget(_app(ds));
    await tester.pumpAndSettle();

    expect(_strip, findsOneWidget);
    expect(find.text(_many(10, 10, 19)), findsOneWidget);

    await tapSheet(
        tester,
        find.descendant(
            of: _strip, matching: find.text(_pt[KApp.calPlanEndAction])));
    // The bulk editor, with the ten days already chosen.
    await tapSheet(tester, find.byKey(const Key('bulkScheduled')));
    await tester.tap(find.text(_ana.fullName).last);
    await tester.pumpAndSettle();
    await tapSheet(tester, find.text('Salvar'));

    expect(ds.inserted, hasLength(10));
    expect(
        ds.inserted.map((r) => r.scheduleDate).toSet(),
        {for (var i = 10; i <= 19; i++) _day(i)});
    expect(ds.inserted.every((r) => r.scheduledParentId == 1), isTrue);
  });

  testWidgets('a hole of one day says the day alone', (tester) async {
    final ds = FakeCustodyDataSource(
        members: [_bruno, _ana], days: [..._run(-1, 4), ..._run(6, 91)]);
    await tester.pumpWidget(_app(ds));
    await tester.pumpAndSettle();
    expect(
        find.text(_pt.format(
            KApp.calPlanHoleOne, [_pt.formatDateShort(_day(5))])),
        findsOneWidget);
  });

  testWidgets('a plan that starts in the future has no hole yet',
      (tester) async {
    final ds =
        FakeCustodyDataSource(members: [_bruno, _ana], days: _run(16, 91));
    await tester.pumpWidget(_app(ds));
    await tester.pumpAndSettle();
    expect(_strip, findsNothing);
  });

  testWidgets('a viewer never sees it', (tester) async {
    final ds = FakeCustodyDataSource(
        members: [_viewer, _ana, _bruno],
        days: [..._run(-1, 9), ..._run(20, 91)]);
    await tester.pumpWidget(_app(ds));
    await tester.pumpAndSettle();
    expect(_strip, findsNothing);
  });

  testWidgets('the ✕ snoozes it on this device, per family (U-54 rhythm)',
      (tester) async {
    final prefs = _MemoryPrefs();
    final ds = FakeCustodyDataSource(
        members: [_bruno, _ana], days: [..._run(-1, 9), ..._run(20, 91)]);
    await tester.pumpWidget(_app(ds, prefs: prefs));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(_pt[KApp.calPlanHoleDismiss]));
    await tester.pumpAndSettle();
    expect(_strip, findsNothing);
    expect(prefs.read(7).count, 1);

    // A fresh screen on the same device stays quiet inside the snooze.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(ds, prefs: prefs));
    await tester.pumpAndSettle();
    expect(_strip, findsNothing);

    // Past the 14 days it comes back.
    prefs.byFamily[7] = InstallHintDismissals(
        count: 1,
        last: DateTime.now().subtract(
            InstallHintRules.snooze + const Duration(hours: 1)));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(ds, prefs: prefs));
    await tester.pumpAndSettle();
    expect(_strip, findsOneWidget);
  });
}
