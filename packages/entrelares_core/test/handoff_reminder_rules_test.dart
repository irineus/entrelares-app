import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  final day = DateTime(2026, 12, 18);
  DateTime due(HandoffMoment m, [int? h, int min = 0]) =>
      HandoffReminderRules.dueAt(m, day,
          time: h == null ? null : (hour: h, minute: min));

  final eve = DateTime(2026, 12, 17, 19);
  final morning = DateTime(2026, 12, 18, 8);

  group('when the reminder is due', () {
    test('the eve is 19:00 of the day before, with or without a time', () {
      expect(due(HandoffMoment.eve), eve);
      expect(due(HandoffMoment.eve, 18), eve);
    });

    test('the morning is 08:00, or the eve for a handoff before 09:00', () {
      expect(due(HandoffMoment.morning), morning);
      expect(due(HandoffMoment.morning, 9), morning);
      expect(due(HandoffMoment.morning, 8, 59), eve);
    });

    test('hours before count from the time of the handoff', () {
      expect(due(HandoffMoment.oneHour, 18), DateTime(2026, 12, 18, 17));
      expect(due(HandoffMoment.twoHours, 17, 30), DateTime(2026, 12, 18, 15, 30));
      expect(due(HandoffMoment.threeHours, 18), DateTime(2026, 12, 18, 15));
    });

    test('hours before a day with no time is 08:00', () {
      expect(due(HandoffMoment.threeHours), morning);
    });

    test('hours before never rings before 07:00 — the eve instead', () {
      expect(due(HandoffMoment.oneHour, 8), DateTime(2026, 12, 18, 7));
      expect(due(HandoffMoment.twoHours, 8, 59), eve);
      // Crossing midnight is the same rule, not a wrapped clock.
      expect(due(HandoffMoment.threeHours, 1), eve);
    });
  });

  test('an unknown moment, like off, is null', () {
    expect(HandoffMoment.fromWire('h2'), HandoffMoment.twoHours);
    expect(HandoffMoment.fromWire(null), isNull);
    expect(HandoffMoment.fromWire('h9'), isNull);
  });

  group('an own handoff ahead', () {
    final today = DateTime(2026, 12, 16);
    HandoffReminderDay d(int offset, int? carer, [int? lane]) =>
        HandoffReminderDay(
            date: DateTime(2026, 12, 16 + offset),
            childId: lane,
            effectiveParentId: carer);
    bool own(int me, List<HandoffReminderDay> days) =>
        HandoffReminderRules.hasOwnHandoff(me: me, days: days, today: today);

    test('both ends have one, a third person does not', () {
      final days = [d(-1, 1), d(0, 1), d(1, 2)];
      expect(own(1, days), isTrue);
      expect(own(2, days), isTrue);
      expect(own(3, days), isFalse);
    });

    test('today counts through yesterday', () {
      expect(own(1, [d(-1, 1), d(0, 2)]), isTrue);
    });

    test('a first planned day is not a handoff', () {
      expect(own(2, [d(3, 2)]), isFalse);
      expect(own(2, [d(1, 1), d(3, 2)]), isFalse);
    });

    test('past the window it waits', () {
      const n = HandoffReminderRules.offerWindowDays;
      expect(own(1, [d(n - 1, 1), d(n, 2)]), isTrue);
      expect(own(1, [d(n, 1), d(n + 1, 2)]), isFalse);
    });

    test('two children with two carers on one day are not a handoff', () {
      expect(own(1, [d(0, 1, 10), d(1, 2, 11), d(1, 1, 10)]), isFalse);
      expect(own(1, [d(0, 1, 10), d(1, 2, 10)]), isTrue);
    });
  });
}
