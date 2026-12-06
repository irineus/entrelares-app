import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

/// F-118 — "Aprovar os N pedidos": who sees the door, what the confirmation
/// says about each day, and the snack after the call.
void main() {
  final pt = Localization(AppLanguage.ptBr);
  final en = Localization(AppLanguage.en);

  // Fernanda (2) answers; Irineu (1) asked.
  const irineu = 1, fernanda = 2, ana = 3;
  const names = {irineu: 'Irineu', fernanda: 'Fernanda', ana: 'Ana'};

  SummaryRequest req(int id, int day,
          {int target = fernanda,
          int carer = irineu,
          int? lane,
          bool revert = false}) =>
      SummaryRequest(
          id: id,
          date: DateTime(2026, 12, day),
          scheduleId: 100 + id,
          lane: lane,
          targetId: target,
          isRevert: revert,
          proposedCarerId: carer);

  ({SummaryRequest request, String status}) row(SummaryRequest r,
          [String status = 'pending']) =>
      (request: r, status: status);

  group('target — the door', () {
    test('only the OPEN requests waiting for me, in date order', () {
      final t = ApproveAllRules.target([
        row(req(1, 14)),
        row(req(2, 12), 'revert_pending'),
        row(req(3, 13), 'approved'),
        row(req(4, 11), 'cancelled'),
        // Waiting for somebody else: never mine to approve.
        row(req(5, 10, target: ana)),
      ], fernanda)!;
      expect(t.targetId, fernanda);
      expect([for (final r in t.requests) r.id], [2, 1]);
    });

    test('below the minimum there is no door — one request has its own button',
        () {
      expect(ApproveAllRules.minimum, 2);
      expect(ApproveAllRules.target([row(req(1, 12))], fernanda), isNull);
      expect(
          ApproveAllRules.target(
              [row(req(1, 12)), row(req(2, 13), 'rejected')], fernanda),
          isNull);
      expect(ApproveAllRules.target(const [], fernanda), isNull);
    });

    test('a per-child family orders the same day by lane', () {
      final t = ApproveAllRules.target([
        row(req(7, 12, lane: 20)),
        row(req(8, 12, lane: 10)),
      ], fernanda)!;
      expect([for (final r in t.requests) r.id], [8, 7]);
    });
  });

  group('lineTexts — what each day becomes', () {
    test('the reader is "você", the others by first name, no markup', () {
      final lines = [
        SummaryLine(date: DateTime(2026, 12, 12), isRevert: false, carerId: irineu),
        SummaryLine(date: DateTime(2026, 12, 13), isRevert: false, carerId: fernanda),
        SummaryLine(date: DateTime(2026, 12, 14), isRevert: true, carerId: fernanda),
        SummaryLine(date: DateTime(2026, 12, 15), isRevert: true, carerId: null),
      ];
      final texts = ApproveAllRules.lineTexts(pt, lines,
          meId: fernanda, firstNames: names);
      expect(texts, [
        'sáb, 12/12 — fica com Irineu',
        'dom, 13/12 — fica com você',
        'seg, 14/12 — volta para você, como planejado',
        'ter, 15/12 — volta a ser como era antes da troca',
      ]);
      for (final t in texts) {
        expect(t, isNot(contains('*')));
      }
    });

    test('the child of a per-child plan, and the handoff when it changes', () {
      final texts = ApproveAllRules.lineTexts(
          pt,
          [
            SummaryLine(
                date: DateTime(2026, 12, 12),
                lane: 10,
                isRevert: false,
                carerId: irineu,
                handoffTime: '18:00'),
          ],
          meId: fernanda,
          firstNames: names,
          laneNames: {10: 'Lia'});
      expect(texts.single, startsWith('sáb, 12/12 — Lia fica com Irineu'));
      expect(texts.single, contains('18:00'));
    });

    test('English says "you"', () {
      final texts = ApproveAllRules.lineTexts(
          en,
          [
            SummaryLine(
                date: DateTime(2026, 12, 13), isRevert: false, carerId: fernanda),
          ],
          meId: fernanda,
          firstNames: names);
      expect(texts.single, endsWith('stays with you'));
    });

    test('the summary F-117 sends keeps its WhatsApp bold', () {
      final line =
          SummaryLine(date: DateTime(2026, 12, 12), isRevert: false, carerId: irineu);
      expect(PendingSummaryRules.lineText(pt, line, firstNames: names),
          '*sáb, 12/12* — fica com Irineu');
    });
  });

  group('outcome — pula e informa', () {
    ApproveAllResult r(int a, int s) => ApproveAllResult(
        approved: [for (var i = 0; i < a; i++) i],
        skipped: [for (var i = 0; i < s; i++) 100 + i]);

    test('all approved', () {
      expect(ApproveAllRules.outcome(pt, r(3, 0)), '3 pedidos aprovados.');
      expect(ApproveAllRules.outcome(en, r(3, 0)), '3 requests approved.');
    });

    test('some skipped: how many went through, then how many had not', () {
      expect(ApproveAllRules.outcome(pt, r(2, 1)),
          '2 pedidos aprovados. Outro já tinha sido respondido ou cancelado.');
      expect(ApproveAllRules.outcome(pt, r(1, 2)),
          'Pedido aprovado. Outros 2 já tinham sido respondidos ou cancelados.');
    });

    test('none approved is never "0 pedidos aprovados"', () {
      final text = ApproveAllRules.outcome(pt, r(0, 3));
      expect(text, pt[KApp.approveAllNoneLeft]);
      expect(text, isNot(contains('0')));
    });
  });

  group('ApproveAllResult.fromJson', () {
    test('reads the two id lists', () {
      final r = ApproveAllResult.fromJson({
        'approved': [3, 1],
        'skipped': [2],
      });
      expect(r.approved, [3, 1]);
      expect(r.skipped, [2]);
    });

    test('an unexpected shape reads as nothing approved', () {
      for (final raw in [null, 'x', <String, Object>{}, {'approved': 'x'}]) {
        final r = ApproveAllResult.fromJson(raw);
        expect(r.approved, isEmpty, reason: '$raw');
        expect(ApproveAllRules.outcome(pt, r), pt[KApp.approveAllNoneLeft]);
      }
    });
  });

  test('countToken is a closed token', () {
    expect([for (final n in [1, 2, 3, 4, 5, 9, 10, 40]) ApproveAllRules.countToken(n)],
        ['2', '2', '3', '4', '5-9', '5-9', '10+', '10+']);
  });
}
