/// F-115 — "Como fica se aprovar": the plan with every open swap request
/// applied, as the server would write it.
///
/// A MIRROR (§2: the client mirrors, the database enforces). It never decides
/// anything and never writes: approving stays S-25's `approve_swap_request`.
/// What it mirrors, write by write, in the order the requests' days fall:
///
/// * a `pending` request: `UPDATE care_schedules SET actual_parent_id =
///   proposal, handoff_time = proposed time WHERE id = schedule_id` — a
///   request whose day is gone (`schedule_id` NULL) writes nothing;
/// * a `revert_pending` request: `restore_pre_edit_state` — clear the swap
///   (no snapshot reference), delete the day (the day was created by the
///   swapped edit) or restore the snapshot's planned/real carer and time
///   ([RevertRestorePlan], the same plan the client's revert approval reads);
/// * on every write, the T-27 BEFORE trigger (`apply_handoff_transition_rule`):
///   an explicit change of the time clears the parked one; a transition with
///   no time gets the parked one back; a non-transition parks its time;
/// * and, when the day's effective carer changed, the T-45 AFTER trigger
///   (`sync_next_day_handoff`): D+1 in the same lane (F-07) is re-normalised.
///
/// Because the parked time (`handoff_time_backup`) is read too, the preview
/// shows the time that comes back on a day that becomes a transition again —
/// owner, 05/12/2026: the preview is EXACT, not an approximation.
///
/// The rows given must cover every day a request touches plus the day BEFORE
/// the first day shown (the transition of day 1 depends on it).
library;

import 'swap_snapshot.dart';

/// One `care_schedules` row as the simulation needs it.
class PreviewRow {
  final int id;
  final DateTime date;

  /// F-07: the lane — null in a single-plan family.
  final int? lane;
  final int scheduledParentId;
  final int? actualParentId;

  /// "HH:mm:ss" (or "HH:mm") as PostgREST returns it.
  final String? handoffTime;

  /// T-27's parking slot, server-owned: the time a day lost when it stopped
  /// being a transition.
  final String? handoffTimeBackup;

  const PreviewRow({
    required this.id,
    required this.date,
    this.lane,
    required this.scheduledParentId,
    this.actualParentId,
    this.handoffTime,
    this.handoffTimeBackup,
  });

  int get effectiveParentId => actualParentId ?? scheduledParentId;

  PreviewRow _with({
    int? scheduledParentId,
    required int? actualParentId,
    required String? handoffTime,
    required String? handoffTimeBackup,
  }) => PreviewRow(
    id: id,
    date: date,
    lane: lane,
    scheduledParentId: scheduledParentId ?? this.scheduledParentId,
    actualParentId: actualParentId,
    handoffTime: handoffTime,
    handoffTimeBackup: handoffTimeBackup,
  );
}

/// One OPEN `swap_requests` row.
class PreviewRequest {
  final int id;
  final DateTime date;
  final int? scheduleId;

  /// `revert_pending`.
  final bool isRevert;
  final int proposedActualParentId;
  final String? proposedHandoffTime;

  /// For a revert: what `restore_pre_edit_state` does, from the snapshot
  /// (`revertRestorePlan`). Ignored for a plain request.
  final RevertRestorePlan revertPlan;

  const PreviewRequest({
    required this.id,
    required this.date,
    required this.scheduleId,
    this.isRevert = false,
    required this.proposedActualParentId,
    this.proposedHandoffTime,
    this.revertPlan = const RevertClearActualOnly(),
  });
}

/// The rows after every request was approved.
class PendingPreview {
  /// Every row that survives, by id, in its previewed state.
  final Map<int, PreviewRow> rows;

  /// Rows a revert would delete (the day was created by the swapped edit).
  final Set<int> removed;

  /// Rows a request writes (the days with the F-12 pending mark).
  final Set<int> requested;

  const PendingPreview(this.rows, this.removed, this.requested);

  /// The previewed state of [id] — null when the approval deletes the day.
  PreviewRow? operator [](int id) => rows[id];
}

abstract final class PendingPreviewRules {
  /// The rows as the server would leave them after approving every request,
  /// one after the other in date order (ties by id).
  static PendingPreview apply({
    required List<PreviewRow> rows,
    required List<PreviewRequest> requests,
  }) {
    final byId = <int, PreviewRow>{for (final r in rows) r.id: r};
    final byKey = <String, int>{
      for (final r in rows) _key(r.lane, r.date): r.id,
    };
    final removed = <int>{};
    final requested = <int>{};

    PreviewRow? at(int? lane, DateTime date) {
      final id = byKey[_key(lane, date)];
      return id == null ? null : byId[id];
    }

    // T-45: D+1 is re-normalised when D's effective carer changed (or D left).
    void cascade(PreviewRow day, int? dayEffective) {
      final next = at(day.lane, _addDays(day.date, 1));
      if (next == null) return;
      final transition =
          dayEffective == null || dayEffective != next.effectiveParentId;
      byId[next.id] = _normalise(
        next,
        transition,
        time: next.handoffTime,
        backup: next.handoffTimeBackup,
      );
    }

    void write(
      PreviewRow old, {
      required int scheduledParentId,
      required int? actualParentId,
      required String? handoffTime,
    }) {
      // BEFORE trigger: an explicit change of the time wins over the parked one.
      final backup = sameTime(handoffTime, old.handoffTime)
          ? old.handoffTimeBackup
          : null;
      final effective = actualParentId ?? scheduledParentId;
      final previous = at(old.lane, _addDays(old.date, -1));
      final transition =
          previous == null || previous.effectiveParentId != effective;
      final draft = old._with(
        scheduledParentId: scheduledParentId,
        actualParentId: actualParentId,
        handoffTime: handoffTime,
        handoffTimeBackup: backup,
      );
      byId[old.id] = _normalise(
        draft,
        transition,
        time: handoffTime,
        backup: backup,
      );
      if (effective != old.effectiveParentId) cascade(old, effective);
    }

    final ordered = [...requests]
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
    for (final r in ordered) {
      final id = r.scheduleId;
      final old = id == null ? null : byId[id];
      if (old == null) continue; // the server writes nothing either
      requested.add(old.id);
      if (!r.isRevert) {
        write(
          old,
          scheduledParentId: old.scheduledParentId,
          actualParentId: r.proposedActualParentId,
          handoffTime: r.proposedHandoffTime,
        );
        continue;
      }
      switch (r.revertPlan) {
        case RevertClearActualOnly():
          write(
            old,
            scheduledParentId: old.scheduledParentId,
            actualParentId: null,
            handoffTime: old.handoffTime,
          );
        case RevertDeleteDay():
          byId.remove(old.id);
          byKey.remove(_key(old.lane, old.date));
          removed.add(old.id);
          cascade(old, null);
        case RevertRestoreFields(
          :final scheduledParentId,
          :final actualParentId,
          :final handoffTime,
        ):
          write(
            old,
            scheduledParentId: scheduledParentId ?? old.scheduledParentId,
            actualParentId: actualParentId,
            handoffTime: handoffTime,
          );
      }
    }
    return PendingPreview(byId, removed, requested);
  }

  /// The T-27 normalisation: a transition with no time gets the parked one
  /// back; a non-transition parks its time.
  static PreviewRow _normalise(
    PreviewRow row,
    bool transition, {
    required String? time,
    required String? backup,
  }) {
    var t = time;
    var b = backup;
    if (transition) {
      if (t == null && b != null) {
        t = b;
        b = null;
      }
    } else if (t != null) {
      b = t;
      t = null;
    }
    return row._with(
      actualParentId: row.actualParentId,
      handoffTime: t,
      handoffTimeBackup: b,
    );
  }

  /// `IS NOT DISTINCT FROM` on two `time` values — "18:00" and "18:00:00" are
  /// the same instant of the day.
  static bool sameTime(String? a, String? b) {
    if (a == null || b == null) return a == b;
    return _canonical(a) == _canonical(b);
  }

  static String _canonical(String t) {
    final parts = t.split(':');
    String two(int i) =>
        i < parts.length ? parts[i].padLeft(2, '0').substring(0, 2) : '00';
    return '${two(0)}:${two(1)}:${two(2)}';
  }

  /// The entry ("Ver como fica se aprovar") shows only to a caregiver, and
  /// only while the month on screen has an open request (owner, 05/12/2026).
  /// A viewer cannot read `swap_requests` (F-50) — the list is empty anyway.
  static bool entryVisible({
    required int openRequestsInMonth,
    required bool isViewer,
  }) => !isViewer && openRequestsInMonth > 0;

  /// Where the calendar opens when the preview is asked for from elsewhere
  /// (*Para você*, *Enviadas*): the month of the soonest open request from
  /// today on; with only overdue ones, the latest of them; with none, today's
  /// month.
  static DateTime landingMonth(List<DateTime> requestDates, DateTime today) {
    final t = DateTime(today.year, today.month, today.day);
    DateTime? soonest;
    DateTime? latestPast;
    for (final d in requestDates) {
      final day = DateTime(d.year, d.month, d.day);
      if (!day.isBefore(t)) {
        if (soonest == null || day.isBefore(soonest)) soonest = day;
      } else if (latestPast == null || day.isAfter(latestPast)) {
        latestPast = day;
      }
    }
    final pick = soonest ?? latestPast ?? t;
    return DateTime(pick.year, pick.month, 1);
  }

  /// The doors the preview opens from — a CLOSED set, because it rides in
  /// an address (`/?preview=pending&from=…`) and in an analytics prop.
  static const fromCalendar = 'calendar';
  static const fromIncoming = 'incoming';
  static const fromSent = 'sent';
  static const fromLink = 'link';
  static const _froms = {fromCalendar, fromIncoming, fromSent, fromLink};

  /// The `from` of an address, or [fromLink] for anything else.
  static String fromToken(String? raw) =>
      _froms.contains(raw) ? raw! : fromLink;

  /// The address that opens the calendar in preview — consumed once by the
  /// root route, like F-78's `/?plan=first` and F-81's `/?day=`.
  static String location(String from) => Uri(
    path: '/',
    queryParameters: {'preview': 'pending', 'from': fromToken(from)},
  ).toString();

  /// Whether a root address asks for the preview.
  static bool asksPreview(Map<String, String> query) =>
      query['preview'] == 'pending';

  static String _key(int? lane, DateTime d) =>
      '${lane ?? '-'}|${d.year}-${d.month}-${d.day}';

  // Calendar arithmetic, never a Duration: a day is a date, not 24 hours.
  static DateTime _addDays(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);
}
