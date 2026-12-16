import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime(2026, 12, 16);
  // The calendar holds [today, today + 91] plus yesterday.
  final knownUntil = DateTime(2027, 3, 17);

  DateTime day(int offset) =>
      DateTime(today.year, today.month, today.day + offset);

  /// Planned days [fromOffset]..[toOffset] (inclusive) in [lane].
  List<PlanHoleDay> run(int fromOffset, int toOffset, {int? lane}) => [
        for (var i = fromOffset; i <= toOffset; i++)
          PlanHoleDay(date: day(i), childId: lane),
      ];

  List<PlanHole> holes(List<PlanHoleDay> planned,
          {List<int?> lanes = const [null], DateTime? until}) =>
      PlanHoleRules.holes(
          planned: planned,
          lanes: lanes,
          today: today,
          knownUntil: until ?? knownUntil);

  group('PlanHoleRules.holes', () {
    test('a full plan has no hole', () {
      expect(holes(run(-1, 91)), isEmpty);
    });

    test('a run in the middle of the plan is a hole', () {
      final found = holes([...run(-1, 9), ...run(20, 91)]);
      expect(found, [PlanHole(childId: null, from: day(10), to: day(19))]);
      expect(found.single.days, 10);
      expect(found.single.dates.first, day(10));
      expect(found.single.dates.last, day(19));
    });

    test('a single empty day is a hole of one day', () {
      final found = holes([...run(-1, 4), ...run(6, 91)]);
      expect(found.single.from, day(5));
      expect(found.single.to, day(5));
      expect(found.single.days, 1);
    });

    test('a run that starts today counts when yesterday was planned', () {
      final found = holes([...run(-1, -1), ...run(3, 91)]);
      expect(found.single, PlanHole(childId: null, from: today, to: day(2)));
    });

    test('the days before a plan that starts in the future are not a hole',
        () {
      // Owner, 16/12/2026: a planned day on BOTH sides (family 59's case).
      expect(holes(run(16, 91)), isEmpty);
    });

    test('a lone planned day far ahead makes no hole (family 25)', () {
      expect(holes(run(49, 49)), isEmpty);
    });

    test('the run after the last planned day is the plan end, not a hole', () {
      expect(holes(run(-1, 30)), isEmpty);
    });

    test('a run still open at the end of what is known is not reported', () {
      expect(holes([...run(-1, 10), ...run(20, 30)], until: day(15)), isEmpty);
    });

    test('a hole must START inside the 60-day window', () {
      final inside = holes([...run(-1, 59), ...run(65, 91)]);
      expect(inside.single.from, day(60));
      expect(holes([...run(-1, 60), ...run(65, 91)]), isEmpty);
    });

    test('a hole that starts inside and ends outside the window counts', () {
      final found = holes([...run(-1, 50), ...run(80, 91)]);
      expect(found.single, PlanHole(childId: null, from: day(51), to: day(79)));
    });

    test('a partial plan yields every hole, nearest first', () {
      final found = holes([
        ...run(-1, 1),
        ...run(4, 6),
        ...run(9, 91),
      ]);
      expect(found.map((h) => h.from), [day(2), day(7)]);
      expect(PlanHoleRules.first(
              planned: [...run(-1, 1), ...run(4, 6), ...run(9, 91)],
              lanes: const [null],
              today: today,
              knownUntil: knownUntil),
          found.first);
    });

    test('nothing planned → no hole and first is null', () {
      expect(holes(const []), isEmpty);
      expect(
          PlanHoleRules.first(
              planned: const [],
              lanes: const [null],
              today: today,
              knownUntil: knownUntil),
          isNull);
    });

    test('a time of day on today is ignored', () {
      final found = PlanHoleRules.holes(
          planned: [...run(-1, 4), ...run(6, 91)],
          lanes: const [null],
          today: DateTime(2026, 12, 16, 21, 30),
          knownUntil: knownUntil);
      expect(found.single.from, day(5));
    });

    test('the month and the year roll over', () {
      // today + 15 = 31/12, today + 16 = 01/01.
      final found = holes([...run(-1, 14), ...run(17, 91)]);
      expect(found.single.from, DateTime(2026, 12, 31));
      expect(found.single.to, DateTime(2027, 1, 1));
      expect(found.single.days, 2);
    });
  });

  group('PlanHoleRules.holes — per-child lanes (F-07)', () {
    test('each lane is read alone', () {
      final found = holes([
        ...run(-1, 91, lane: 1),
        ...run(-1, 9, lane: 2),
        ...run(15, 91, lane: 2),
      ], lanes: const [1, 2]);
      expect(found, [PlanHole(childId: 2, from: day(10), to: day(14))]);
    });

    test('a day planned in another lane does not fill the hole', () {
      final found = holes([
        ...run(-1, 9, lane: 2),
        ...run(15, 91, lane: 2),
        ...run(10, 14, lane: 1),
      ], lanes: const [1, 2]);
      expect(found.single.childId, 2);
    });

    test('rows outside the current lanes are ignored (old single rows)', () {
      final found = holes([
        ...run(-1, 9, lane: 1),
        ...run(15, 91, lane: 1),
        ...run(-1, 91),
      ], lanes: const [1]);
      expect(found.single, PlanHole(childId: 1, from: day(10), to: day(14)));
    });

    test('a tie on the start keeps the lanes order', () {
      final found = holes([
        ...run(-1, 4, lane: 7),
        ...run(8, 91, lane: 7),
        ...run(-1, 4, lane: 3),
        ...run(8, 91, lane: 3),
      ], lanes: const [7, 3]);
      expect(found.map((h) => h.childId), [7, 3]);
    });
  });
}
