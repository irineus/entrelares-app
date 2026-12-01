import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

/// A record with a list inside compares by identity; compare its fields.
void expectLine(({String key, List<String> args}) actual, String key, List<String> args) {
  expect(actual.key, key);
  expect(actual.args, args);
}

void main() {
  group('U-69 · InvitePreviewRules', () {
    test('the lead names one child, joins two, and keeps the family word for '
        'none', () {
      expectLine(InvitePreviewRules.lead(inviterName: 'Ana', childNames: ['Lia'], and: 'e'), KApp.invitePreviewLeadChild, ['Ana', 'Lia']);
      expectLine(InvitePreviewRules.lead(
              inviterName: 'Ana', childNames: ['Lia', 'Theo'], and: 'e'), KApp.invitePreviewLeadChild, ['Ana', 'Lia e Theo']);
      expectLine(InvitePreviewRules.lead(inviterName: ' Ana ', childNames: const [], and: 'e'), KApp.invitePreviewLeadFamily, ['Ana']);
    });

    test('the greeting says the seat\'s name, or just hello', () {
      expectLine(InvitePreviewRules.greeting('Bruno'), KApp.invitePreviewHello, ['Bruno']);
      expectLine(InvitePreviewRules.greeting('  '), KApp.invitePreviewHelloAnon, const <String>[]);
    });

    final today = DateTime.utc(2026, 12, 1);
    DateTime d(int offset) => today.add(Duration(days: offset));

    test('a single plan gives one strip of consecutive days, null where '
        'nobody is planned', () {
      final strips = InvitePreviewRules.strips(
        today: today,
        horizonDays: 14,
        perChild: false,
        children: const [PreviewChildIn(1, 'Lia')],
        days: [
          PreviewDayIn(d(0), null, 10),
          PreviewDayIn(d(2), null, 20),
          PreviewDayIn(d(13), null, 30),
          PreviewDayIn(d(14), null, 10), // outside the window
          PreviewDayIn(d(-1), null, 10), // the past
          PreviewDayIn(d(1), 1, 10), // a lane of the other mode
        ],
      );
      expect(strips, hasLength(1));
      final s = strips.single;
      expect(s.childName, isNull);
      expect(s.start, today);
      expect(s.carers, hasLength(14));
      expect(s.carers[0], 10);
      expect(s.carers[1], isNull);
      expect(s.carers[2], 20);
      expect(s.carers[13], 30);
    });

    test('a per-child plan gives one strip per child with days, in the '
        'children\'s order', () {
      final strips = InvitePreviewRules.strips(
        today: today,
        horizonDays: 14,
        perChild: true,
        children: const [
          PreviewChildIn(1, 'Lia'),
          PreviewChildIn(2, 'Theo'),
          PreviewChildIn(3, 'Nina'),
        ],
        days: [
          PreviewDayIn(d(0), 2, 20),
          PreviewDayIn(d(0), 1, 10),
          PreviewDayIn(d(0), null, 99), // the old family lane never counts
        ],
      );
      expect(strips.map((s) => s.childName), ['Lia', 'Theo'],
          reason: 'Nina has nothing planned in the window');
      expect(strips.first.carers.first, 10);
      expect(strips.last.carers.first, 20);
    });

    test('nothing planned gives no strip at all', () {
      expect(
          InvitePreviewRules.strips(
              today: today,
              horizonDays: 14,
              perChild: false,
              children: const [],
              days: const []),
          isEmpty);
    });

    test('the invitee\'s own days are found in any strip', () {
      final strips = InvitePreviewRules.strips(
        today: today,
        horizonDays: 14,
        perChild: false,
        children: const [],
        days: [PreviewDayIn(d(3), null, 7)],
      );
      expect(InvitePreviewRules.hasOwnDays(strips, 7), isTrue);
      expect(InvitePreviewRules.hasOwnDays(strips, 8), isFalse);
    });

    test('the analytics channel is a closed token', () {
      expect(InvitePreviewRules.channelProp(isWeb: true), 'web');
      expect(InvitePreviewRules.channelProp(isWeb: false), 'android');
    });
  });
}
