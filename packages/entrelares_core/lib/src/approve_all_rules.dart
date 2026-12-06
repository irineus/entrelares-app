/// F-118 — "Aprovar os N pedidos": the person a set of open swap requests
/// waits for answers all of them with ONE confirmed action.
///
/// Origin (owner, 05/12/2026, the F-114 initiative): the other caregiver
/// arrives through F-116's link on "Para você" with several open requests and
/// little time. Approving them one by one was N taps, and the requester's
/// phone rang "Troca aprovada!" N times. The owner's decisions (06/12/2026):
///   · ONE server call (`approve_swap_requests`), ONE transaction, each
///     request through S-25's own approval — no second way for a day to
///     change hands;
///   · a request answered or cancelled between the confirmation and the tap
///     is SKIPPED and reported, never an error ([outcome]);
///   · the confirmation lists the days — one line per day, who keeps it after
///     approving, computed by F-115's mirror exactly as F-117's summary does
///     ([lineTexts]) — plus the optional F-44 note, sent once;
///   · the door lives only in "Para você", and only with [minimum] or more
///     open requests: one request already has its own Aprovar button.
///
/// Every rule is here; the sheet only presents.
library;

import 'localization/k_app.dart';
import 'localization/localization.dart';
import 'pending_summary_rules.dart';

/// What the server answered: the ids it approved and the ones it skipped
/// because they were no longer open.
class ApproveAllResult {
  final List<int> approved;
  final List<int> skipped;
  const ApproveAllResult({required this.approved, required this.skipped});

  /// `{approved: [ids], skipped: [ids]}` — anything else reads as empty
  /// lists, which [ApproveAllRules.outcome] reports as "nothing left".
  factory ApproveAllResult.fromJson(Object? json) {
    List<int> ids(Object? raw) => [
          if (raw is List)
            for (final v in raw)
              if (v is int) v else if (v is num) v.toInt(),
        ];
    final map = json is Map ? json : const {};
    return ApproveAllResult(
        approved: ids(map['approved']), skipped: ids(map['skipped']));
  }
}

abstract final class ApproveAllRules {
  /// The fewest open requests that show the door. One request has its own
  /// Aprovar on its row; a "approve all 1" button would be a second way to
  /// do the same thing.
  static const int minimum = 2;

  /// The open requests waiting for [meId], in date order (ties by lane, then
  /// id) — what the confirmation lists and what the call sends, by id. Null
  /// below [minimum]: there is no door.
  static SummaryTarget? target(
      List<({SummaryRequest request, String status})> incoming, int meId) {
    final mine = [
      for (final r in incoming)
        if (r.request.targetId == meId && SummaryRequest.isOpen(r.status))
          r.request,
    ]..sort(_byDay);
    return mine.length < minimum ? null : SummaryTarget(meId, mine);
  }

  static int _byDay(SummaryRequest a, SummaryRequest b) {
    final d = a.date.compareTo(b.date);
    if (d != 0) return d;
    final l = (a.lane ?? -1).compareTo(b.lane ?? -1);
    return l != 0 ? l : a.id.compareTo(b.id);
  }

  /// One sentence per day, as F-117's summary says it but addressed to the
  /// reader: the reader is "você" (`sáb, 12/12 — fica com você`), everybody
  /// else by first name, and no WhatsApp markup.
  static List<String> lineTexts(
    Localization l,
    List<SummaryLine> lines, {
    required int meId,
    required Map<int, String> firstNames,
    Map<int, String> laneNames = const {},
  }) {
    final names = {...firstNames, meId: l[KApp.approveAllYou]};
    return [
      for (final line in lines)
        PendingSummaryRules.lineText(l, line,
            firstNames: names, laneNames: laneNames, bold: false),
    ];
  }

  /// The snack after the call. All approved: how many. Some skipped (the
  /// owner's "pula e informa"): how many went through, then how many had
  /// already been answered or cancelled. None approved: that they were all
  /// answered already — never "0 pedidos aprovados".
  static String outcome(Localization l, ApproveAllResult result) {
    final approved = result.approved.length;
    final skipped = result.skipped.length;
    if (approved == 0) return l[KApp.approveAllNoneLeft];
    final done = approved == 1
        ? l[KApp.approveAllDoneOne]
        : l.format(KApp.approveAllDoneMany, [approved]);
    if (skipped == 0) return done;
    final rest = skipped == 1
        ? l[KApp.approveAllSkippedOne]
        : l.format(KApp.approveAllSkippedMany, [skipped]);
    return '$done $rest';
  }

  /// `swap-approve-all`'s `count`: a short closed token, never the exact
  /// number past a handful (T-37 — a prop is a category, not a measure).
  static String countToken(int n) {
    if (n <= 4) return '${n < minimum ? minimum : n}';
    return n < 10 ? '5-9' : '10+';
  }
}
