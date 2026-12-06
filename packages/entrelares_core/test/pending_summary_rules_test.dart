import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

/// F-117 — the requester's WhatsApp-ready summary: one per target, one line
/// per day read from F-115's mirror, the auto-approval INSTANT, the link alone
/// on the last line, and the weeks the picture draws.
void main() {
  final pt = Localization(AppLanguage.ptBr);
  final en = Localization(AppLanguage.en);

  // Irineu (1) asks Fernanda (2); Ana (3) is a third caregiver.
  const me = 1, fernanda = 2, ana = 3;
  const names = {me: 'Irineu', fernanda: 'Fernanda', ana: 'Ana'};

  // Monday 07/12/2026 … the plan: Fernanda's week.
  DateTime d(int day) => DateTime(2026, 12, day);
  PreviewRow row(int id, int day,
          {int planned = fernanda,
          int? actual,
          String? time,
          String? backup,
          int? lane}) =>
      PreviewRow(
          id: id,
          date: d(day),
          lane: lane,
          scheduledParentId: planned,
          actualParentId: actual,
          handoffTime: time,
          handoffTimeBackup: backup);

  ({SummaryRequest request, int requesterId, String status}) open(
          SummaryRequest r,
          {int requester = me,
          String status = 'pending'}) =>
      (request: r, requesterId: requester, status: status);

  group('targets', () {
    test('only my OPEN requests, one summary per person, soonest first', () {
      final t = PendingSummaryRules.targets([
        open(SummaryRequest(
            id: 1, date: _dec9, scheduleId: 9, targetId: fernanda,
            proposedCarerId: me)),
        open(SummaryRequest(
            id: 2, date: _dec7, scheduleId: 7, targetId: fernanda,
            proposedCarerId: me)),
        open(SummaryRequest(
            id: 3, date: _dec8, scheduleId: 8, targetId: ana,
            proposedCarerId: me), status: 'revert_pending'),
        // Answered, or not mine: never in a summary.
        open(SummaryRequest(
            id: 4, date: _dec6, scheduleId: 6, targetId: fernanda,
            proposedCarerId: me), status: 'approved'),
        open(SummaryRequest(
            id: 5, date: _dec6, scheduleId: 6, targetId: me,
            proposedCarerId: fernanda), requester: fernanda),
      ], me);
      expect([for (final x in t) x.targetId], [fernanda, ana]);
      expect([for (final r in t.first.requests) r.id], [2, 1]);
      expect(t.last.requests.single.id, 3);
    });

    test('nothing open: no summary at all', () {
      expect(PendingSummaryRules.targets(const [], me), isEmpty);
    });
  });

  group('lines', () {
    test('a plain request: the proposed carer; the time only when it changes',
        () {
      final target = SummaryTarget(fernanda, [
        SummaryRequest(
            id: 1, date: _dec7, scheduleId: 7, targetId: fernanda,
            proposedCarerId: me),
        SummaryRequest(
            id: 2, date: _dec9, scheduleId: 9, targetId: fernanda,
            proposedCarerId: me, proposedHandoffTime: '19:00:00'),
      ]);
      final rows = [row(6, 6), row(7, 7), row(8, 8), row(9, 9), row(10, 10)];
      final preview = PendingPreviewRules.apply(rows: rows, requests: [
        for (final r in target.requests) PendingSummaryRules.previewRequest(r),
      ]);
      final lines = PendingSummaryRules.lines(
          target: target,
          realRows: {for (final r in rows) r.id: r},
          preview: preview);
      expect(lines.map((l) => l.carerId), [me, me]);
      expect(lines.first.handoffTime, isNull);
      expect(lines.last.handoffTime, '19:00:00');
    });

    test('a revert names the carer the snapshot restores', () {
      final target = SummaryTarget(fernanda, [
        SummaryRequest(
            id: 1, date: _dec7, scheduleId: 7, targetId: fernanda,
            isRevert: true, proposedCarerId: fernanda),
      ]);
      final rows = [row(7, 7, planned: fernanda, actual: me)];
      final preview = PendingPreviewRules.apply(rows: rows, requests: [
        PendingSummaryRules.previewRequest(target.requests.single),
      ]);
      final line = PendingSummaryRules.lines(
              target: target,
              realRows: {for (final r in rows) r.id: r},
              preview: preview)
          .single;
      expect(line.isRevert, isTrue);
      expect(line.carerId, fernanda);
      expect(PendingSummaryRules.lineText(pt, line, firstNames: names),
          '*seg, 07/12* — volta para Fernanda, como planejado');
    });

    test('a revert that deletes the day says it goes back to how it was', () {
      final target = SummaryTarget(fernanda, [
        SummaryRequest(
            id: 1, date: _dec7, scheduleId: 7, targetId: fernanda,
            isRevert: true, proposedCarerId: fernanda),
      ]);
      final rows = [row(7, 7, planned: me)];
      final preview = PendingPreviewRules.apply(rows: rows, requests: [
        PendingSummaryRules.previewRequest(target.requests.single,
            revertPlan: const RevertDeleteDay()),
      ]);
      final line = PendingSummaryRules.lines(
              target: target,
              realRows: {for (final r in rows) r.id: r},
              preview: preview)
          .single;
      expect(line.carerId, isNull);
      expect(PendingSummaryRules.lineText(pt, line, firstNames: names),
          '*seg, 07/12* — volta a ser como era antes da troca');
    });

    test('a per-child lane names the child', () {
      final line = SummaryLine(
          date: _dec9, lane: 11, isRevert: false, carerId: me,
          handoffTime: '19:00:00');
      expect(
          PendingSummaryRules.lineText(pt, line,
              firstNames: names, laneNames: {11: 'Lia'}),
          '*qua, 09/12* — Lia fica com Irineu, entrega às 19:00');
      expect(
          PendingSummaryRules.lineText(en, line,
              firstNames: names, laneNames: {11: 'Lia'}),
          '*Wed, 09 Dec* — Lia stays with Irineu, handoff at 7:00 PM');
    });
  });

  group('deadline', () {
    final target = SummaryTarget(fernanda, [
      SummaryRequest(
          id: 1, date: _dec7, scheduleId: 7, targetId: fernanda,
          proposedCarerId: me),
      SummaryRequest(
          id: 2, date: _dec9, scheduleId: 9, targetId: fernanda,
          proposedCarerId: me, proposedHandoffTime: '19:00:00'),
    ]);

    test('the soonest instant still ahead: the day + handoff + the window',
        () {
      expect(PendingSummaryRules.deadline(target, DateTime(2026, 12, 5)),
          DateTime(2026, 12, 9));
      // 07/12's passed at 09/12 00:00; 09/12 19:00 + 48 h is next.
      expect(PendingSummaryRules.deadline(target, DateTime(2026, 12, 9, 1)),
          DateTime(2026, 12, 11, 19));
      expect(PendingSummaryRules.deadline(target, DateTime(2026, 12, 12)),
          isNull);
    });
  });

  group('draft and compose', () {
    final lines = [
      SummaryLine(date: _dec7, isRevert: false, carerId: me),
      SummaryLine(
          date: _dec9, isRevert: false, carerId: me, handoffTime: '19:00:00'),
      SummaryLine(date: _dec11, isRevert: true, carerId: fernanda),
    ];

    test('PT-BR: title, greeting, a line per day, the instant, the lead-in',
        () {
      final text = PendingSummaryRules.draft(pt,
          targetFirstName: 'Fernanda',
          lines: lines,
          firstNames: names,
          deadline: DateTime(2026, 12, 9, 0),
          deviceDiffers: false);
      expect(
          text,
          '*Pedidos de troca aguardando sua resposta*\n'
          'Oi, Fernanda. Abri 3 pedidos de troca no Entrelares:\n'
          '• *seg, 07/12* — fica com Irineu\n'
          '• *qua, 09/12* — fica com Irineu, entrega às 19:00\n'
          '• *sex, 11/12* — volta para Fernanda, como planejado\n'
          'Sem resposta, o app aprova cada um automaticamente; o primeiro em '
          'quarta-feira, 09/12, à 0h.\n'
          'Para ver e responder:');
    });

    test('English, one request: singular wording and the instant', () {
      final text = PendingSummaryRules.draft(en,
          targetFirstName: 'Fernanda',
          lines: [lines[1]],
          firstNames: names,
          deadline: DateTime(2026, 12, 11, 19),
          deviceDiffers: false);
      expect(text, contains('Hi Fernanda. I opened a swap request on Entrelares:'));
      expect(text,
          contains('With no answer, the app approves it automatically on Friday, 11 Dec, at 7 PM.'));
      expect(text, endsWith('To see and answer:'));
    });

    test('no deadline ahead: no sentence about it', () {
      final text = PendingSummaryRules.draft(pt,
          targetFirstName: 'Fernanda', lines: lines, firstNames: names);
      expect(text, isNot(contains('automaticamente')));
    });

    test('the sentence states the instant, never a window', () {
      for (final l in [pt, en]) {
        final text = PendingSummaryRules.draft(l,
            targetFirstName: 'Fernanda',
            lines: lines,
            firstNames: names,
            deadline: DateTime(2026, 12, 9, 19),
            deviceDiffers: false);
        for (final w in ['24h', '48h', '24 h', '48 h', 'horas', 'hours']) {
          expect(text, isNot(contains(w)));
        }
      }
    });

    test('more than the cap: the rest is "e mais N dias"', () {
      final many = [
        for (var i = 0; i < PendingSummaryRules.maxLines + 2; i++)
          SummaryLine(
              date: DateTime(2026, 12, 1 + i), isRevert: false, carerId: me),
      ];
      final text = PendingSummaryRules.draft(pt,
          targetFirstName: 'Fernanda', lines: many, firstNames: names);
      expect('•'.allMatches(text).length, PendingSummaryRules.maxLines + 1);
      expect(text, contains('• e mais 2 dias'));
      expect(text, contains('Abri 14 pedidos'));
    });

    test('the link leaves alone on the last line; an empty field sends it '
        'alone', () {
      const link = 'https://web.entrelares.app/pendentes';
      final draft = PendingSummaryRules.draft(pt,
          targetFirstName: 'Fernanda', lines: lines, firstNames: names);
      final out = PendingSummaryRules.compose('$draft\n\n', link);
      expect(out.split('\n').last, link);
      expect(out.split('\n')[out.split('\n').length - 2],
          'Para ver e responder:');
      expect(PendingSummaryRules.compose('  ', link), link);
      expect(PendingSummaryRules.isEdited('$draft ', draft), isFalse);
      expect(PendingSummaryRules.isEdited('$draft!', draft), isTrue);
    });

    test('no emoji anywhere in the message, in both languages', () {
      final emoji = RegExp(
          r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}]',
          unicode: true);
      for (final l in [pt, en]) {
        final text = PendingSummaryRules.draft(l,
            targetFirstName: 'Fernanda',
            lines: lines,
            firstNames: names,
            deadline: DateTime(2026, 12, 9, 19),
            deviceDiffers: false);
        expect(emoji.hasMatch(text), isFalse, reason: text);
      }
    });

    test('the WhatsApp link carries the whole text, line breaks included', () {
      final uri = PendingSummaryRules.whatsAppUri('a\nb');
      expect(uri.toString(), 'https://wa.me/?text=a%0Ab');
    });
  });

  group('picture', () {
    test('Sunday-first weeks of the pending days, capped, the rest counted',
        () {
      expect(PendingSummaryRules.weekStart(_dec9), DateTime(2026, 12, 6));
      expect(PendingSummaryRules.weekStart(DateTime(2026, 12, 6)),
          DateTime(2026, 12, 6));
      final w = PendingSummaryRules.pictureWeeks([
        _dec9,
        _dec7,
        DateTime(2027, 2, 3),
        for (var i = 0; i < 10; i++) DateTime(2027, 3, 1 + 7 * i),
      ]);
      expect(w.weeks.length, PendingSummaryRules.maxPictureWeeks);
      expect(w.weeks.first, DateTime(2026, 12, 6));
      expect(w.weeks[1], DateTime(2027, 1, 31));
      // Weeks 1 and 2 are the first two; four of the ten March days fit.
      expect(w.moreDays, 6);
      expect(
          PendingSummaryRules.consecutiveWeeks(
              DateTime(2026, 12, 6), DateTime(2026, 12, 13)),
          isTrue);
      expect(PendingSummaryRules.consecutiveWeeks(w.weeks[0], w.weeks[1]),
          isFalse);
    });

    test('the read covers the eve of the first week and every request day',
        () {
      final r = PendingSummaryRules.readRange(
          [DateTime(2026, 12, 6)], [_dec9, DateTime(2027, 1, 20)]);
      expect(r.from, DateTime(2026, 12, 5));
      expect(r.to, DateTime(2027, 1, 20));
    });

    test('cells: the carer it would have, the swap mark, the pending mark',
        () {
      final target = SummaryTarget(fernanda, [
        SummaryRequest(
            id: 1, date: _dec7, scheduleId: 7, targetId: fernanda,
            proposedCarerId: me),
      ]);
      final rows = [
        row(6, 6),
        row(7, 7),
        row(8, 8, planned: me, actual: fernanda),
      ];
      final preview = PendingPreviewRules.apply(rows: rows, requests: [
        PendingSummaryRules.previewRequest(target.requests.single),
      ]);
      final lanes = PendingSummaryRules.pictureLanes(
          weeks: [DateTime(2026, 12, 6)],
          lanes: [(id: null, name: null)],
          preview: preview,
          requests: target.requests);
      final week = lanes.single.weeks.single;
      expect(week.length, 7);
      expect(week[0].carerId, fernanda);
      expect(week[0].pending, isFalse);
      expect(week[1].carerId, me);
      expect(week[1].swapped, isTrue);
      expect(week[1].pending, isTrue);
      // An existing swap stays a swap, not pending.
      expect(week[2].swapped, isTrue);
      expect(week[2].pending, isFalse);
      // Nobody planned: no carer, never a guess.
      expect(week[3].carerId, isNull);
    });

    test('door tokens are a closed set', () {
      expect(PendingSummaryRules.fromToken('today'), 'today');
      expect(PendingSummaryRules.fromToken('bar'), PendingSummaryRules.fromBar);
      expect(PendingSummaryRules.fromToken('x'), PendingSummaryRules.fromSent);
      expect(PendingSummaryRules.fromToken(null), PendingSummaryRules.fromSent);
    });
  });
}

final _dec6 = DateTime(2026, 12, 6);
final _dec7 = DateTime(2026, 12, 7);
final _dec8 = DateTime(2026, 12, 8);
final _dec9 = DateTime(2026, 12, 9);
final _dec11 = DateTime(2026, 12, 11);
