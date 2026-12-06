/// F-117 — the requester's WhatsApp-ready summary of the swap requests still
/// waiting for ONE person's answer.
///
/// Origin (owner, 05/12/2026): in the owner's own family request after
/// request is approved by the F-24 clock because the other caregiver does not
/// open the app. Push, the eve reminder and the auto-reminder do not reach
/// someone who does not look at the phone's notifications; a message from the
/// other parent in WhatsApp does. So the requester gets a good one to send:
/// which days, who would keep each, the handoff where it changes, the instant
/// the auto-approval would decide, and F-116's link — plus, optionally, a
/// picture of the affected weeks as they would be.
///
/// Every rule of it is here; the sheet only presents:
///   · [targets] — one summary per person who must answer (owner: the
///     REQUESTER sends, one summary per target);
///   · [lines] — one line per day, read from F-115's mirror
///     ([PendingPreviewRules]) applied to THIS summary's requests only
///     (owner, 05/12/2026), so a revert names the carer it really restores;
///   · [deadline] — the INSTANT, never the window (F-60/U-63:
///     `auto_approval_copy_mirror_test` refuses a window in a sentence);
///   · [draft] — the editable text, in the SENDER's language (U-70 kept the
///     sender's language), first names only, WhatsApp's `*bold*` on the
///     dates, no emoji (U-31). The requester's own F-44 message is NOT
///     included (owner, 05/12/2026: it can be long and already reached them);
///   · [compose] — the link alone on the last line (U-70's rule), so every
///     messenger detects it whole and no edit can break it;
///   · [pictureWeeks] — the Sunday-first weeks the picture draws (U-41).
///
/// Nothing here reaches the server: the text and the picture leave through
/// the user's own share (U-71's precedent — no policy change).
library;

import 'account_rules.dart';
import 'date_math.dart';
import 'invite_help_rules.dart';
import 'localization/date_formats.dart';
import 'localization/k_app.dart';
import 'localization/localization.dart';
import 'pending_preview_rules.dart';
import 'swap_snapshot.dart';
import 'swap_rules.dart';

/// One OPEN request of mine, as the summary needs it.
class SummaryRequest {
  final int id;
  final DateTime date;
  final int? scheduleId;

  /// F-07: the lane — null in a single-plan family.
  final int? lane;
  final int targetId;

  /// `revert_pending`.
  final bool isRevert;
  final int proposedCarerId;
  final String? proposedHandoffTime;

  const SummaryRequest({
    required this.id,
    required this.date,
    required this.scheduleId,
    this.lane,
    required this.targetId,
    this.isRevert = false,
    required this.proposedCarerId,
    this.proposedHandoffTime,
  });

  /// The status pair a summary is about: still open.
  static bool isOpen(String status) =>
      status == 'pending' || status == 'revert_pending';
}

/// The requests waiting for one person — one summary.
class SummaryTarget {
  final int targetId;

  /// In date order (ties by lane, then id).
  final List<SummaryRequest> requests;
  const SummaryTarget(this.targetId, this.requests);
}

/// One line of the message: a day, and what it would be after the answer.
class SummaryLine {
  final DateTime date;
  final int? lane;
  final bool isRevert;

  /// Who would have the day; null when the approval deletes it (a revert
  /// of a day the swapped edit created).
  final int? carerId;

  /// The handoff time to state — only when the approval changes the day's
  /// time and leaves one (T-27 may park or bring one back).
  final String? handoffTime;

  const SummaryLine({
    required this.date,
    this.lane,
    required this.isRevert,
    required this.carerId,
    this.handoffTime,
  });
}

/// One day of the picture.
class PictureCell {
  final DateTime date;

  /// Who would have the day; null when nobody planned it.
  final int? carerId;

  /// The day would be swapped (real carer ≠ planned) — U-72's mark.
  final bool swapped;

  /// One of this summary's requests is about the day — F-12's mark.
  final bool pending;

  const PictureCell({
    required this.date,
    required this.carerId,
    required this.swapped,
    required this.pending,
  });
}

/// One lane of the picture: its child (null in a single-plan family) and its
/// weeks of seven cells.
class PictureLane {
  final int? lane;
  final String? childName;
  final List<List<PictureCell>> weeks;
  const PictureLane(this.lane, this.childName, this.weeks);
}

abstract final class PendingSummaryRules {
  /// The most day lines the message lists; the rest is "e mais N dias".
  /// A message of thirty lines is not read — and `wa.me` carries the whole
  /// text in a URL.
  static const int maxLines = 12;

  /// The most weeks the picture draws; the pending days beyond them are a
  /// sentence under it.
  static const int maxPictureWeeks = 6;

  /// One summary per person who must answer, from [requests] (any status,
  /// any requester): only the OPEN ones [meId] asked. Targets in the order
  /// of their soonest day.
  static List<SummaryTarget> targets(
      List<({SummaryRequest request, int requesterId, String status})> requests,
      int meId) {
    final byTarget = <int, List<SummaryRequest>>{};
    for (final r in requests) {
      if (r.requesterId != meId || !SummaryRequest.isOpen(r.status)) continue;
      if (r.request.targetId == meId) continue;
      (byTarget[r.request.targetId] ??= []).add(r.request);
    }
    final out = [
      for (final e in byTarget.entries)
        SummaryTarget(e.key, [...e.value]..sort(_byDay)),
    ]..sort((a, b) => _byDay(a.requests.first, b.requests.first));
    return out;
  }

  static int _byDay(SummaryRequest a, SummaryRequest b) {
    final d = a.date.compareTo(b.date);
    if (d != 0) return d;
    final l = (a.lane ?? -1).compareTo(b.lane ?? -1);
    return l != 0 ? l : a.id.compareTo(b.id);
  }

  /// [requests] as F-115's mirror reads them — for a plain request; a revert
  /// needs its snapshot's plan, which the caller attaches.
  static PreviewRequest previewRequest(SummaryRequest r,
          {RevertRestorePlan? revertPlan}) =>
      PreviewRequest(
        id: r.id,
        date: r.date,
        scheduleId: r.scheduleId,
        isRevert: r.isRevert,
        proposedActualParentId: r.proposedCarerId,
        proposedHandoffTime: r.proposedHandoffTime,
        revertPlan: revertPlan ?? const RevertClearActualOnly(),
      );

  /// One line per request of [target], reading the day as the mirror leaves
  /// it ([preview], built from THIS summary's requests only) against the
  /// real plan ([realRows], by schedule id). A request whose day is gone
  /// (no schedule id, no row) still gets its line, from its own proposal —
  /// the person is still being asked about that day.
  static List<SummaryLine> lines({
    required SummaryTarget target,
    required Map<int, PreviewRow> realRows,
    required PendingPreview preview,
  }) {
    return [
      for (final r in target.requests) _line(r, realRows, preview),
    ];
  }

  static SummaryLine _line(SummaryRequest r, Map<int, PreviewRow> realRows,
      PendingPreview preview) {
    final id = r.scheduleId;
    final real = id == null ? null : realRows[id];
    if (id == null || real == null) {
      return SummaryLine(
        date: r.date,
        lane: r.lane,
        isRevert: r.isRevert,
        carerId: r.isRevert ? null : r.proposedCarerId,
        handoffTime: r.isRevert ? null : r.proposedHandoffTime,
      );
    }
    final after = preview[id];
    if (after == null) {
      return SummaryLine(
          date: r.date, lane: r.lane, isRevert: r.isRevert, carerId: null);
    }
    final time = after.handoffTime;
    final changed = time != null &&
        !PendingPreviewRules.sameTime(time, real.handoffTime);
    return SummaryLine(
      date: r.date,
      lane: r.lane,
      isRevert: r.isRevert,
      carerId: after.effectiveParentId,
      handoffTime: changed ? time : null,
    );
  }

  /// The instant the first of [target]'s requests would be approved with
  /// nobody's answer — the soonest deadline still ahead of [now] (the
  /// family's clock). Null when every deadline has passed: the clock is
  /// already deciding, and a past instant is not something to act on.
  static DateTime? deadline(SummaryTarget target, DateTime now) {
    DateTime? soonest;
    for (final r in target.requests) {
      final d = autoApprovalDeadline(r.date, r.proposedHandoffTime);
      if (d.isBefore(now)) continue;
      if (soonest == null || d.isBefore(soonest)) soonest = d;
    }
    return soonest;
  }

  /// A person's FIRST name, as every share of the product says it (U-69).
  static String firstName(String? fullName) =>
      InviteHelpRules.inviteeFirstName(fullName);

  /// The day as the message prints it: `seg, 07/12` · `Mon, 07 Dec`.
  static String dayLabel(Localization l, DateTime date) =>
      '${l.weekdayAbbrev(date.weekday)}, ${l.formatDateShort(date)}';

  /// One line, without the bullet: `*seg, 07/12* — fica com Irineu`, the
  /// child named in a per-child family (F-07). [bold] false drops
  /// WhatsApp's `*` — a screen of the app (F-118's confirmation) shows the
  /// same sentence without markup.
  static String lineText(
    Localization l,
    SummaryLine line, {
    required Map<int, String> firstNames,
    Map<int, String> laneNames = const {},
    bool bold = true,
  }) {
    final day = bold ? '*${dayLabel(l, line.date)}*' : dayLabel(l, line.date);
    final child = line.lane == null ? null : laneNames[line.lane];
    final carer = line.carerId == null ? null : firstNames[line.carerId];
    final String body;
    if (carer == null || carer.isEmpty) {
      body = child == null
          ? l.format(KApp.pendingSummaryLineCleared, [day])
          : l.format(KApp.pendingSummaryLineClearedChild, [day, child]);
    } else if (line.isRevert) {
      body = child == null
          ? l.format(KApp.pendingSummaryLineRevert, [day, carer])
          : l.format(KApp.pendingSummaryLineRevertChild, [day, child, carer]);
    } else {
      body = child == null
          ? l.format(KApp.pendingSummaryLineKeep, [day, carer])
          : l.format(KApp.pendingSummaryLineKeepChild, [day, child, carer]);
    }
    final time = line.handoffTime;
    return time == null
        ? body
        : '$body${l.format(KApp.pendingSummaryLineHandoff, [l.formatTimeString(time)])}';
  }

  /// The bullet every day line wears — a plain character, never an emoji
  /// (U-31); WhatsApp shows it as a list.
  static const String bullet = '•';

  /// The editable text the sheet opens with: the title, the greeting with
  /// the count, one line per day (at most [maxLines], then how many more),
  /// the deadline sentence and the lead-in to the link. The link itself is
  /// NOT part of it ([compose]).
  static String draft(
    Localization l, {
    required String targetFirstName,
    required List<SummaryLine> lines,
    required Map<int, String> firstNames,
    Map<int, String> laneNames = const {},
    DateTime? deadline,
    bool? deviceDiffers,
  }) {
    final count = lines.length;
    final name = targetFirstName.trim();
    final hello = switch ((name.isEmpty, count == 1)) {
      (false, true) => l.format(KApp.pendingSummaryHelloOne, [name]),
      (false, false) => l.format(KApp.pendingSummaryHelloMany, [name, count]),
      (true, true) => l[KApp.pendingSummaryHelloOneAnon],
      (true, false) => l.format(KApp.pendingSummaryHelloManyAnon, [count]),
    };
    final shown = lines.take(maxLines).toList();
    final rest = count - shown.length;
    final out = StringBuffer()
      ..writeln('*${l[KApp.pendingSummaryTitle]}*')
      ..writeln(hello);
    for (final line in shown) {
      out.writeln('$bullet ${lineText(l, line, firstNames: firstNames, laneNames: laneNames)}');
    }
    if (rest > 0) {
      out.writeln('$bullet ${rest == 1 ? l[KApp.pendingSummaryMoreOne] : l.format(KApp.pendingSummaryMoreMany, [rest])}');
    }
    if (deadline != null) {
      final when = l.formatFamilyDeadline(deadline, deviceDiffers: deviceDiffers);
      out.writeln(count == 1
          ? l.format(KApp.pendingSummaryDeadlineOne, [when])
          : l.format(KApp.pendingSummaryDeadlineMany, [when]));
    }
    out.write(l[KApp.pendingSummaryLinkLead]);
    return out.toString();
  }

  /// What leaves: the requester's text, then the link alone on the last
  /// line. An emptied field sends the link alone — never nothing.
  static String compose(String text, String link) {
    final t = text.trim();
    return t.isEmpty ? link : InviteFormRules.inviteShareMessage(t, link);
  }

  /// `edited` for analytics: a yes/no, never the text (T-37).
  static bool isEdited(String text, String draft) =>
      text.trim() != draft.trim();

  /// WhatsApp's "click to chat" with the text and no number — the same link
  /// the invitation composer uses (U-70).
  static Uri whatsAppUri(String message) =>
      InviteHelpRules.whatsAppUri(message);

  /// The Sunday that starts [date]'s week — the month grid's first column.
  static DateTime weekStart(DateTime date) {
    final d = dateOnly(date);
    return DateTime(d.year, d.month, d.day - (d.weekday % 7));
  }

  /// The weeks the picture draws for [dates] (the pending days): every
  /// Sunday-first week holding one, in order, at most [maxPictureWeeks];
  /// [moreDays] counts the distinct pending days left out.
  static ({List<DateTime> weeks, int moreDays}) pictureWeeks(
      List<DateTime> dates) {
    final all = <DateTime>{for (final d in dates) weekStart(d)}.toList()
      ..sort();
    final weeks = all.take(maxPictureWeeks).toList();
    final last = weeks.isEmpty
        ? null
        : DateTime(weeks.last.year, weeks.last.month, weeks.last.day + 6);
    final days = <DateTime>{for (final d in dates) dateOnly(d)};
    final more =
        last == null ? 0 : days.where((d) => d.isAfter(last)).length;
    return (weeks: weeks, moreDays: more);
  }

  /// The rows the picture and the lines need: from the day before the first
  /// week (its day 1 is a transition or not depending on it, T-27) to the
  /// last week's Saturday — plus every request day outside them.
  static ({DateTime from, DateTime to}) readRange(
      List<DateTime> weeks, List<DateTime> requestDates) {
    final starts = [
      ...weeks,
      for (final d in requestDates) dateOnly(d),
    ]..sort();
    final ends = [
      for (final w in weeks) DateTime(w.year, w.month, w.day + 6),
      for (final d in requestDates) dateOnly(d),
    ]..sort();
    final first = starts.first;
    return (
      from: DateTime(first.year, first.month, first.day - 1),
      to: ends.last,
    );
  }

  /// The picture's cells: per lane (one lane, `null`, in a single-plan
  /// family; each child's in `per_child`), per week, seven days from Sunday.
  /// Each day reads the mirror's row ([preview]) — the carer it would have,
  /// whether that is a swap (U-72's mark), and whether one of [requests] is
  /// about it (F-12's pending mark). A day nobody planned is a cell with no
  /// carer, never a guessed one.
  static List<PictureLane> pictureLanes({
    required List<DateTime> weeks,
    required List<({int? id, String? name})> lanes,
    required PendingPreview preview,
    required List<SummaryRequest> requests,
  }) {
    final byKey = <String, PreviewRow>{
      for (final r in preview.rows.values) _key(r.lane, r.date): r,
    };
    final pendingKeys = {for (final r in requests) _key(r.lane, r.date)};
    return [
      for (final lane in lanes)
        PictureLane(lane.id, lane.name, [
          for (final w in weeks)
            [
              for (var i = 0; i < 7; i++)
                _cell(DateTime(w.year, w.month, w.day + i), lane.id, byKey,
                    pendingKeys),
            ],
        ]),
    ];
  }

  static PictureCell _cell(DateTime date, int? lane,
      Map<String, PreviewRow> byKey, Set<String> pendingKeys) {
    final key = _key(lane, date);
    final row = byKey[key];
    final actual = row?.actualParentId;
    return PictureCell(
      date: date,
      carerId: row?.effectiveParentId,
      swapped: row != null && actual != null && actual != row.scheduledParentId,
      pending: pendingKeys.contains(key),
    );
  }

  static String _key(int? lane, DateTime d) =>
      '${lane ?? '-'}|${d.year}-${d.month}-${d.day}';

  /// Whether two weeks of the picture follow each other — the picture draws
  /// a gap between weeks that do not (the pending days can be months apart).
  static bool consecutiveWeeks(DateTime a, DateTime b) =>
      DateTime(a.year, a.month, a.day + 7) == dateOnly(b);

  // ── Analytics (T-78): where the sheet opened, how it left ──────────────

  /// The doors — a CLOSED set, an analytics prop.
  static const fromSent = 'sent';
  /// The Hoje card's line (F-117) — gone since U-73's third round; kept so
  /// an old token never breaks the event.
  static const fromToday = 'today';
  /// The preview's banner door (F-117) — gone since U-73; kept likewise.
  static const fromPreview = 'preview';
  /// The app-bar icon (U-73, third round).
  static const fromBar = 'bar';
  static const _froms = {fromSent, fromToday, fromPreview, fromBar};
  static String fromToken(String? raw) =>
      _froms.contains(raw) ? raw! : fromSent;

  /// How it left.
  static const viaWhatsApp = 'whatsapp';
  static const viaShare = 'share';
  static const viaCopy = 'copy';
}
