/// F-115 — the preview of every open request approved. The server-side twins
/// are `approve_swap_request` (S-25), `restore_pre_edit_state` (F-26/F-47) and
/// the two T-27/T-45 triggers on `care_schedules`; each case below names the
/// server behaviour it pins, because a preview that disagrees with the server
/// shows the family a plan nobody will get.
library;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

const ana = 1;
const bruno = 2;
const avo = 3;

PreviewRow row(
  int id,
  int day, {
  int planned = ana,
  int? actual,
  String? time,
  String? backup,
  int? lane,
  int month = 12,
}) => PreviewRow(
  id: id,
  date: DateTime(2026, month, day),
  lane: lane,
  scheduledParentId: planned,
  actualParentId: actual,
  handoffTime: time,
  handoffTimeBackup: backup,
);

PreviewRequest ask(
  int id,
  int scheduleId,
  int day, {
  required int to,
  String? time,
  int month = 12,
}) => PreviewRequest(
  id: id,
  date: DateTime(2026, month, day),
  scheduleId: scheduleId,
  proposedActualParentId: to,
  proposedHandoffTime: time,
);

PreviewRequest revert(
  int id,
  int scheduleId,
  int day, {
  required RevertRestorePlan plan,
  int to = ana,
}) => PreviewRequest(
  id: id,
  date: DateTime(2026, 12, day),
  scheduleId: scheduleId,
  isRevert: true,
  proposedActualParentId: to,
  revertPlan: plan,
);

void main() {
  group('a plain request (approve_swap_request, status pending)', () {
    test('the day gets the proposed carer and time; nothing else moves', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9),
          row(11, 10),
          row(12, 11, planned: bruno, time: '18:00:00'),
        ],
        requests: [ask(1, 11, 10, to: bruno, time: '18:00:00')],
      );
      expect(p[11]!.actualParentId, bruno);
      expect(p[11]!.effectiveParentId, bruno);
      expect(p[11]!.handoffTime, '18:00:00'); // ana → bruno: a transition
      // D+1 (bruno) is no longer a transition: T-45 parks its time.
      expect(p[12]!.handoffTime, isNull);
      expect(p[12]!.handoffTimeBackup, '18:00:00');
      expect(p.requested, {11});
      expect(p.removed, isEmpty);
      expect(p[10]!.effectiveParentId, ana);
    });

    test(
      'scenario B (the requester proposes themselves) is the same write',
      () {
        final p = PendingPreviewRules.apply(
          rows: [
            row(10, 9, planned: bruno),
            row(11, 10, planned: bruno),
          ],
          requests: [ask(1, 11, 10, to: ana, time: '09:00')],
        );
        expect(p[11]!.effectiveParentId, ana);
        expect(p[11]!.handoffTime, '09:00');
      },
    );

    test('a proposal equal to the planned carer keeps the day as planned', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9),
          row(11, 10, planned: bruno, actual: ana),
        ],
        requests: [ask(1, 11, 10, to: bruno, time: null)],
      );
      expect(p[11]!.effectiveParentId, bruno);
      expect(p[11]!.actualParentId, bruno); // the write is literal
    });

    test('a proposed time on a day that is not a transition is parked', () {
      // apply_handoff_transition_rule: NOT is_transition AND time → backup.
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9, planned: bruno),
          row(11, 10),
        ],
        requests: [ask(1, 11, 10, to: bruno, time: '18:00:00')],
      );
      expect(p[11]!.handoffTime, isNull);
      expect(p[11]!.handoffTimeBackup, '18:00:00');
    });

    test('a day that becomes a transition gets its parked time back when the '
        'proposal keeps the time it had (no explicit change)', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9),
          row(11, 10, backup: '19:00:00'),
        ],
        requests: [ask(1, 11, 10, to: bruno, time: null)],
      );
      expect(p[11]!.handoffTime, '19:00:00');
      expect(p[11]!.handoffTimeBackup, isNull);
    });

    test('a proposal that CLEARS a time also drops the parked one (an explicit '
        'write is the writer\'s intent)', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9),
          row(11, 10, time: '08:00:00', backup: '19:00:00'),
        ],
        requests: [ask(1, 11, 10, to: bruno, time: null)],
      );
      expect(p[11]!.handoffTime, isNull);
      expect(p[11]!.handoffTimeBackup, isNull);
    });

    test('the next day that becomes a transition gets its parked time back '
        '(sync_next_day_handoff)', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9, planned: bruno),
          row(11, 10, time: '18:00:00'),
          row(12, 11, backup: '08:00:00'),
        ],
        requests: [ask(1, 11, 10, to: bruno, time: '18:00:00')],
      );
      expect(p[11]!.handoffTime, isNull, reason: 'bruno → bruno: no handoff');
      expect(p[11]!.handoffTimeBackup, '18:00:00');
      expect(p[12]!.handoffTime, '08:00:00', reason: 'bruno → ana again');
    });

    test(
      'a day with no row before it is a transition (custody starts here)',
      () {
        final p = PendingPreviewRules.apply(
          rows: [row(11, 10)],
          requests: [ask(1, 11, 10, to: bruno, time: '18:00')],
        );
        expect(p[11]!.handoffTime, '18:00');
      },
    );

    test('day 1 reads the previous month\'s last day', () {
      PreviewRow at(int id, DateTime d, int planned) =>
          PreviewRow(id: id, date: d, scheduledParentId: planned);
      PreviewRequest on(DateTime d) => PreviewRequest(
        id: 1,
        date: d,
        scheduleId: 11,
        proposedActualParentId: bruno,
        proposedHandoffTime: '18:00',
      );
      // 31/12 is bruno's: bruno on 01/01 is NOT a transition — the time parks.
      final same = PendingPreviewRules.apply(
        rows: [
          at(10, DateTime(2026, 12, 31), bruno),
          at(11, DateTime(2027, 1, 1), ana),
        ],
        requests: [on(DateTime(2027, 1, 1))],
      );
      expect(same[11]!.handoffTime, isNull);
      expect(same[11]!.handoffTimeBackup, '18:00');
      // 31/12 is ana's: bruno on 01/01 is a transition — the time shows.
      final other = PendingPreviewRules.apply(
        rows: [
          at(10, DateTime(2026, 12, 31), ana),
          at(11, DateTime(2027, 1, 1), ana),
        ],
        requests: [on(DateTime(2027, 1, 1))],
      );
      expect(other[11]!.handoffTime, '18:00');
    });

    test('a request whose day is gone (schedule_id NULL) writes nothing', () {
      final p = PendingPreviewRules.apply(
        rows: [row(11, 10)],
        requests: [
          PreviewRequest(
            id: 1,
            date: DateTime(2026, 12, 10),
            scheduleId: null,
            proposedActualParentId: bruno,
          ),
        ],
      );
      expect(p[11]!.effectiveParentId, ana);
      expect(p.requested, isEmpty);
    });

    test('two requests on consecutive days apply in date order', () {
      final p = PendingPreviewRules.apply(
        rows: [row(10, 9), row(11, 10), row(12, 11), row(13, 12)],
        requests: [
          ask(2, 12, 11, to: bruno, time: '18:00'),
          ask(1, 11, 10, to: bruno, time: '18:00'),
        ],
      );
      expect(p[11]!.handoffTime, '18:00'); // ana → bruno
      expect(p[12]!.handoffTime, isNull); // bruno → bruno
      expect(p[12]!.handoffTimeBackup, '18:00');
      expect(p[13]!.effectiveParentId, ana);
      expect(p.requested, {11, 12});
    });
  });

  group('per child (F-07): every rule stays in its lane', () {
    test('a request in one lane does not touch the other lane', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9, lane: 1),
          row(11, 10, lane: 1),
          row(12, 11, lane: 1, planned: bruno, time: '18:00'),
          row(20, 9, lane: 2),
          row(21, 10, lane: 2),
          row(22, 11, lane: 2, planned: bruno, time: '18:00'),
        ],
        requests: [ask(1, 11, 10, to: bruno, time: '18:00')],
      );
      expect(p[12]!.handoffTime, isNull); // lane 1: bruno → bruno
      expect(p[21]!.effectiveParentId, ana);
      expect(p[22]!.handoffTime, '18:00'); // lane 2 untouched
    });
  });

  group('a revert (restore_pre_edit_state)', () {
    test('no snapshot reference: the swap is cleared, the time kept', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9, planned: bruno),
          row(11, 10, planned: bruno, actual: ana, time: '18:00'),
        ],
        requests: [
          revert(1, 11, 10, plan: const RevertClearActualOnly(), to: bruno),
        ],
      );
      expect(p[11]!.actualParentId, isNull);
      expect(p[11]!.effectiveParentId, bruno);
      expect(p[11]!.handoffTime, isNull, reason: 'bruno → bruno');
      expect(p[11]!.handoffTimeBackup, '18:00');
    });

    test('the day was created by the swapped edit: approving deletes it, and '
        'the next day becomes a transition', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(11, 10, planned: bruno, actual: ana),
          row(12, 11, backup: '08:00'),
        ],
        requests: [revert(1, 11, 10, plan: const RevertDeleteDay())],
      );
      expect(p[11], isNull);
      expect(p.removed, {11});
      expect(p[12]!.handoffTime, '08:00');
    });

    test(
      'a snapshot restores the planned carer, the real one and the time',
      () {
        final p = PendingPreviewRules.apply(
          rows: [
            row(10, 9),
            row(11, 10, planned: bruno, actual: avo, time: '18:00'),
          ],
          requests: [
            revert(
              1,
              11,
              10,
              plan: const RevertRestoreFields(
                scheduledParentId: avo,
                actualParentId: null,
                handoffTime: '17:00:00',
                restoreNotes: false,
                notes: null,
              ),
            ),
          ],
        );
        expect(p[11]!.scheduledParentId, avo);
        expect(p[11]!.actualParentId, isNull);
        expect(p[11]!.handoffTime, '17:00:00');
      },
    );

    test('a snapshot with no planned carer keeps the current one', () {
      final p = PendingPreviewRules.apply(
        rows: [
          row(10, 9),
          row(11, 10, planned: bruno, actual: ana),
        ],
        requests: [
          revert(
            1,
            11,
            10,
            plan: const RevertRestoreFields(
              scheduledParentId: null,
              actualParentId: null,
              handoffTime: null,
              restoreNotes: false,
              notes: null,
            ),
          ),
        ],
      );
      expect(p[11]!.scheduledParentId, bruno);
      expect(p[11]!.effectiveParentId, bruno);
    });
  });

  group('sameTime', () {
    test('compares times, not strings', () {
      expect(PendingPreviewRules.sameTime('18:00', '18:00:00'), isTrue);
      expect(PendingPreviewRules.sameTime('8:00', '08:00:00'), isTrue);
      expect(PendingPreviewRules.sameTime('18:00', '18:30'), isFalse);
      expect(PendingPreviewRules.sameTime(null, null), isTrue);
      expect(PendingPreviewRules.sameTime(null, '18:00'), isFalse);
    });
  });

  group('the entry and where the preview lands', () {
    test('only a caregiver, only with an open request in the month', () {
      expect(
        PendingPreviewRules.entryVisible(
          openRequestsInMonth: 2,
          isViewer: false,
        ),
        isTrue,
      );
      expect(
        PendingPreviewRules.entryVisible(
          openRequestsInMonth: 0,
          isViewer: false,
        ),
        isFalse,
      );
      expect(
        PendingPreviewRules.entryVisible(
          openRequestsInMonth: 2,
          isViewer: true,
        ),
        isFalse,
      );
    });

    test('the soonest open request from today on, else the latest overdue', () {
      final today = DateTime(2026, 12, 5);
      expect(
        PendingPreviewRules.landingMonth([
          DateTime(2027, 2, 3),
          DateTime(2027, 1, 20),
        ], today),
        DateTime(2027, 1, 1),
      );
      expect(
        PendingPreviewRules.landingMonth([
          DateTime(2026, 12, 5),
          DateTime(2027, 1, 1),
        ], today),
        DateTime(2026, 12, 1),
      );
      expect(
        PendingPreviewRules.landingMonth([
          DateTime(2026, 10, 2),
          DateTime(2026, 11, 30),
        ], today),
        DateTime(2026, 11, 1),
      );
      expect(
        PendingPreviewRules.landingMonth(const [], today),
        DateTime(2026, 12, 1),
      );
    });
  });

  group('the address', () {
    test('a closed set of doors; anything else reads as a link', () {
      expect(PendingPreviewRules.fromToken('incoming'), 'incoming');
      expect(PendingPreviewRules.fromToken('sent'), 'sent');
      expect(PendingPreviewRules.fromToken('<script>'), 'link');
      expect(PendingPreviewRules.fromToken(null), 'link');
    });

    test('the location round-trips through the root route', () {
      final uri = Uri.parse(PendingPreviewRules.location('sent'));
      expect(uri.path, '/');
      expect(PendingPreviewRules.asksPreview(uri.queryParameters), isTrue);
      expect(
        PendingPreviewRules.fromToken(uri.queryParameters['from']),
        'sent',
      );
      expect(
        PendingPreviewRules.asksPreview(const {'day': '2026-12-10'}),
        isFalse,
      );
    });
  });
}
