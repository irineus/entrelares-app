// U-72 (owner, 05/12/2026) — a swapped day keeps the colour of whoever HAS
// it, and the swap becomes a MARK: a strong dashed border in the carer's own
// strong shade plus a swap icon (⇄) on the avatar's top-start corner. The amber identity the
// swapped day had until then is gone from the calendar, the legend, the Hoje
// card and the day sheet.
//
// The paint rule is core's (`dayPaint`, calendar_rules_test); these pin what
// the cell, the legend and the Hoje card draw with it, including the states
// that coexist with a swap — today's ring, a frozen day, a split day (F-07) —
// and that the badge costs the cell no height at 1.3× on a small phone.
import 'dart:io';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/theme/app_theme.dart';
import 'package:entrelares_app/theme/slot_pattern.dart';
import 'package:entrelares_app/theme/tokens.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/today_card.dart';

import 'calendar_lanes_f07_test.dart' show lia, theo;
import 'calendar_slice_test.dart';
import 'frozen_day_test.dart' show swapReq;

/// The amber the swapped day wore until U-72 (light container / solid).
const _oldAmberFill = Color(0xFFFEF3C7);
const _oldAmberSolid = Color(0xFFD97706);

Future<void> _loadInter() async {
  Future<ByteData> bytes(String file) async => ByteData.sublistView(
      Uint8List.fromList(await File('assets/fonts/$file').readAsBytes()));
  final inter = FontLoader('Inter');
  for (final f in [
    'Inter-Regular.ttf',
    'Inter-Medium.ttf',
    'Inter-SemiBold.ttf',
    'Inter-Bold.ttf',
  ]) {
    inter.addFont(bytes(f));
  }
  await inter.load();
}

/// A day of this month other than today — the one the tests swap when they
/// need it off the today ring.
int get _otherDay => today.day < 28 ? today.day + 1 : today.day - 1;

/// Ana planned, Bruno has it.
CareSchedule _swappedRow(int id, int day, {String? handoffTime}) =>
    row(id, dayOfMonth(day), ana.id, actual: bruno.id, handoffTime: handoffTime);

Future<void> _pump(WidgetTester tester, FakeCustodyDataSource ds,
    {Size size = const Size(420, 900)}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(app(ds));
  await tester.pumpAndSettle();
}

Finder _badge(int day) => find.byKey(ValueKey('cell-swap-$day'));
Finder _border(int day) => find.byKey(ValueKey('cell-swap-border-$day'));

/// Every box colour painted anywhere on screen.
Iterable<Color?> _fills(WidgetTester tester) sync* {
  for (final w in tester.widgetList<Container>(find.byType(Container))) {
    final d = w.decoration;
    if (d is BoxDecoration) yield d.color;
  }
  for (final w in tester.widgetList<DecoratedBox>(find.byType(DecoratedBox))) {
    final d = w.decoration;
    if (d is BoxDecoration) yield d.color;
  }
}

/// The disc behind the swap icon: [colors]' fill and a thin ring.
void _expectDisc(WidgetTester tester, int day, SwapBadgeColors colors) {
  final disc =
      tester.widget<Container>(_badge(day)).decoration! as BoxDecoration;
  expect(disc.color, colors.fill);
  final ring = disc.border! as Border;
  expect(ring.top.color, colors.ring);
  expect(ring.top.width, AppTokens.swapBadgeRing);
}

void main() {
  setUpAll(_loadInter);
  final tokens = AppTokens.light;
  final brunoSlot = tokens.slot(bruno.colorSlot);

  testWidgets(
      'a swapped day paints the REAL carer\'s colour, a strong dashed '
      'border and the swap icon — no amber', (tester) async {
    final day = _otherDay;
    await _pump(
        tester,
        FakeCustodyDataSource(
            members: const [ana, bruno], days: [_swappedRow(1, day)]));

    // The avatar beside the badge is Bruno's, in Bruno's solid.
    expect(_badge(day), findsOneWidget);
    final avatar = tester.widget<DayCellAvatar>(find.descendant(
        of: find.ancestor(of: _badge(day), matching: find.byType(Stack)).first,
        matching: find.byType(DayCellAvatar)));
    expect(avatar.color, brunoSlot.tone.solid);
    expect(find.descendant(
            of: find.ancestor(of: _badge(day), matching: find.byType(Stack))
                .first,
            matching: find.text('B')),
        findsOneWidget);
    final icon = tester.widget<Icon>(
        find.descendant(of: _badge(day), matching: find.byType(Icon)));
    expect(icon.icon, Icons.swap_horiz);
    // Light: a disc of the card surface, the icon in Bruno's strong shade,
    // and a thin ring in the text colour (owner's preview, 05/12/2026).
    final badge = tokens.swapBadge(brunoSlot.tone);
    expect(badge.fill, tokens.surfaceAlt);
    expect(badge.ink, AppTokens.swapInk(brunoSlot.tone));
    expect(icon.color, badge.ink);
    _expectDisc(tester, day, badge);

    // The dashed border: Bruno's strong shade, at the today ring's weight.
    final painter =
        tester.widget<CustomPaint>(_border(day)).painter! as DashedBorderPainter;
    expect(painter.color, AppTokens.swapInk(brunoSlot.tone));
    expect(painter.strokeWidth, DayCellType.ring);

    // The cell stands on Bruno's container, and nothing on screen is amber.
    expect(_fills(tester), contains(brunoSlot.tone.container));
    expect(_fills(tester), isNot(contains(_oldAmberFill)));
    expect(_fills(tester), isNot(contains(_oldAmberSolid)));
  });

  testWidgets(
      'DARK: the disc is in the carer\'s strong shade, the icon in the '
      'cell\'s tint, and the ring is white', (tester) async {
    final day = _otherDay;
    final dark = AppTokens.dark;
    final brunoDark = dark.slot(bruno.colorSlot).tone;
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AppL10n(
      l: Localization(AppLanguage.ptBr),
      setLanguage: (_) async {},
      child: MaterialApp(
        theme: AppTheme.dark,
        home: CalendarScreen(
          dataSource: FakeCustodyDataSource(
              members: const [ana, bruno], days: [_swappedRow(1, day)]),
          adminMode: AdminMode(),
          onOpenMember: (_, _) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final badge = dark.swapBadge(brunoDark);
    expect(badge.fill, AppTokens.swapInk(brunoDark));
    expect(badge.ink, brunoDark.container);
    expect(badge.ring, dark.text);
    _expectDisc(tester, day, badge);
    expect(
        tester
            .widget<Icon>(find.descendant(
                of: _badge(day), matching: find.byType(Icon)))
            .color,
        badge.ink);
  });

  testWidgets('a day that is not swapped carries no mark', (tester) async {
    final day = _otherDay;
    await _pump(
        tester,
        FakeCustodyDataSource(
            members: const [ana, bruno],
            days: [row(1, dayOfMonth(day), ana.id, actual: ana.id)]));
    expect(_badge(day), findsNothing);
    expect(_border(day), findsNothing);
    expect(find.byKey(const ValueKey('legend-swap-key')), findsNothing);
  });

  testWidgets(
      'TODAY swapped: the ring outranks the dashed border, the icon '
      'survives it, and the Hoje card wears the SAME mark on its avatar',
      (tester) async {
    final l = Localization(AppLanguage.ptBr);
    final semantics = tester.ensureSemantics();
    await _pump(
        tester,
        FakeCustodyDataSource(
            members: const [ana, bruno],
            days: [_swappedRow(1, today.day, handoffTime: '18:00')]));
    expect(_badge(today.day), findsOneWidget);
    expect(_border(today.day), findsNothing,
        reason: 'two marks on one edge — the today ring wins');

    // Owner's QA, 18/12/2026: the "Trocado" pill wrapped the card's band to
    // four lines. The swap is the calendar's own mark now, on the
    // responsible's avatar, in the responsible's (the REAL carer's) tone.
    final mark = find.byKey(TodayCard.swappedKey);
    expect(mark, findsOneWidget);
    final colors = tokens.swapBadge(brunoSlot.tone);
    final disc = tester.widget<Container>(mark).decoration! as BoxDecoration;
    expect(disc.color, colors.fill);
    expect((disc.border! as Border).top.color, colors.ring);
    expect(
        tester
            .widget<Icon>(find.descendant(of: mark, matching: find.byType(Icon)))
            .color,
        colors.ink);
    expect(
        find.descendant(
            of: find.byType(TodayCard), matching: find.text(l[K.cardSwappedBadge])),
        findsNothing,
        reason: 'no pill any more — the legend under the card names the mark');
    // The word the pill said is still what a screen reader hears.
    expect(find.bySemanticsLabel(l[K.cardSwappedBadge]), findsWidgets);
    expect(_fills(tester), isNot(contains(_oldAmberFill)));
    semantics.dispose();
  });

  testWidgets('SELECTED swapped: the icon survives the selection ring',
      (tester) async {
    final day = _otherDay;
    await _pump(
        tester,
        FakeCustodyDataSource(
            members: const [ana, bruno], days: [_swappedRow(1, day)]));
    // Long press starts the bulk selection on that day.
    await tester.longPress(find.descendant(
        of: find.byType(PageView), matching: find.text('$day')).last);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsWidgets);
    expect(_badge(day), findsOneWidget);
    expect(_border(day), findsNothing);
  });

  testWidgets('swapped AND frozen: the swap icon and the frozen mark both read',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    await _pump(
        tester,
        FakeCustodyDataSource(
            members: const [ana, bruno], days: [_swappedRow(1, day)])
          // A revert awaiting Ana on Bruno's swapped day.
          ..frozenRequests = [
            swapReq(10, dayOfMonth(day), requesting: 2, target: 1, proposed: 1)
          ]);
    expect(_badge(day), findsOneWidget);
    expect(find.byIcon(Icons.notifications_active), findsOneWidget);
  });

  testWidgets('the legend\'s Trocado key is neutral, dashed, with the icon',
      (tester) async {
    final l = Localization(AppLanguage.ptBr);
    await _pump(
        tester,
        FakeCustodyDataSource(
            members: const [ana, bruno], days: [_swappedRow(1, _otherDay)]));
    final key = find.byKey(const ValueKey('legend-swap-key'));
    expect(key, findsOneWidget);
    expect(find.descendant(of: key, matching: find.text(l[K.calSwapped])),
        findsOneWidget);
    expect(find.descendant(of: key, matching: find.byIcon(Icons.swap_horiz)),
        findsOneWidget);
    final box = tester
        .widgetList<Container>(
            find.descendant(of: key, matching: find.byType(Container)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .first;
    expect(box.color, tokens.neutral.container);
  });

  testWidgets(
      'F-07 split day with a swapped lane: one cell-level dashed border in '
      'the text ink (no room for a badge among the columns)', (tester) async {
    final day = futureDay;
    if (day == null) return;
    CareSchedule lane(int id, int planned, int? actual, int child) =>
        CareSchedule.fromJson({
          'id': id,
          'schedule_date': CareSchedule.isoDate(dayOfMonth(day)),
          'scheduled_parent_id': planned,
          'actual_parent_id': actual,
          'revision': 1,
          'revision_token': 'tok-$id',
          'child_id': child,
        });
    await _pump(
        tester,
        FakeCustodyDataSource(members: const [ana, bruno], days: [
          lane(1, ana.id, null, lia.id),
          // Theo was Ana's; Bruno has him — the lanes now diverge.
          lane(2, ana.id, bruno.id, theo.id),
        ])
          ..family = const Family(
              id: 7, name: 'Souza', plan: 'premium', scheduleMode: 'per_child')
          ..children = [lia, theo]);
    expect(find.byKey(ValueKey('cell-split-$day')), findsOneWidget);
    final painter =
        tester.widget<CustomPaint>(_border(day)).painter! as DashedBorderPainter;
    expect(painter.color, tokens.text);
    expect(_badge(day), findsNothing);
  });

  for (final (size, label) in [
    (const Size(344, 640), 'compact floor, 344 dp'),
    (const Size(360, 740), '360 dp'),
    (const Size(420, 1000), 'comfortable step'),
  ]) {
    testWidgets('the badge costs the cell no height at 1.3× ($label)',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
          tester,
          FakeCustodyDataSource(members: const [ana, bruno], days: [
            _swappedRow(1, today.day, handoffTime: '18:00'),
            _swappedRow(2, _otherDay, handoffTime: '08:00'),
          ]),
          size: size);
      expect(tester.takeException(), isNull);
      // Inside its own cell: the badge's right edge stays within the cell.
      for (final day in [today.day, _otherDay]) {
        final badge = tester.getRect(_badge(day));
        final cell = tester.getRect(find
            .ancestor(of: _badge(day), matching: find.byType(InkWell))
            .first);
        expect(cell.contains(badge.topLeft) && cell.contains(badge.bottomRight),
            isTrue,
            reason: 'day $day: badge $badge outside the cell $cell');
        // On the avatar's top-start corner (owner's preview, 05/12/2026),
        // and clear of the day number above it.
        final avatar = tester.getRect(find.descendant(
            of: find.ancestor(of: _badge(day), matching: find.byType(Stack))
                .first,
            matching: find.byType(DayCellAvatar)));
        expect(badge.center.dx, lessThan(avatar.center.dx),
            reason: 'day $day: badge not on the start side');
        expect(badge.center.dy, lessThan(avatar.center.dy),
            reason: 'day $day: badge not on the top half');
        final number = tester.getRect(find
            .descendant(
                of: find.ancestor(of: _badge(day), matching: find.byType(InkWell))
                    .first,
                matching: find.text('$day'))
            .first);
        expect(badge.top, greaterThanOrEqualTo(number.bottom - 0.01),
            reason: 'day $day: badge $badge over the number $number');
      }
    });
  }
}
