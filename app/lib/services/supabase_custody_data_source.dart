import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../deep_link_urls.dart';
import 'package:entrelares_db_contracts/models/account_log.dart';
import 'package:entrelares_db_contracts/models/activity_log.dart';
import 'package:entrelares_db_contracts/models/app_notification.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_db_contracts/models/child_event.dart';
import 'package:entrelares_db_contracts/models/child_routine.dart';
import 'package:entrelares_db_contracts/models/chat_message.dart';
import 'package:entrelares_db_contracts/models/expense.dart';
import 'package:entrelares_db_contracts/models/report_attestation.dart';
import 'package:entrelares_db_contracts/models/day_account.dart';
import 'package:entrelares_db_contracts/models/day_account_reply.dart';
import 'package:entrelares_db_contracts/models/history_search_hit.dart';
import 'package:entrelares_db_contracts/models/day_notice.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/family_deletion.dart';
import 'package:entrelares_db_contracts/models/family_invitation.dart';
import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:entrelares_db_contracts/models/invite_info.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/role.dart';
import 'package:entrelares_db_contracts/models/subscription.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'analytics_service.dart';
import 'custody_data_source.dart';

/// The real data source. Mirrors `CustodyService.cs`/`ProfileService.cs` reads
/// and the full-row write, plus the `SwapRequestService.cs` workflow (lote 3);
/// Realtime is NATIVE here — the F-29 JS bridge retires in this stack (the
/// F-23 poll survives as a safety net until the socket proves itself under
/// real load, owner decision 19/08/2026).
class SupabaseCustodyDataSource implements CustodyDataSource {
  final SupabaseClient _client;

  /// "[Dev] " on non-production flavors — leads every stored notification
  /// title (deploy marker, deliberately absent from `params`).
  final String environmentPrefix;

  /// T-37: optional by construction — the workflow must work with analytics
  /// off (dev flavor, tests), and an event may never change what is written.
  @override
  final AnalyticsService? analytics;

  SupabaseCustodyDataSource(this._client,
      {this.environmentPrefix = '', this.analytics});

  /// T-104: every row of [query], however many. PostgREST cuts a response at
  /// `max_rows` (1,000 locally, the hosted default) with a plain 200, so a
  /// list read in ONE request silently loses whatever sorts last once a family
  /// passes the cap — the newest texts, the end of a year. The first page
  /// asks for the exact count and the loop advances by what each page really
  /// returned, so it does not depend on the server's cap: a smaller cap means
  /// more pages, never fewer rows. [query] must build a FRESH request each
  /// call and order on a unique key (an `id` tie-breaker), or rows can slide
  /// between pages.
  Future<List<Map<String, dynamic>>> _allPages(
      PostgrestTransformBuilder<PostgrestList> Function() query) async {
    const page = 1000;
    final first = await query().range(0, page - 1).count(CountOption.exact);
    final rows = <Map<String, dynamic>>[...first.data];
    while (rows.length < first.count) {
      final next = await query().range(rows.length, rows.length + page - 1);
      if (next.isEmpty) break;
      rows.addAll(next);
    }
    return rows;
  }

  /// T-104: ids split so an `in.(...)` filter keeps the URL short.
  static Iterable<List<int>> _chunks(List<int> ids, [int size = 150]) sync* {
    for (var i = 0; i < ids.length; i += size) {
      yield ids.sublist(i, i + size > ids.length ? ids.length : i + size);
    }
  }

  @override
  Future<List<Member>> fetchMembers() async {
    // S-27: through `family_members()`, not a select on `profiles` — a viewer
    // reads only their own row directly, and the RPC gives them the family
    // with every other member's e-mail left out.
    final rows = await _client.rpc<List<dynamic>>('family_members');
    return [
      for (final row in rows)
        Member.fromJson(Map<String, dynamic>.from(row as Map))
    ];
  }

  @override
  Future<Member?> fetchOwnProfile() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _client
        .from('profiles')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    return row == null ? null : Member.fromJson(row);
  }

  @override
  Future<void> updateOwnLanguage(int profileId, String languageCode) async {
    await _client
        .from('profiles')
        .update({'language': languageCode}).eq('id', profileId);
  }

  @override
  Future<void> updateDetectedLanguage(
      int profileId, String languageCode) async {
    await _client
        .from('profiles')
        .update({'language_detected': languageCode}).eq('id', profileId);
  }

  @override
  Future<List<CareSchedule>> fetchMonth(int year, int month) async {
    final first = DateTime(year, month, 1);
    final last = DateTime(year, month + 1, 0);
    final rows = await _client
        .from('care_schedules')
        .select()
        .gte('schedule_date', CareSchedule.isoDate(first))
        .lte('schedule_date', CareSchedule.isoDate(last))
        .order('schedule_date', ascending: true);
    return rows.map(CareSchedule.fromJson).toList();
  }

  @override
  Future<List<CareSchedule>> fetchUpcoming(DateTime from, int days) async {
    final rows = await _client
        .from('care_schedules')
        .select()
        .gte('schedule_date', CareSchedule.isoDate(from))
        .lte('schedule_date',
            CareSchedule.isoDate(from.add(Duration(days: days))))
        .order('schedule_date', ascending: true);
    return rows.map(CareSchedule.fromJson).toList();
  }

  @override
  Future<DateTime?> fetchLastPlannedDay() async {
    // F-07 (PR 5c): the SAME last day the F-70 reminders use
    // (`family_plan_last_day`): only the current mode's lanes count, and in a
    // per-child plan the end is the first child's plan to run out.
    final result = await _client.rpc<dynamic>('my_plan_last_day');
    if (result is! String) return null;
    return DateTime.tryParse(result);
  }

  @override
  Future<Family?> fetchOwnFamily() async {
    // Same shape as the web's GetMyFamilyAsync: a plain RLS-scoped select,
    // first row or null — never the is_premium() RPC (the mirror exists so
    // no extra round-trip is needed).
    final rows = await _client.from('families').select().limit(1);
    return rows.isEmpty ? null : Family.fromJson(rows.first);
  }

  /// T-112: the owner's rule is that the app reads `app_settings` ONCE per
  /// opening (25/09/2026) — yet five screens asked for it on every load, each
  /// a round trip to us-west-2. The first good read is kept for the process
  /// and the signed-in user it was read for; reads asked while one is in
  /// flight share it, so the boot can start it beside the profile and the
  /// calendar picks it up instead of asking again. An empty answer (RLS with
  /// no session yet) or a failure is never kept: the next caller reads again.
  Map<String, String>? _settings;
  String? _settingsUser;
  Future<Map<String, String>>? _settingsInFlight;

  @override
  Future<Map<String, String>> fetchPublicSettings() {
    final uid = _client.auth.currentUser?.id;
    final kept = _settings;
    if (kept != null && uid != null && _settingsUser == uid) {
      return Future.value(kept);
    }
    return _settingsInFlight ??=
        _readPublicSettings(uid).whenComplete(() => _settingsInFlight = null);
  }

  Future<Map<String, String>> _readPublicSettings(String? uid) async {
    final rows = await _client.from('app_settings').select('key, value');
    final values = {
      for (final row in rows)
        (row['key'] as String): (row['value'] as String? ?? ''),
    };
    if (values.isNotEmpty && uid != null && uid == _client.auth.currentUser?.id) {
      _settings = values;
      _settingsUser = uid;
    }
    return values;
  }

  @override
  Future<Subscription?> fetchSubscription() async {
    // Fail closed like the web's GetSubscriptionAsync: a read that blows up
    // (RLS, offline, a shape we do not know) becomes "no subscription", which
    // sends the Premium section to the waitlist/offer — never to a management
    // panel for a row we could not confirm.
    try {
      final rows = await _client.from('subscriptions').select().limit(1);
      return rows.isEmpty ? null : Subscription.fromJson(rows.first);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<BillingHistoryEntry>> fetchBillingHistory() async {
    // Admin-only by DB rule; a non-admin never reaches here because the UI
    // does not offer the panel, and if it did the RPC would refuse.
    final data = await _client.rpc('get_billing_history');
    final rows = (data as List?) ?? const [];
    return rows
        .map((row) =>
            BillingHistoryEntry.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<bool> hasRegisteredPremiumInterest() async {
    final rows = await _client.from('premium_interest').select('id').limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<void> registerPremiumInterest({String? feature}) async {
    final tag = feature?.trim();
    await _client.rpc('register_premium_interest',
        params: tag == null || tag.isEmpty ? null : {'p_feature': tag});
  }

  @override
  Future<String> startCheckout(String cycle) =>
      _invokeBillingForUrl({'action': 'checkout', 'cycle': cycle});

  @override
  Future<String> startAvulso(String cycle) =>
      _invokeBillingForUrl({'action': 'avulso', 'cycle': cycle});

  @override
  Future<void> verifyStorePurchase({
    required String productId,
    required String purchaseToken,
  }) async {
    try {
      await _client.functions.invoke('billing-store-verify', body: {
        'product_id': productId,
        'purchase_token': purchaseToken,
      });
    } on FunctionException catch (e) {
      throw BillingRefused(_functionErrorText(e));
    }
  }

  @override
  Future<void> cancelSubscription() => _invokeBilling({'action': 'cancel'});

  @override
  Future<void> reactivateSubscription() =>
      _invokeBilling({'action': 'reactivate'});

  @override
  Future<String> overdueInvoiceUrl() =>
      _invokeBillingForUrl({'action': 'overdue_invoice'});

  /// The `billing-checkout` function, which owns every money action. Calls
  /// stay OUTSIDE any retry by construction (the web says it plainly: starting
  /// a checkout twice on a retry would create two payment links, and a retried
  /// reactivate would schedule two subscriptions).
  Future<void> _invokeBilling(Map<String, dynamic> body) async {
    try {
      await _client.functions.invoke('billing-checkout', body: body);
    } on FunctionException catch (e) {
      throw BillingRefused(_functionErrorText(e));
    }
  }

  /// The checkout variants, which answer with a payment URL. A success with no
  /// `url` is a refusal too: sending the family nowhere is worse than saying
  /// the attempt failed.
  Future<String> _invokeBillingForUrl(Map<String, dynamic> body) async {
    try {
      final response =
          await _client.functions.invoke('billing-checkout', body: body);
      final data = response.data;
      if (data is Map && data['url'] is String) {
        final url = (data['url'] as String).trim();
        if (url.isNotEmpty) return url;
      }
      throw const BillingRefused();
    } on FunctionException catch (e) {
      throw BillingRefused(_functionErrorText(e));
    }
  }

  @override
  Future<CareSchedule?> fetchDay(DateTime date, {int? childId}) async {
    final query = _client
        .from('care_schedules')
        .select()
        .eq('schedule_date', CareSchedule.isoDate(date));
    final row = await (childId == null
            ? query.isFilter('child_id', null)
            : query.eq('child_id', childId))
        .maybeSingle();
    return row == null ? null : CareSchedule.fromJson(row);
  }

  @override
  Future<void> insertDay(CareSchedule day) async {
    await _client.from('care_schedules').insert(day.toInsertJson());
  }

  @override
  Future<void> updateDay(CareSchedule day) async {
    await _client
        .from('care_schedules')
        .update(day.toUpdateJson())
        .eq('id', day.id);
  }

  @override
  Future<void> deleteDay(int id) async {
    await _client.from('care_schedules').delete().eq('id', id);
  }

  @override
  Future<ScheduleRangeResult> clearScheduleRange(DateTime from, DateTime to,
      {int? childId}) async {
    final result = await _client.rpc<dynamic>('clear_schedule_range', params: {
      'p_from': CareSchedule.isoDate(from),
      'p_to': CareSchedule.isoDate(to),
      'p_child_id': ?childId,
    });
    return ScheduleRangeResult.fromJson(Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<HandoffRangeResult> setHandoffTimeRange(
      DateTime from, DateTime? to, HandoffTime time,
      {int? childId}) async {
    final result =
        await _client.rpc<dynamic>('set_handoff_time_range', params: {
      'p_from': CareSchedule.isoDate(from),
      'p_to': to == null ? null : CareSchedule.isoDate(to),
      'p_time': '${time.hour.toString().padLeft(2, '0')}:'
          '${time.minute.toString().padLeft(2, '0')}:00',
      'p_child_id': ?childId,
    });
    return HandoffRangeResult.fromJson(Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<int> setScheduleMode(String mode, {int? baseChildId}) async {
    final result = await _client.rpc<dynamic>('set_schedule_mode', params: {
      'p_mode': mode,
      'p_base_child_id': baseChildId,
    });
    return (Map<String, dynamic>.from(result as Map)['days'] as int?) ?? 0;
  }

  @override
  Future<ScheduleRangeResult> replaceScheduleRange(
      DateTime from, DateTime to, List<CareSchedule> days,
      {int? childId}) async {
    final result =
        await _client.rpc<dynamic>('replace_schedule_range', params: {
      'p_from': CareSchedule.isoDate(from),
      'p_to': CareSchedule.isoDate(to),
      // The same wire shape as a plain insert (actual_parent_id travels
      // null: the wizard never plans a swap).
      'p_days': [for (final d in days) d.toInsertJson()],
      'p_child_id': ?childId,
    });
    return ScheduleRangeResult.fromJson(Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<int> bulkInsertNewDays(List<CareSchedule> days,
      {void Function(int percent)? onProgress}) async {
    if (days.isEmpty) return 0;
    final dates = days.map((d) => d.scheduleDate).toList()
      ..sort((a, b) => a.compareTo(b));
    final first = dates.first;
    final last = dates.last;

    // F-07: a batch is one lane (the wizard plans one child at a time), and
    // "already assigned" means assigned IN that lane.
    final lane = days.first.childId;
    Future<Set<String>> existingDates() async {
      final query = _client
          .from('care_schedules')
          .select('schedule_date')
          .gte('schedule_date', CareSchedule.isoDate(first))
          .lte('schedule_date', CareSchedule.isoDate(last));
      final rows = await (lane == null
          ? query.isFilter('child_id', null)
          : query.eq('child_id', lane));
      return {for (final r in rows) r['schedule_date'] as String};
    }

    final existing = await existingDates();
    onProgress?.call(20);

    // T-105: the family's day — the server refuses past days by its clock.
    final today = FamilyTime.today();
    final toInsert = [
      for (final d in days)
        // Past days are immutable; already-assigned days are kept.
        if (!d.scheduleDate.isBefore(today) &&
            !existing.contains(CareSchedule.isoDate(d.scheduleDate)))
          d,
    ];
    onProgress?.call(30);
    if (toInsert.isEmpty) {
      onProgress?.call(100);
      return 0;
    }

    // T-33: another member may create one of these days between the check and
    // the batch INSERT — on the UNIQUE(family, date) collision, re-fetch,
    // drop the collided days and retry the remainder once (web mirror).
    Future<int> insertBatch(List<CareSchedule> batch) async {
      try {
        await _client
            .from('care_schedules')
            .insert([for (final d in batch) d.toInsertJson()]);
        return batch.length;
      } catch (e) {
        if (!isUniqueDayConflict(e.toString())) rethrow;
        final fresh = await existingDates();
        final remainder = [
          for (final d in batch)
            if (!fresh.contains(CareSchedule.isoDate(d.scheduleDate))) d,
        ];
        if (remainder.isEmpty) return 0;
        await _client
            .from('care_schedules')
            .insert([for (final d in remainder) d.toInsertJson()]);
        return remainder.length;
      }
    }

    const batchSize = 10;
    final totalBatches = (toInsert.length + batchSize - 1) ~/ batchSize;
    var inserted = 0;
    var batchesDone = 0;
    for (var i = 0; i < toInsert.length; i += batchSize) {
      final end =
          i + batchSize > toInsert.length ? toInsert.length : i + batchSize;
      inserted += await insertBatch(toInsert.sublist(i, end));
      batchesDone++;
      onProgress?.call(30 + (batchesDone * 70 ~/ totalBatches));
    }
    return inserted;
  }

  /// Channel topics must be unique per subscription — two subscribers on the
  /// same name would collide in the Realtime client.
  int _channelSeq = 0;

  void Function(RealtimeSubscribeStatus, Object?)? _statusCallback(
          void Function(bool connected)? onStatus) =>
      onStatus == null
          ? null
          : (status, _) =>
              onStatus(status == RealtimeSubscribeStatus.subscribed);

  @override
  Future<void Function()> watchChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    final channel = _client
        .channel('care_schedules_changes_${_channelSeq++}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'care_schedules',
          callback: (_) => onChange(),
        )
        .subscribe(_statusCallback(onStatus));
    return () => _client.removeChannel(channel);
  }

  // ── Lote 3: swap-approval workflow (mirror of SwapRequestService.cs) ──────

  static String _nowUtcIso() => DateTime.now().toUtc().toIso8601String();

  @override
  Future<List<SwapRequest>> fetchFrozenRequestsForMonth(
      int year, int month) async {
    final first = DateTime(year, month, 1);
    final last = DateTime(year, month + 1, 0);

    // NEVER shortcut a month for being in the past. An open request OUTLIVES
    // its day — that is the ATRASADO state the whole workflow models, and the
    // day-protection trigger exempts the request's target precisely so it can
    // still be completed. A guard here blanked a whole month the moment it
    // ended: the ⏳/🔔 badge, the frozen panel on tap and the resolve sheet's
    // count all come from this list, so a request pending across the turn of
    // the month became unapprovable and uncancellable from the calendar
    // (found in production on 01/09/2026, on a request for 31/08).
    //
    // Filter server-side: months with a long history hold many resolved
    // requests — only the open (frozen) ones matter here.
    final rows = await _client
        .from('swap_requests')
        .select()
        .gte('schedule_date', CareSchedule.isoDate(first))
        .lte('schedule_date', CareSchedule.isoDate(last))
        .inFilter('status', ['pending', 'revert_pending']);
    return rows.map(SwapRequest.fromJson).toList();
  }

  @override
  Future<List<SwapRequest>> fetchOpenRequests() async {
    // Server-side filter: only the handful of open requests, never the
    // family's history. Past dates included — an open request outlives its
    // day (ATRASADO), and approving it still writes it.
    final rows = await _client
        .from('swap_requests')
        .select()
        .inFilter('status', ['pending', 'revert_pending']).order(
            'schedule_date',
            ascending: true);
    return rows.map(SwapRequest.fromJson).toList();
  }

  @override
  Future<Map<int, Object?>> fetchPreEditSnapshots(List<int> logIds) async {
    if (logIds.isEmpty) return const {};
    final rows = await _client
        .from('activity_logs')
        .select('id, old_data')
        .inFilter('id', logIds);
    return {
      for (final id in logIds) id: null,
      for (final r in rows) r['id'] as int: r['old_data'],
    };
  }

  @override
  Future<List<SwapRequest>> fetchPendingForMe(int myProfileId) async {
    // Server-side filter: this backs the nav badge, so it must return only
    // the handful of open requests, not the full history.
    final rows = await _client
        .from('swap_requests')
        .select()
        .eq('target_profile_id', myProfileId)
        .inFilter('status', ['pending', 'revert_pending']).order('created_at',
            ascending: false, nullsFirst: false);
    return rows.map(SwapRequest.fromJson).toList();
  }

  @override
  Future<List<SwapRequest>> fetchSentRequests(int myProfileId) async {
    final rows = await _client
        .from('swap_requests')
        .select()
        .eq('requesting_profile_id', myProfileId)
        .order('created_at', ascending: false, nullsFirst: false)
        .limit(100);
    return rows.map(SwapRequest.fromJson).toList();
  }

  Future<SwapRequest> _fetchRequest(int id) async {
    final row =
        await _client.from('swap_requests').select().eq('id', id).maybeSingle();
    if (row == null) throw StateError('Solicitação não encontrada.');
    return SwapRequest.fromJson(row);
  }

  /// The revert links back to the swap it undoes: the most recently resolved
  /// approved request on that date.
  Future<SwapRequest?> _approvedRequestForDate(DateTime date,
      {int? childId}) async {
    final query = _client
        .from('swap_requests')
        .select()
        .eq('schedule_date', CareSchedule.isoDate(date))
        .eq('status', 'approved');
    final rows = await (childId == null
            ? query.isFilter('child_id', null)
            : query.eq('child_id', childId))
        .order('resolved_at', ascending: false, nullsFirst: false)
        .limit(1);
    return rows.isEmpty ? null : SwapRequest.fromJson(rows.first);
  }

  /// The newest activity_logs row for a date is the one just written by the
  /// base-schedule upsert that precedes [createSwapRequest], so its old_data
  /// is the day's pre-edit snapshot (id is a monotonic identity).
  Future<int?> _latestLogIdForDate(DateTime date, {int? childId}) async {
    final query = _client
        .from('activity_logs')
        .select('id')
        .eq('affected_date', CareSchedule.isoDate(date));
    final rows = await (childId == null
            ? query.isFilter('child_id', null)
            : query.eq('child_id', childId))
        .order('id', ascending: false)
        .limit(1);
    return rows.isEmpty ? null : rows.first['id'] as int?;
  }

  Future<Object?> _fetchOldData(int logId) async {
    final row = await _client
        .from('activity_logs')
        .select('old_data')
        .eq('id', logId)
        .maybeSingle();
    return row?['old_data'];
  }

  /// Inserts the drafts WITHOUT representation (the SELECT policy restricts
  /// each user to their own notifications — returning the row inserted for
  /// the other parent would raise RLS 42501). Best-effort drafts (the F-28
  /// family fan-out) swallow their own failures.
  Future<void> _insertNotifications(
      List<NotificationDraft> drafts, int swapRequestId) async {
    for (final d in drafts) {
      final row = {
        'recipient_profile_id': d.recipientProfileId,
        'type': d.type,
        'title': d.title,
        'message': d.message,
        'params': d.params,
        'swap_request_id': swapRequestId,
        'is_read': false,
        'created_at': _nowUtcIso(),
      };
      if (d.bestEffort) {
        try {
          await _client.from('notifications').insert(row);
        } catch (_) {/* informational only */}
      } else {
        await _client.from('notifications').insert(row);
      }
    }
  }

  /// F-20: no urgency in the payload — the Edge Function computes the
  /// priority tag at SEND time from the request itself. Best-effort: e-mail
  /// failures never fail the workflow.
  Future<void> _sendSwapEmail(int swapRequestId, String emailType) async {
    try {
      await _client.functions.invoke('send-swap-email', body: {
        'swapRequestId': swapRequestId,
        'emailType': emailType,
        'environmentPrefix': environmentPrefix,
      });
    } catch (_) {/* best-effort */}
  }

  @override
  Future<void> createSwapRequest({
    required CareSchedule schedule,
    required int proposedActualParentId,
    String? proposedHandoffTime,
    String? requestMessage,
    required Member myProfile,
    required List<Member> allProfiles,
  }) async {
    final message = normalizeFreeText(requestMessage);

    // F-28: scenario-C gate — the DB does not hold this one (two-party
    // approval principle), so the mirror must refuse exactly like the web.
    if (!requesterParticipates(
        requesterId: myProfile.id,
        scheduledParentId: schedule.scheduledParentId,
        proposedActualParentId: proposedActualParentId)) {
      throw StateError(
          'Somente o responsável planejado do dia ou quem se propõe a assumir pode abrir a troca.');
    }

    // The approver is always the party that is NOT the requester.
    final approverId = myProfile.id == schedule.scheduledParentId
        ? proposedActualParentId
        : schedule.scheduledParentId;
    final target = allProfiles.where((p) => p.id == approverId).firstOrNull;
    if (target == null) {
      throw StateError('Perfil do responsável para aprovação não encontrado.');
    }

    // Tag at this instant — only for the point-in-time notification title;
    // display badges stay dynamic (F-20).
    final creationTag = computePriorityTag(
        schedule.scheduleDate, proposedHandoffTime, FamilyTime.now());

    // Snapshot reference (F-26): the base schedule was just upserted by the
    // caller, so the newest audit log for this date holds the pre-edit
    // old_data used to fully restore the day if this swap is later reverted.
    final preEditLogId = await _latestLogIdForDate(schedule.scheduleDate,
        childId: schedule.childId);

    final now = _nowUtcIso();
    final inserted = await _client
        .from('swap_requests')
        .insert({
          'schedule_date': CareSchedule.isoDate(schedule.scheduleDate),
          'schedule_id': schedule.id == 0 ? null : schedule.id,
          'requesting_profile_id': myProfile.id,
          'target_profile_id': approverId,
          'previous_actual_parent_id': schedule.actualParentId,
          'proposed_actual_parent_id': proposedActualParentId,
          'proposed_handoff_time': proposedHandoffTime,
          'status': 'pending',
          'request_message': message,
          'pre_edit_log_id': preEditLogId,
          'created_at': now,
          'updated_at': now,
        })
        .select('id')
        .single();
    final requestId = inserted['id'] as int;

    final drafts = composeSwapCreated(
      scheduleDate: schedule.scheduleDate,
      requesterId: myProfile.id,
      requesterName: myProfile.fullName,
      targetId: target.id,
      targetName: target.fullName,
      targetIsProposed: approverId == proposedActualParentId,
      creationTag: creationTag,
      requestMessage: message,
      environmentPrefix: environmentPrefix,
    );
    await _insertNotifications(drafts, requestId);
    await _sendSwapEmail(requestId, 'swap_requested');

    // T-37: core-engagement signal (no PII — only the scenario). Fired AFTER
    // the workflow completed, and never awaited: analytics can neither delay
    // nor break a swap.
    unawaited(analytics?.trackEvent(AnalyticsEvents.swapRequested, props: {
          'scenario': approverId == proposedActualParentId ? 'A' : 'B',
        }) ??
        Future<void>.value());
  }

  /// S-25: every answer to a request is ONE server transaction —
  /// `approve_swap_request` / `reject_swap_request` / `cancel_swap_request`
  /// lock the request, move only an OPEN one, apply exactly the proposal (or
  /// restore the pre-edit snapshot, for a revert) and insert the
  /// notifications composed here, all or nothing. The client used to run the
  /// day, the status and the notices as separate writes: two people answering
  /// at once, or a dropped connection, left contradictory states behind.
  /// Returns whether this call changed anything — a retry of an answer that
  /// already landed is a no-op ([SwapAlreadyAnswered] when the request was
  /// answered otherwise).
  Future<bool> _answer(String rpc, Map<String, dynamic> params,
      List<NotificationDraft> drafts) async {
    try {
      final result = await _client.rpc<dynamic>(rpc, params: {
        ...params,
        'p_notifications': [
          for (final d in drafts)
            {
              'recipient_profile_id': d.recipientProfileId,
              'type': d.type,
              'title': d.title,
              'message': d.message,
              'params': d.params,
            }
        ],
      });
      return result is Map && result['changed'] == true;
    } on PostgrestException catch (e) {
      if (isSwapAlreadyAnswered(e.message)) throw SwapAlreadyAnswered(e.message);
      rethrow;
    }
  }

  @override
  Future<void> approveSwap(int swapRequestId,
      {String? approvalNote, required List<Member> allProfiles}) async {
    final request = await _fetchRequest(swapRequestId);
    final note = normalizeFreeText(approvalNote); // F-44
    final drafts = composeSwapApproved(
      scheduleDate: request.scheduleDate,
      requestingProfileId: request.requestingProfileId,
      targetProfileId: request.targetProfileId,
      proposedActualParentId: request.proposedActualParentId,
      approvalNote: note,
      allProfiles: [for (final p in allProfiles) p.toView()],
      environmentPrefix: environmentPrefix,
    );
    final changed = await _answer('approve_swap_request',
        {'p_id': swapRequestId, 'p_note': note}, drafts);
    if (!changed) return;
    await _sendSwapEmail(swapRequestId, 'approved');
    _trackAnswer('approved', 'swap');
  }

  @override
  Future<void> rejectSwap(int swapRequestId,
      {String? reason, required List<Member> allProfiles}) async {
    final request = await _fetchRequest(swapRequestId);
    final drafts = composeSwapRejected(
      scheduleDate: request.scheduleDate,
      requestingProfileId: request.requestingProfileId,
      targetProfileId: request.targetProfileId,
      reason: reason,
      allProfiles: [for (final p in allProfiles) p.toView()],
      environmentPrefix: environmentPrefix,
    );
    final changed = await _answer('reject_swap_request',
        {'p_id': swapRequestId, 'p_reason': reason}, drafts);
    if (!changed) return;
    await _sendSwapEmail(swapRequestId, 'rejected');
    _trackAnswer('rejected', 'swap');
  }

  @override
  Future<void> cancelSwap(int swapRequestId,
      {required List<Member> allProfiles}) async {
    final request = await _fetchRequest(swapRequestId);
    final drafts = composeSwapCancelled(
      scheduleDate: request.scheduleDate,
      targetProfileId: request.targetProfileId,
      allProfiles: [for (final p in allProfiles) p.toView()],
      environmentPrefix: environmentPrefix,
    );
    final changed =
        await _answer('cancel_swap_request', {'p_id': swapRequestId}, drafts);
    if (!changed) return;
    await _sendSwapEmail(swapRequestId, 'cancelled');
    _trackAnswer('cancelled', 'swap');
  }

  @override
  Future<void> requestRevert({
    required DateTime scheduleDate,
    required int currentActualProfileId,
    required int scheduledParentId,
    String? requestMessage,
    bool restoreNotes = false,
    required Member myProfile,
    required List<Member> allProfiles,
    int? childId,
    int? scheduleId,
  }) async {
    final message = normalizeFreeText(requestMessage);

    // The approver is always the party that is NOT the requester.
    final approverId = myProfile.id == scheduledParentId
        ? currentActualProfileId
        : scheduledParentId;
    final approver = allProfiles.where((p) => p.id == approverId).firstOrNull;
    if (approver == null) {
      throw StateError('Perfil do responsável para aprovação não encontrado.');
    }

    // Find the approved swap for this date to link back (F-26) and read the
    // day's current handoff time for the urgency tag.
    final approvedRequest =
        await _approvedRequestForDate(scheduleDate, childId: childId);
    String? currentHandoffTime;
    // F-07: the approved request's row, or — when a plan-mode switch took it —
    // the lane's own row, which the server stamps the lane from.
    final approvedScheduleId = approvedRequest?.scheduleId ?? scheduleId;
    if (approvedScheduleId != null) {
      final row = await _client
          .from('care_schedules')
          .select('handoff_time')
          .eq('id', approvedScheduleId)
          .maybeSingle();
      currentHandoffTime = row?['handoff_time'] as String?;
    }

    final creationTag =
        computePriorityTag(scheduleDate, currentHandoffTime, FamilyTime.now());

    final now = _nowUtcIso();
    final inserted = await _client
        .from('swap_requests')
        .insert({
          'schedule_date': CareSchedule.isoDate(scheduleDate),
          'schedule_id': approvedScheduleId,
          'requesting_profile_id': myProfile.id,
          'target_profile_id': approverId,
          'previous_actual_parent_id': currentActualProfileId,
          'proposed_actual_parent_id': scheduledParentId,
          'proposed_handoff_time': currentHandoffTime,
          'status': 'revert_pending',
          'request_message': message,
          // F-47: the requester's answer travels with the request — the
          // restore runs later and on the other side.
          'revert_notes': restoreNotes,
          'pre_edit_log_id': approvedRequest?.preEditLogId,
          'created_at': now,
          'updated_at': now,
        })
        .select('id')
        .single();
    final requestId = inserted['id'] as int;

    final drafts = composeRevertRequested(
      scheduleDate: scheduleDate,
      requesterId: myProfile.id,
      requesterName: myProfile.fullName,
      approverId: approver.id,
      approverName: approver.fullName,
      creationTag: creationTag,
      requestMessage: message,
      environmentPrefix: environmentPrefix,
    );
    await _insertNotifications(drafts, requestId);
    await _sendSwapEmail(requestId, 'revert_requested');
  }

  /// F-118: `approve_swap_requests` — S-25's own approval for each id, in
  /// one transaction. The drafts are the ones a single approval would send,
  /// each tagged with its `request_id`; the server keeps those of the
  /// requests that actually changed and writes ONE notification per reader
  /// (the single draft as is when that reader has only one). No e-mail call:
  /// approvals are push and in-app only since F-59.
  @override
  Future<ApproveAllResult> approveSwaps(List<SwapRequest> requests,
      {String? approvalNote, required List<Member> allProfiles}) async {
    final note = normalizeFreeText(approvalNote); // F-44
    final views = [for (final p in allProfiles) p.toView()];
    final notifications = <Map<String, dynamic>>[
      for (final r in requests)
        for (final d in (r.isRevertPending
            ? composeRevertApproved
            : composeSwapApproved)(
          scheduleDate: r.scheduleDate,
          requestingProfileId: r.requestingProfileId,
          targetProfileId: r.targetProfileId,
          proposedActualParentId: r.proposedActualParentId,
          approvalNote: note,
          allProfiles: views,
          environmentPrefix: environmentPrefix,
        ))
          {
            'request_id': r.id,
            'recipient_profile_id': d.recipientProfileId,
            'type': d.type,
            'title': d.title,
            'message': d.message,
            'params': d.params,
          },
    ];
    final raw = await _client.rpc<dynamic>('approve_swap_requests', params: {
      'p_ids': [for (final r in requests) r.id],
      'p_note': note,
      'p_notifications': notifications,
    });
    final result = ApproveAllResult.fromJson(raw);
    final byId = {for (final r in requests) r.id: r};
    for (final id in result.approved) {
      _trackAnswer('approved',
          byId[id]?.isRevertPending == true ? 'revert' : 'swap');
    }
    return result;
  }

  @override
  Future<void> approveRevert(int swapRequestId,
      {String? approvalNote, required List<Member> allProfiles}) async {
    final request = await _fetchRequest(swapRequestId);
    final note = normalizeFreeText(approvalNote); // F-44
    final drafts = composeRevertApproved(
      scheduleDate: request.scheduleDate,
      requestingProfileId: request.requestingProfileId,
      targetProfileId: request.targetProfileId,
      proposedActualParentId: request.proposedActualParentId,
      approvalNote: note,
      allProfiles: [for (final p in allProfiles) p.toView()],
      environmentPrefix: environmentPrefix,
    );
    // S-25: the restore (F-26/F-47) runs on the server, in the same
    // transaction — `restore_pre_edit_state`, the function the auto-approval
    // already used.
    final changed = await _answer('approve_swap_request',
        {'p_id': swapRequestId, 'p_note': note}, drafts);
    if (!changed) return;
    await _sendSwapEmail(swapRequestId, 'revert_approved');
    _trackAnswer('approved', 'revert');
  }

  @override
  Future<void> rejectRevert(int swapRequestId,
      {String? reason, required List<Member> allProfiles}) async {
    final request = await _fetchRequest(swapRequestId);
    final drafts = composeRevertRejected(
      scheduleDate: request.scheduleDate,
      requestingProfileId: request.requestingProfileId,
      targetProfileId: request.targetProfileId,
      reason: reason,
      allProfiles: [for (final p in allProfiles) p.toView()],
      environmentPrefix: environmentPrefix,
    );
    final changed = await _answer('reject_swap_request',
        {'p_id': swapRequestId, 'p_reason': reason}, drafts);
    if (!changed) return;
    await _sendSwapEmail(swapRequestId, 'revert_rejected');
    _trackAnswer('rejected', 'revert');
  }

  @override
  Future<void> cancelRevert(int swapRequestId,
      {required List<Member> allProfiles}) async {
    final request = await _fetchRequest(swapRequestId);
    final drafts = composeRevertCancelled(
      scheduleDate: request.scheduleDate,
      targetProfileId: request.targetProfileId,
      allProfiles: [for (final p in allProfiles) p.toView()],
      environmentPrefix: environmentPrefix,
    );
    final changed =
        await _answer('cancel_swap_request', {'p_id': swapRequestId}, drafts);
    if (!changed) return;
    await _sendSwapEmail(swapRequestId, 'revert_cancelled');
    _trackAnswer('cancelled', 'revert');
  }

  /// T-78: `swap-answered`, fired after the workflow completed — the
  /// `swap_requested` shape: never awaited, so analytics can neither delay nor
  /// break an answer.
  void _trackAnswer(String action, String kind) => unawaited(analytics
          ?.trackEvent(AnalyticsEvents.swapAnswered,
              props: {'action': action, 'kind': kind}) ??
      Future<void>.value());

  @override
  Future<PreEditNotes?> fetchPreEditNotes(DateTime scheduleDate,
      {int? childId}) async {
    final approvedRequest =
        await _approvedRequestForDate(scheduleDate, childId: childId);
    final preEditLogId = approvedRequest?.preEditLogId;
    if (preEditLogId == null) return null;
    final snapshot = PreEditSnapshot.parse(await _fetchOldData(preEditLogId));
    if (snapshot == null) return null;
    return PreEditNotes(snapshot.notes);
  }

  // ── F-52 aviso de imprevisto ──

  // ── F-67 relato do dia ──

  @override
  Future<List<DayAccount>> fetchDayAccounts(
      DateTime start, DateTime end) async {
    final rows = await _allPages(() => _client
        .from('day_accounts')
        .select()
        .gte('account_date', CareSchedule.isoDate(start))
        .lte('account_date', CareSchedule.isoDate(end))
        .order('account_date')
        .order('created_at')
        .order('id'));
    return rows.map(DayAccount.fromJson).toList();
  }

  @override
  Future<int> addDayAccount({
    required DateTime date,
    required String body,
    int? correctsId,
  }) async {
    final id = await _client.rpc<dynamic>('add_day_account', params: {
      'p_date': CareSchedule.isoDate(date),
      'p_body': body,
      'p_corrects_id': correctsId,
    });
    unawaited(analytics?.trackEvent(AnalyticsEvents.dayAccountSaved,
            props: {'correction': correctsId != null ? 'yes' : 'no'}) ??
        Future<void>.value());
    return id as int;
  }

  // ── F-75 the reply to a relato ──

  @override
  Future<List<DayAccountReply>> fetchDayAccountReplies(
      List<int> accountIds) async {
    if (accountIds.isEmpty) return const [];
    final out = <DayAccountReply>[];
    for (final chunk in _chunks(accountIds)) {
      final rows = await _allPages(() => _client
          .from('day_account_replies')
          .select()
          .inFilter('account_id', chunk)
          .order('created_at', ascending: true)
          .order('id', ascending: true));
      out.addAll(rows.map(DayAccountReply.fromJson));
    }
    out.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return out;
  }

  @override
  Future<int> addDayAccountReply({
    required int accountId,
    required String body,
    int? correctsId,
  }) async {
    final id = await _client.rpc<dynamic>('add_day_account_reply', params: {
      'p_account_id': accountId,
      'p_body': body,
      'p_corrects_id': correctsId,
    });
    unawaited(analytics?.trackEvent(AnalyticsEvents.dayAccountReplySaved,
            props: {'correction': correctsId != null ? 'yes' : 'no'}) ??
        Future<void>.value());
    return id as int;
  }

  // ── F-76 search the Histórico ──

  @override
  Future<List<HistorySearchHit>> searchHistory(String query) async {
    final rows = await _client
        .rpc<dynamic>('search_history', params: {'p_query': query});
    final hits = [
      for (final r in (rows as List? ?? const []))
        HistorySearchHit.fromJson(r as Map<String, dynamic>),
    ];
    // T-37/F-76: the count only — the words never leave the device.
    unawaited(analytics?.trackEvent(AnalyticsEvents.historySearch,
            props: {'results': hits.length}) ??
        Future<void>.value());
    return hits;
  }

  @override
  Future<int> countDayAccountsWrittenToday(int authorId) async {
    // The RPC counts by the day written in São Paulo (UTC−3, no daylight
    // saving since 2019): that day starts at 03:00 UTC.
    final sp = DateTime.now().toUtc().subtract(const Duration(hours: 3));
    final start = DateTime.utc(sp.year, sp.month, sp.day, 3);
    final rows = await _client
        .from('day_accounts')
        .select('id')
        .eq('author_profile_id', authorId)
        .gte('created_at', start.toIso8601String());
    return rows.length;
  }

  @override
  Future<List<DayNotice>> fetchDayNotices(DateTime date) async {
    // The outcome is embedded rather than fetched separately: "is this aviso
    // still open" is the absence of a row, and two round trips is two chances
    // for the banner to show an answered notice as answerable.
    final rows = await _client
        .from('day_notices')
        .select('*, day_notice_outcomes(*)')
        .eq('schedule_date', CareSchedule.isoDate(date))
        .order('created_at', ascending: false);
    return rows.map(DayNotice.fromJson).toList();
  }

  @override
  Future<int> sendDayNotice({
    required String reason,
    int? etaMinutes,
    required String request,
    String? note,
  }) async {
    // No date parameter, on purpose: the RPC reads the clock in
    // `America/Sao_Paulo`, so a device with a wrong date cannot write a notice
    // about a day it is not.
    final id = await _client.rpc<dynamic>('send_day_notice', params: {
      'p_reason': reason,
      'p_eta_minutes': etaMinutes,
      'p_request': request,
      'p_note': note,
    });
    unawaited(analytics?.trackEvent(AnalyticsEvents.dayNoticeSent, props: {
          'reason': reason,
          'request': request,
          'eta': etaMinutes != null ? 'yes' : 'none',
        }) ??
        Future<void>.value());
    return id as int;
  }

  @override
  Future<int?> answerDayNotice({
    required int noticeId,
    required String outcome,
    String? note,
  }) async {
    final swapId = await _client.rpc<dynamic>('answer_day_notice', params: {
      'p_notice_id': noticeId,
      'p_outcome': outcome,
      'p_note': note,
    });
    unawaited(analytics?.trackEvent(AnalyticsEvents.dayNoticeAnswered,
            props: {'outcome': outcome}) ??
        Future<void>.value());
    return swapId as int?;
  }

  @override
  Future<void> cancelDayNotice(int noticeId) async {
    await _client
        .rpc<dynamic>('cancel_day_notice', params: {'p_notice_id': noticeId});
  }

  @override
  Future<List<AppNotification>> fetchNotifications(int myProfileId) async {
    // Newest 100 — the history tab is a recent-activity view (web parity).
    // U-65: without the Conversa's rows — one per text, so a 60-text argument
    // pushed yesterday's approval out of the newest 100. The Conversa has its
    // own counter, and "Todas" one line pointing at it.
    final rows = await _client
        .from('notifications')
        .select()
        .eq('recipient_profile_id', myProfileId)
        .not('type', 'in', '(${PushRouting.chatTypes.join(',')})')
        .order('created_at', ascending: false)
        .limit(100);
    // F-55 PR 4: a "phone only" agenda row exists for the push to render
    // from; the list does not show it.
    return rows
        .map(AppNotification.fromJson)
        .where((n) => n.shownInApp)
        .toList();
  }

  @override
  Future<void> markAllNotificationsRead(int myProfileId) async {
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_profile_id', myProfileId)
        .eq('is_read', false);
  }

  @override
  Future<void> registerPushToken({
    required int myProfileId,
    required String token,
    required String platform,
    PushTargetKind kind = PushTargetKind.token,
    String? deviceLabel,
  }) async {
    // `onConflict: 'token'` and not the primary key: the UNIQUE constraint is
    // on the token, and the row that already holds it may belong to another
    // profile (the same phone, a different sign-in). Upserting re-points it,
    // which is exactly what must happen — the alternative is a 23505 the caller
    // would have to interpret, or a stale row still receiving the previous
    // account's notices.
    //
    // The re-point across profiles is the DATABASE's, not this statement's: a
    // `DO UPDATE` over someone else's row is refused by RLS, correctly, and for
    // a whole day in production it was. The `push_subscriptions_claim_token`
    // trigger clears the previous holder before the INSERT, so this call never
    // reaches the UPDATE branch unless the row is already yours.
    await _client.from('push_subscriptions').upsert({
      'profile_id': myProfileId,
      'token': token,
      'platform': platform,
      'kind': kind.wire,
      'device_label': ?deviceLabel,
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'token');
  }

  @override
  Future<void> touchActivity(String channel) async {
    await _client.rpc('touch_activity', params: {'p_channel': channel});
  }

  @override
  Future<void> deletePushToken(String token) async {
    await _client.from('push_subscriptions').delete().eq('token', token);
  }

  @override
  Future<bool> isDeviceRegistered({
    required int myProfileId,
    required String token,
  }) async {
    // Both columns, though RLS already hides another profile's row: a filter
    // that only works because a policy is doing half of it breaks the day the
    // policy is read as redundant and simplified away.
    final rows = await _client
        .from('push_subscriptions')
        .select('id')
        .eq('profile_id', myProfileId)
        .eq('token', token)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<({bool accountHasPush, DateTime? newestUnreadAt})> fetchPushReach(
      int myProfileId) async {
    final devices = await _client
        .from('push_subscriptions')
        .select('id')
        .eq('profile_id', myProfileId)
        .limit(1);
    final unread = await _client
        .from('notifications')
        .select('created_at')
        .eq('recipient_profile_id', myProfileId)
        .eq('is_read', false)
        .order('created_at', ascending: false)
        .limit(1);
    final at = unread.isEmpty ? null : unread.first['created_at'] as String?;
    return (
      accountHasPush: devices.isNotEmpty,
      newestUnreadAt: at == null ? null : DateTime.parse(at).toUtc(),
    );
  }

  @override
  Future<void Function()> watchWorkflowChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    final channel = _client
        .channel('workflow_changes_${_channelSeq++}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'swap_requests',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          callback: (_) => onChange(),
        )
        .subscribe(_statusCallback(onStatus));
    return () => _client.removeChannel(channel);
  }

  // ── Lote 4: sudo elevation (S-10) ─────────────────────────────────────────

  @override
  Future<String?> elevate(String password) async {
    // Pilot QA round 2 (console): a STALE access token makes `elevate` answer
    // 401 no matter how right the password is, and the user reads "senha
    // incorreta" while typing the correct one. Refresh first, best-effort —
    // if the refresh itself fails the call below reports the real problem.
    try {
      await _client.auth.refreshSession();
    } catch (_) {/* the invoke below surfaces a dead session honestly */}

    try {
      final response = await _client.functions
          .invoke('elevate', body: {'password': password});
      final data = response.data;
      if (data is Map && data['elevated_until'] is String) {
        return data['elevated_until'] as String;
      }
      return null;
    } on FunctionException catch (e) {
      throw ElevationRefused(
        // Pilot lesson 4: the function's own PT-BR text, never a guess.
        serverMessage: _functionErrorText(e),
        wrongPassword: e.status == 401,
        rateLimited: e.status == 429,
      );
    }
  }

  @override
  Future<int> requestElevationCode() async {
    // Same refresh as `elevate`: a stale access token makes the function answer
    // 401 before it ever looks at what was asked, and the user would read a
    // refusal about a code that was never minted.
    try {
      await _client.auth.refreshSession();
    } catch (_) {/* the invoke below surfaces a dead session honestly */}

    try {
      final response =
          await _client.functions.invoke('elevate', body: {'request_code': true});
      final data = response.data;
      final minutes = data is Map ? data['expires_in_minutes'] : null;
      // A success that forgot to say how long the code lasts still sent one —
      // fall back to the mirrored constant rather than refusing.
      return minutes is int ? minutes : SudoRules.codeTtl.inMinutes;
    } on FunctionException catch (e) {
      throw ElevationRefused(
        serverMessage: _functionErrorText(e),
        // 429 here is the resend throttle, and its message says the PREVIOUS
        // code is still valid — which is an instruction, not an error.
        rateLimited: e.status == 429,
      );
    }
  }

  @override
  Future<String?> elevateWithCode(String code) async {
    try {
      await _client.auth.refreshSession();
    } catch (_) {/* as above */}

    try {
      final response = await _client.functions
          .invoke('elevate', body: {'code': SudoRules.normalizeCode(code)});
      final data = response.data;
      if (data is Map && data['elevated_until'] is String) {
        return data['elevated_until'] as String;
      }
      return null;
    } on FunctionException catch (e) {
      throw ElevationRefused(
        serverMessage: _functionErrorText(e),
        wrongCode: e.status == 401,
        rateLimited: e.status == 429,
      );
    }
  }

  // ── Lote 4: sign-up and invitations ───────────────────────────────────────

  @override
  Future<InviteInfo?> fetchInviteInfo(String token) async {
    // A malformed token is answered here: sending it would make the RPC fail
    // on the uuid cast instead of answering "not valid", and the screen wants
    // the same dead end for every unusable token.
    if (!InviteFormRules.isTokenShaped(token)) return null;
    try {
      final data =
          await _client.rpc('get_invite_info', params: {'p_token': token});
      // The RPC returns SETOF — PostgREST hands back a list or a bare object
      // depending on the shape; tolerate both, as the web does.
      final row = data is List ? (data.isEmpty ? null : data.first) : data;
      if (row is! Map) return null;
      return InviteInfo.fromJson(Map<String, dynamic>.from(row));
    } on PostgrestException {
      // The server ANSWERED and refused: as unusable as an unknown token.
      return null;
    } catch (_) {
      // F-88: no answer at all (offline, timeout, the gateway unreachable) —
      // never "convite inválido", which sends the reader back to the ex.
      throw const InviteUnreachable();
    }
  }

  @override
  Future<InvitationPreview?> fetchInvitationPreview(String token) async {
    if (!InviteFormRules.isTokenShaped(token)) return null;
    try {
      final data = await _client
          .rpc<dynamic>('invitation_preview', params: {'p_token': token})
          .timeout(const Duration(seconds: 8));
      if (data is! Map) return null;
      return InvitationPreview.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {
      // Refused, malformed or unreachable: the form stands on its own.
      return null;
    }
  }

  @override
  Future<String?> declineInvitation(String token) async {
    if (!InviteFormRules.isTokenShaped(token)) return null;
    final name = await _client
        .rpc<dynamic>('decline_invitation', params: {'p_token': token})
        .timeout(const Duration(seconds: 10));
    return name is String ? name : null;
  }

  @override
  Future<String?> fetchDeclinedInviter(String token) async {
    if (!InviteFormRules.isTokenShaped(token)) return null;
    try {
      final name = await _client.rpc<dynamic>('invitation_declined_inviter',
          params: {'p_token': token}).timeout(const Duration(seconds: 8));
      return name is String ? name : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> fetchInviteTokenStatus(String token) async {
    if (!InviteFormRules.isTokenShaped(token)) return 'unusable';
    try {
      final status = await _client
          .rpc<dynamic>('invite_token_status', params: {'p_token': token});
      return status is String ? status : 'unusable';
    } catch (_) {
      return 'unusable';
    }
  }

  @override
  Future<PendingInvitationOffer?> fetchMyPendingInvitation() async {
    final data = await _client.rpc<dynamic>('my_pending_invitation');
    final row = data is List ? (data.isEmpty ? null : data.first) : data;
    if (row is! Map || row['token'] == null) return null;
    return PendingInvitationOffer(
      token: '${row['token']}',
      familyName: '${row['family_name'] ?? ''}',
      inviterName: '${row['inviter_name'] ?? ''}',
    );
  }

  @override
  Future<PendingInvitationOffer?> fetchInvitationOfferForToken(
      String token) async {
    if (!InviteFormRules.isTokenShaped(token)) return null;
    final data = await _client.rpc<dynamic>('invitation_offer_for_token',
        params: {'p_token': token});
    final row = data is List ? (data.isEmpty ? null : data.first) : data;
    if (row is! Map || row['token'] == null) return null;
    return PendingInvitationOffer(
      token: '${row['token']}',
      familyName: '${row['family_name'] ?? ''}',
      inviterName: '${row['inviter_name'] ?? ''}',
    );
  }

  @override
  Future<void> joinInvitationFromEmptyFamily(String token) async {
    await _client.rpc<dynamic>('join_invitation_from_empty_family', params: {
      'p_token': token,
      'p_policy_version': PolicyVersions.current,
    });
  }

  @override
  Future<void> signUpFounder({
    required String email,
    required String password,
    required String fullName,
    required String role,
    required String familyName,
    required String languageCode,
    String? referralCode,
    String? referralChannel,
    Acquisition? acquisition,
    String? childFirstName,
  }) async {
    final AuthResponse response;
    final childName = ChildRules.normalize(childFirstName);
    try {
      response = await _client.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: DeepLinkUrls.login,
        // Everything `handle_new_user` needs to build family + profile in ONE
        // transaction. `policy_version` is the S-13 evidence of what was
        // accepted; `language` is what the confirmation e-mail is written in.
        data: {
          'full_name': fullName,
          'role': role,
          'invite_token': '',
          'family_name': familyName,
          'policy_version': PolicyVersions.current,
          'language': languageCode,
          // U-61: the child's first name, when given — the server writes the
          // family's first child and removes the key before the auth row is
          // stored (a child's name never rests on auth.users).
          if (childName.isNotEmpty) ChildRules.signupMetadataKey: childName,
          // F-80: present only when the caller saw the flag on. The server
          // removes both keys before the auth row is stored.
          if (ReferralRules.parseCode(referralCode) case final code?) ...{
            'referral_code': code,
            'referral_channel':
                referralChannel ?? ReferralRules.channel(isWeb: kIsWeb),
          },
          // T-101: the family's source, recorded once by the server; both
          // keys are removed before the auth row is stored.
          if (acquisition != null) ...{
            AcquisitionRules.sourceMetadataKey: acquisition.source,
            AcquisitionRules.campaignMetadataKey: ?acquisition.campaign,
          },
        },
      );
    } on AuthException catch (e) {
      throw SignUpFailure(RegisterRules.signUpErrorKey(e.message));
    } catch (_) {
      throw const SignUpFailure(K.authErrConnection);
    }

    if (RegisterRules.isSilentDuplicate(
        hasUser: response.user != null,
        identityCount: response.user?.identities?.length ?? 0)) {
      throw const SignUpFailure(K.authErrAlreadyRegistered);
    }
  }

  @override
  Future<void> signUpInvitee({
    required String email,
    required String password,
    required String fullName,
    required String inviteToken,
    required String languageCode,
  }) async {
    final AuthResponse response;
    try {
      response = await _client.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: DeepLinkUrls.login,
        // F-108: the same keys `claim_invitation_on_confirm` reads once the
        // address is confirmed — the name, the token, the S-13 evidence.
        data: {
          'full_name': fullName,
          'invite_token': inviteToken,
          'policy_version': PolicyVersions.current,
          'language': languageCode,
        },
      );
    } on AuthException catch (e) {
      throw SignUpFailure(RegisterRules.signUpErrorKey(e.message));
    } catch (_) {
      throw const SignUpFailure(K.authErrConnection);
    }
    if (RegisterRules.isSilentDuplicate(
        hasUser: response.user != null,
        identityCount: response.user?.identities?.length ?? 0)) {
      throw const SignUpFailure(K.authErrAlreadyRegistered);
    }
  }

  @override
  Future<InviteeResult> registerInvitee({
    required String token,
    required String fullName,
    required String password,
    bool confirmMigration = false,
  }) async {
    try {
      await _client.functions.invoke('register-invitee', body: {
        'token': token,
        'fullName': fullName,
        'password': password,
        'confirmMigration': confirmMigration,
        'policyVersion': PolicyVersions.current,
      });
      return const InviteeRegistered();
    } on FunctionException catch (e) {
      final details = e.details;
      if (details is Map) {
        // S-11: not a failure — a question the visitor must answer.
        if (details['needsMigration'] == true) {
          return InviteeNeedsMigration(
              details['previousFamilyName'] as String?);
        }
      }
      return InviteeFailed(_functionErrorText(e));
    } catch (_) {
      return const InviteeFailed(null);
    }
  }

  // ── F-57: social-login onboarding (deferred profile) ─────────────────────

  @override
  Future<bool> fetchReferralEnabled() async {
    try {
      return await _client.rpc<dynamic>('referral_enabled') == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> attributeReferral(
      {required String code, required String channel}) async {
    try {
      final answer = await _client.rpc<dynamic>('attribute_referral',
          params: {'p_code': code, 'p_channel': channel});
      return answer is String ? answer : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> fetchMyReferralCode() async {
    try {
      final code = await _client.rpc<dynamic>('my_referral_code');
      return ReferralRules.parseCode(code is String ? code : null);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> completeOauthOnboarding({
    required String fullName,
    required String role,
    required String familyName,
    Acquisition? acquisition,
    String? childFirstName,
  }) async {
    final childName = ChildRules.normalize(childFirstName);
    try {
      await _client.rpc<void>('complete_oauth_onboarding', params: {
        'p_full_name': fullName,
        'p_role': role,
        'p_family_name': familyName,
        // S-13/S-15: the version the consent checkbox referred to — the RPC
        // refuses a mismatch, so a stale client can never stamp a consent it
        // did not display.
        'p_policy_version': PolicyVersions.current,
        // U-61: the child's first name, when given (defaulted on the server).
        if (childName.isNotEmpty) 'p_child_first_name': childName,
        // T-101: the family's source (null → the server reads `organic`).
        if (acquisition != null) ...{
          'p_acquisition_source': acquisition.source,
          'p_acquisition_campaign': acquisition.campaign,
        },
      });
    } on PostgrestException catch (e) {
      // The RPC's refusals are PT-BR user text by design — propagate the
      // server's own words (pilot lesson 4), never collapse them.
      throw OnboardingRefused(e.message);
    } catch (_) {
      throw const OnboardingRefused(null);
    }
  }

  @override
  Future<InviteeResult> claimInvitation({
    required String token,
    required String fullName,
    bool confirmMigration = false,
  }) async {
    try {
      await _client.functions.invoke('claim-invitation', body: {
        'token': token,
        'fullName': fullName,
        'confirmMigration': confirmMigration,
        'policyVersion': PolicyVersions.current,
      });
      return const InviteeRegistered();
    } on FunctionException catch (e) {
      final details = e.details;
      if (details is Map) {
        // S-11: not a failure — a question the visitor must answer.
        if (details['needsMigration'] == true) {
          return InviteeNeedsMigration(
              details['previousFamilyName'] as String?);
        }
      }
      return InviteeFailed(_functionErrorText(e));
    } catch (_) {
      return const InviteeFailed(null);
    }
  }

  @override
  List<String> authProviders() {
    final providers = _client.auth.currentUser?.appMetadata['providers'];
    return providers is List
        ? providers.whereType<String>().toList()
        : const [];
  }

  @override
  Future<bool?> sessionHasPassword() async {
    try {
      final answer = await _client.rpc<dynamic>('session_has_password');
      return answer is bool ? answer : null;
    } catch (_) {
      // Unanswered is a state (T-18), and the screen has a rendering for it.
      return null;
    }
  }

  @override
  List<SignInIdentity> signInIdentities() {
    final identities = _client.auth.currentUser?.identities;
    if (identities == null) return const [];
    return [
      for (final identity in identities)
        SignInIdentity(
          identity.provider,
          email: switch (identity.identityData?['email']) {
            final String email => email,
            _ => null,
          },
        ),
    ];
  }

  @override
  String? sessionEmail() {
    final email = _client.auth.currentUser?.email?.trim();
    return (email == null || email.isEmpty) ? null : email;
  }

  @override
  String? sessionDisplayName() {
    final meta = _client.auth.currentUser?.userMetadata;
    // Google sends `full_name` AND `name`; our own sign-ups set `full_name`.
    final name = (meta?['full_name'] ?? meta?['name']);
    if (name is! String) return null;
    final trimmed = name.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  // ── Lote 4: family page, invitations and custom roles (F-41) ─────────────

  @override
  Future<List<Role>> fetchRoles() async {
    final rows = await _client.from('roles').select().order('id');
    return rows.map(Role.fromJson).toList();
  }

  @override
  Future<void> renameFamily(String name) async {
    await _client.rpc('rename_family', params: {'p_name': name.trim()});
  }

  @override
  Future<List<FamilyInvitation>> fetchOpenInvitations() async {
    final rows = await _client
        .from('family_invitations')
        .select()
        .isFilter('accepted_at', null)
        .isFilter('revoked_at', null)
        .order('created_at', ascending: true);
    return rows.map(FamilyInvitation.fromJson).toList();
  }

  @override
  Future<int> createInvitation({
    required String? email,
    required int roleId,
    int? profileId,
  }) async {
    final clean = email?.trim() ?? '';
    final data = await _client.rpc('create_invitation', params: {
      // F-108: no address is a LINK — sent as SQL NULL, never ''.
      'p_email': clean.isEmpty ? null : clean,
      'p_role_id': roleId,
      'p_profile_id': ?profileId,
    });
    final row = data is List ? (data.isEmpty ? null : data.first) : data;
    return row is Map ? (row['invitation_id'] as int? ?? 0) : 0;
  }

  @override
  Future<({int profileId, int? invitationId})> addPendingMember({
    required String fullName,
    required int roleId,
    String? email,
  }) async {
    final clean = email?.trim() ?? '';
    final data = await _client.rpc('add_pending_member', params: {
      'p_full_name': fullName.trim(),
      'p_role_id': roleId,
      if (clean.isNotEmpty) 'p_email': clean,
    });
    final row = data is List ? (data.isEmpty ? null : data.first) : data;
    if (row is! Map) {
      throw StateError('add_pending_member returned no row: $data');
    }
    return (
      profileId: row['profile_id'] as int,
      invitationId: row['invitation_id'] as int?,
    );
  }

  @override
  Future<void> removePendingMember(int profileId) async {
    await _client
        .rpc('remove_pending_member', params: {'p_profile_id': profileId});
  }

  @override
  Future<int> attachPendingMember({
    required int invitationId,
    required String fullName,
  }) async {
    final data = await _client.rpc('attach_pending_member', params: {
      'p_invitation_id': invitationId,
      'p_full_name': fullName.trim(),
    });
    if (data is! num) {
      throw StateError('attach_pending_member returned no id: $data');
    }
    return data.toInt();
  }

  @override
  Future<void> revokeInvitation(int invitationId) async {
    await _client
        .rpc('revoke_invitation', params: {'p_invitation_id': invitationId});
  }

  @override
  Future<int> createViewerInvitation(
      {required String email, required int roleId}) async {
    final rows = await _client.rpc<dynamic>('create_viewer_invitation',
        params: {'p_email': email.trim(), 'p_role_id': roleId});
    return ((rows as List).single as Map)['invitation_id'] as int;
  }

  @override
  Future<void> promoteMemberToFull(int profileId) async {
    await _client.rpc<dynamic>('promote_member_to_full',
        params: {'p_profile_id': profileId});
  }

  @override
  Future<void> removeViewer(int profileId) async {
    await _client
        .rpc<dynamic>('remove_viewer', params: {'p_profile_id': profileId});
  }

  @override
  Future<void> leaveFamilyAsViewer() async {
    await _client.rpc<dynamic>('leave_family_as_viewer');
  }

  @override
  Future<bool> sendInvitationEmail(int invitationId) async {
    try {
      await _client.functions.invoke('send-swap-email', body: {
        'emailType': 'invitation',
        'invitationId': invitationId,
        'environmentPrefix': environmentPrefix,
      });
      return true;
    } catch (_) {
      // The invitation exists regardless; the page falls back to the link.
      return false;
    }
  }

  @override
  Future<void> createCustomRole({required String label, String? emoji}) async {
    final params = <String, dynamic>{'p_label': label.trim()};
    // Omitted rather than blank: the RPC's default is NULL, and sending an
    // empty string would store one.
    final clean = (emoji ?? '').trim();
    if (clean.isNotEmpty) params['p_emoji'] = clean;
    await _client.rpc('create_custom_role', params: params);
  }

  @override
  Future<void> updateCustomRole(
      {required int roleId, required String label, String? emoji}) async {
    final params = <String, dynamic>{
      'p_role_id': roleId,
      'p_label': label.trim(),
    };
    // Same shape as create — and here the omission is what CLEARS an emoji.
    final clean = (emoji ?? '').trim();
    if (clean.isNotEmpty) params['p_emoji'] = clean;
    await _client.rpc('update_custom_role', params: params);
  }

  @override
  Future<void> deleteCustomRole(int roleId) async {
    await _client.rpc('delete_custom_role', params: {'p_role_id': roleId});
  }

  // ── F-55: the child entity ──────────────────────────────────────────────

  @override
  Future<List<Child>> fetchChildren() async {
    final rows = await _client
        .from('children')
        .select()
        // postgrest-dart orders DESCENDING unless told otherwise.
        .order('sort_order', ascending: true)
        .order('id', ascending: true);
    return rows.map(Child.fromJson).toList();
  }

  @override
  Future<int> addChild(String firstName) async =>
      await _client.rpc<dynamic>('add_child',
          params: {'p_first_name': ChildRules.normalize(firstName)}) as int;

  @override
  Future<void> renameChild(
      {required int childId, required String firstName}) async {
    await _client.rpc<dynamic>('rename_child', params: {
      'p_child_id': childId,
      'p_first_name': ChildRules.normalize(firstName),
    });
  }

  @override
  Future<void> removeChild(int childId) async {
    await _client.rpc<dynamic>('remove_child', params: {'p_child_id': childId});
  }

  // ── F-55 PR 2: the day agenda ───────────────────────────────────────────

  static String _isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  Future<void Function()> watchAgendaChanges(void Function() onChange) async {
    final channel = _client
        .channel('agenda_changes_${_channelSeq++}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'child_events',
          callback: (_) => onChange(),
        )
        .subscribe();
    return () => _client.removeChannel(channel);
  }

  @override
  Future<List<ChildEvent>> fetchChildEvents(DateTime from, DateTime to,
      {bool includeDeleted = false}) async {
    var query = _client
        .from('child_events')
        .select()
        .gte('event_date', _isoDay(from))
        .lte('event_date', _isoDay(to));
    if (!includeDeleted) query = query.isFilter('deleted_at', null);
    // postgrest-dart orders DESCENDING unless told otherwise.
    final rows = await _allPages(() => query
        .order('event_date', ascending: true)
        .order('id', ascending: true));
    return rows.map(ChildEvent.fromJson).toList();
  }

  Map<String, dynamic> _eventParams({
    required DateTime date,
    required String kind,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  }) =>
      {
        'p_date': _isoDay(date),
        'p_kind': kind,
        'p_child_id': childId,
        'p_start': start,
        'p_end': end,
        'p_body': (body ?? '').trim().isEmpty ? null : body!.trim(),
        'p_notify_to': notify.to.wire,
        'p_notify_push': notify.push,
        'p_notify_in_app': notify.inApp,
        'p_remind': notify.remindMinutes,
      };

  @override
  Future<int> addChildEvent({
    required DateTime date,
    required String kind,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  }) async =>
      await _client.rpc<dynamic>('add_child_event',
          params: _eventParams(
              date: date,
              kind: kind,
              childId: childId,
              start: start,
              end: end,
              body: body,
              notify: notify)) as int;

  @override
  Future<void> updateChildEvent({
    required int id,
    required DateTime date,
    required String kind,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  }) async {
    await _client.rpc<dynamic>('update_child_event', params: {
      'p_event_id': id,
      ..._eventParams(
          date: date,
          kind: kind,
          childId: childId,
          start: start,
          end: end,
          body: body,
          notify: notify),
    });
  }

  @override
  Future<void> deleteChildEvent(int id) async {
    await _client
        .rpc<dynamic>('delete_child_event', params: {'p_event_id': id});
  }

  @override
  Future<void> clearChildEventReminder(int id) async {
    await _client.rpc<dynamic>('clear_child_event_reminder',
        params: {'p_event_id': id});
  }

  @override
  Future<({String id, DateTime expiresAt})> issueReportAttestation(
      DateTime from, DateTime to) async {
    final r = Map<String, dynamic>.from(await _client.rpc<dynamic>(
        'issue_report_attestation',
        params: {'p_from': _isoDay(from), 'p_to': _isoDay(to)}) as Map);
    return (
      id: r['id'] as String,
      expiresAt: DateTime.parse(r['expires_at'] as String).toUtc(),
    );
  }

  @override
  Future<void> attachReportHash(String id, String sha256) async {
    await _client.rpc<dynamic>('attach_report_hash',
        params: {'p_id': id, 'p_sha256': sha256});
  }

  @override
  Future<List<ReportAttestation>> fetchReportAttestations() async {
    // postgrest-dart orders DESCENDING unless told otherwise — newest first
    // is exactly what the list wants, said out loud.
    final rows = await _client
        .from('report_attestations')
        .select('id, period_from, period_to, issued_at, expires_at, revoked_at, sha256')
        .order('issued_at', ascending: false)
        .limit(50);
    return rows.map(ReportAttestation.fromJson).toList();
  }

  @override
  Future<void> revokeReportAttestation(String id) async {
    await _client
        .rpc<dynamic>('revoke_report_attestation', params: {'p_id': id});
  }

  @override
  Future<Map<String, dynamic>> verifyReportAttestation(String id) async =>
      Map<String, dynamic>.from(await _client.rpc<dynamic>(
          'verify_report_attestation',
          params: {'p_id': id}) as Map);

  static const _chatColumns =
      'id, author_profile_id, body, quote_id, quoted_day, created_at';

  @override
  Future<List<ChatMessage>> fetchChatPage({int? beforeId}) async {
    var query = _client.from('chat_messages').select(_chatColumns);
    if (beforeId != null) query = query.lt('id', beforeId);
    // Newest first so the LIMIT keeps the newest; the screen reads oldest
    // first, hence the reverse.
    final rows = await query.order('id', ascending: false).limit(chatPageSize);
    return rows.map(ChatMessage.fromJson).toList().reversed.toList();
  }

  @override
  Future<List<ChatMessage>> fetchChatMessagesAfter(int afterId) async {
    final rows = await _allPages(() => _client
        .from('chat_messages')
        .select(_chatColumns)
        .gt('id', afterId)
        .order('id', ascending: true));
    return rows.map(ChatMessage.fromJson).toList();
  }

  @override
  Future<List<ChatMessage>> fetchChatMessagesForPeriod(
      DateTime fromUtc, DateTime toUtcExclusive) async {
    final rows = await _allPages(() => _client
        .from('chat_messages')
        .select(_chatColumns)
        .gte('created_at', fromUtc.toUtc().toIso8601String())
        .lt('created_at', toUtcExclusive.toUtc().toIso8601String())
        .order('id', ascending: true));
    final inPeriod = rows.map(ChatMessage.fromJson).toList();
    // A reply quotes by id, and the quoted text may predate the period.
    final have = {for (final m in inPeriod) m.id};
    final missing = {
      for (final m in inPeriod)
        if (m.quoteId != null && !have.contains(m.quoteId)) m.quoteId!
    }.toList();
    return [...await fetchChatMessagesByIds(missing), ...inPeriod];
  }

  @override
  Future<List<ChatMessage>> fetchChatMessagesByIds(List<int> ids) async {
    final out = <ChatMessage>[];
    for (final chunk in _chunks(ids)) {
      final rows = await _allPages(() => _client
          .from('chat_messages')
          .select(_chatColumns)
          .inFilter('id', chunk)
          .order('id', ascending: true));
      out.addAll(rows.map(ChatMessage.fromJson));
    }
    return out;
  }

  @override
  Future<List<ChatRead>> fetchChatReads(List<int> messageIds) async {
    final out = <ChatRead>[];
    for (final chunk in _chunks(messageIds)) {
      final rows = await _allPages(() => _client
          .from('chat_reads')
          .select('message_id, profile_id, read_at')
          .inFilter('message_id', chunk)
          .order('read_at', ascending: true)
          .order('message_id', ascending: true)
          .order('profile_id', ascending: true));
      out.addAll(rows.map(ChatRead.fromJson));
    }
    return out;
  }

  @override
  Future<int> sendChatMessage(
          {required String body, int? quoteId, DateTime? quotedDay}) async =>
      await _client.rpc<dynamic>('send_chat_message', params: {
        'p_body': body,
        'p_quote_id': quoteId,
        'p_day': quotedDay == null ? null : _isoDay(quotedDay),
      }) as int;

  @override
  Future<int> markChatRead(int upToId) async =>
      await _client.rpc<dynamic>('mark_chat_read',
          params: {'p_up_to': upToId}) as int;

  @override
  Future<void Function()> watchChatChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    final channel = _client
        .channel('chat_changes_${_channelSeq++}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'chat_messages',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_reads',
          callback: (_) => onChange(),
        )
        .subscribe(_statusCallback(onStatus));
    return () => _client.removeChannel(channel);
  }

  @override
  Future<bool> fetchChatPushMuted() async {
    final rows = await _client.from('chat_prefs').select('push_muted').limit(1);
    return rows.isNotEmpty && rows.first['push_muted'] == true;
  }

  @override
  Future<void> setChatPushMuted(bool muted) async {
    await _client
        .rpc<dynamic>('set_chat_push_muted', params: {'p_muted': muted});
  }

  @override
  Future<HandoffMoment?> fetchHandoffMoment() async {
    final rows = await _client
        .from('notification_prefs')
        .select('handoff_moment')
        .limit(1);
    return rows.isEmpty
        ? null
        : HandoffMoment.fromWire(rows.first['handoff_moment'] as String?);
  }

  @override
  Future<void> setHandoffMoment(HandoffMoment? moment) async {
    await _client.rpc<dynamic>('set_handoff_reminder',
        params: {'p_moment': moment?.wire});
  }

  @override
  Future<PushPrefs> fetchPushPrefs() async => PushPrefs.fromJson(
      (await _client.rpc<dynamic>('my_push_prefs') as Map)
          .cast<String, dynamic>());

  @override
  Future<void> setPushCategory(PushCategory category,
      {required bool on}) async {
    await _client.rpc<dynamic>('set_push_category',
        params: {'p_category': category.wire, 'p_on': on});
  }

  @override
  Future<void> setQuietHours(
      {required bool on,
      required QuietTime from,
      required QuietTime to}) async {
    await _client.rpc<dynamic>('set_quiet_hours', params: {
      'p_on': on,
      'p_from': PushPrefs.wireTime(from),
      'p_to': PushPrefs.wireTime(to),
    });
  }

  @override
  Future<bool> fetchChatPushPreview() async {
    final rows =
        await _client.from('chat_prefs').select('push_preview').limit(1);
    return rows.isNotEmpty && rows.first['push_preview'] == true;
  }

  @override
  Future<void> setChatPushPreview(bool on) async {
    await _client
        .rpc<dynamic>('set_chat_push_preview', params: {'p_on': on});
  }

  @override
  Future<int> fetchChatUnreadCount(int profileId) async {
    // postgrest-dart orders DESCENDING unless told; the newest mark is wanted.
    final last = await _client
        .from('chat_reads')
        .select('message_id')
        .eq('profile_id', profileId)
        .order('message_id', ascending: false)
        .limit(1);
    final after = last.isEmpty ? 0 : last.first['message_id'] as int;
    final rows = await _client
        .from('chat_messages')
        .select('id')
        .gt('id', after)
        .neq('author_profile_id', profileId)
        .limit(100);
    return rows.length;
  }

  @override
  Future<List<Expense>> fetchExpenses(
      {DateTime? from, DateTime? to, bool includeDeleted = false}) async {
    var q = _client.from('expenses').select('*, expense_shares(*)');
    if (from != null) q = q.gte('spent_on', _isoDay(from));
    if (to != null) q = q.lte('spent_on', _isoDay(to));
    if (!includeDeleted) q = q.isFilter('deleted_at', null);
    // T-104: the balance is computed on the phone from EVERY row — a cut
    // here is a wrong balance, so the whole list is paged in.
    final rows = await _allPages(() => q
        .order('spent_on', ascending: false)
        .order('id', ascending: false));
    return rows.map(Expense.fromJson).toList();
  }

  @override
  Future<List<ExpenseHistoryEntry>> fetchExpenseHistory(
      List<int> expenseIds) async {
    if (expenseIds.isEmpty) return const [];
    final out = <ExpenseHistoryEntry>[];
    for (final chunk in _chunks(expenseIds)) {
      final rows = await _allPages(() => _client
          .from('expense_history')
          .select()
          .inFilter('expense_id', chunk)
          .order('at', ascending: true)
          .order('id', ascending: true));
      out.addAll(rows.map(ExpenseHistoryEntry.fromJson));
    }
    // Chunks interleave in time; the trail reads oldest first.
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  @override
  Future<List<ExpenseSettlement>> fetchSettlements() async {
    final rows = await _allPages(() => _client
        .from('expense_settlements')
        .select()
        .order('created_at', ascending: false)
        .order('id', ascending: false));
    return rows.map(ExpenseSettlement.fromJson).toList();
  }

  static Map<String, dynamic> _expenseParams({
    int? childId,
    required String description,
    required String category,
    required int amountCents,
    required int paidBy,
    required DateTime spentOn,
    required String method,
    required List<SplitPart> parts,
  }) =>
      {
        'p_child_id': childId,
        'p_desc': description,
        'p_category': category,
        'p_amount': amountCents,
        'p_paid_by': paidBy,
        'p_spent_on': _isoDay(spentOn),
        'p_method': method,
        'p_parts': [
          for (final p in parts) {'profile_id': p.profileId, 'value': p.value}
        ],
      };

  @override
  Future<int> addExpense({
    int? childId,
    required String description,
    required String category,
    required int amountCents,
    required int paidBy,
    required DateTime spentOn,
    required String method,
    required List<SplitPart> parts,
  }) async =>
      await _client.rpc<dynamic>('add_expense',
          params: _expenseParams(
              childId: childId,
              description: description,
              category: category,
              amountCents: amountCents,
              paidBy: paidBy,
              spentOn: spentOn,
              method: method,
              parts: parts)) as int;

  @override
  Future<void> updateExpense({
    required int id,
    int? childId,
    required String description,
    required String category,
    required int amountCents,
    required int paidBy,
    required DateTime spentOn,
    required String method,
    required List<SplitPart> parts,
  }) async {
    await _client.rpc<dynamic>('update_expense', params: {
      'p_id': id,
      ..._expenseParams(
          childId: childId,
          description: description,
          category: category,
          amountCents: amountCents,
          paidBy: paidBy,
          spentOn: spentOn,
          method: method,
          parts: parts),
    });
  }

  @override
  Future<void> deleteExpense(int id) async {
    await _client.rpc<dynamic>('delete_expense', params: {'p_id': id});
  }

  @override
  Future<int> requestSettlement(
          {int? childId,
          required int toProfileId,
          required int amountCents,
          String? reference}) async =>
      await _client.rpc<dynamic>('request_settlement', params: {
        'p_child_id': childId,
        'p_to': toProfileId,
        'p_amount': amountCents,
        'p_reference': reference,
      }) as int;

  @override
  Future<void> answerSettlement(int id,
      {required bool received, String? note}) async {
    await _client.rpc<dynamic>('answer_settlement',
        params: {'p_id': id, 'p_received': received, 'p_note': note});
  }

  @override
  Future<void> cancelSettlement(int id) async {
    await _client.rpc<dynamic>('cancel_settlement', params: {'p_id': id});
  }

  @override
  Future<void> remindSettlement({int? childId, required int toProfileId}) async {
    await _client.rpc<dynamic>('remind_settlement',
        params: {'p_child_id': childId, 'p_to': toProfileId});
  }

  @override
  Future<int> requestPremiumFromAdmin({required String gate}) async {
    final told = await _client.rpc<dynamic>('request_premium_from_admin',
        params: {'p_gate': PremiumAskRules.normalizeGate(gate)});
    return told is int ? told : 0;
  }

  @override
  Future<void Function()> watchExpenseChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    var channel = _client.channel('expense_changes_${_channelSeq++}');
    for (final table in ['expenses', 'expense_shares', 'expense_settlements']) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => onChange(),
      );
    }
    channel.subscribe(_statusCallback(onStatus));
    return () => _client.removeChannel(channel);
  }

  @override
  Future<List<ChildRoutine>> fetchChildRoutines() async {
    final rows = await _client
        .from('child_routines')
        .select()
        .isFilter('stopped_at', null)
        .order('created_at', ascending: true);
    return rows.map(ChildRoutine.fromJson).toList();
  }

  @override
  Future<({String routineId, int created, DateTime until})> saveChildRoutine({
    String? routineId,
    required DateTime from,
    required String kind,
    required List<int> weekdays,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  }) async {
    final event = _eventParams(
        date: from,
        kind: kind,
        childId: childId,
        start: start,
        end: end,
        body: body,
        notify: notify);
    final r = Map<String, dynamic>.from(
        await _client.rpc<dynamic>('save_child_routine', params: {
      'p_routine_id': routineId,
      'p_from': event['p_date'],
      'p_kind': kind,
      'p_weekdays': weekdays,
      'p_child_id': childId,
      'p_start': start,
      'p_end': end,
      'p_body': event['p_body'],
      'p_notify_to': event['p_notify_to'],
      'p_notify_push': event['p_notify_push'],
      'p_notify_in_app': event['p_notify_in_app'],
      'p_remind': event['p_remind'],
    }) as Map);
    return (
      routineId: r['routine_id'] as String,
      created: r['created'] as int,
      until: DateTime.parse(r['until'] as String),
    );
  }

  @override
  Future<int> stopChildRoutine(
          {required String routineId, required DateTime from}) async =>
      await _client.rpc<dynamic>('stop_child_routine', params: {
        'p_routine_id': routineId,
        'p_from': _isoDay(from),
      }) as int;

  // ── Lote 4: profile, account and the LGPD export ─────────────────────────

  @override
  Future<void> updateOwnName(int profileId, String fullName) async {
    await _client
        .from('profiles')
        .update({'full_name': fullName.trim()}).eq('id', profileId);
  }

  @override
  Future<void> updateMemberName(int profileId, String fullName) async {
    await _client.rpc('update_member_name',
        params: {'p_profile_id': profileId, 'p_full_name': fullName.trim()});
  }

  @override
  Future<void> setMemberRole(
      {required int profileId, required int roleId}) async {
    await _client.rpc('set_member_role',
        params: {'p_profile_id': profileId, 'p_role_id': roleId});
  }

  @override
  Future<void> setMemberAdmin(
      {required int profileId, required bool isAdmin}) async {
    // Raises `ELEVATION_REQUIRED:` without a live sudo window — the caller
    // wraps this in runWithSudo, which retries once after the prompt.
    await _client.rpc('set_member_admin',
        params: {'p_profile_id': profileId, 'p_is_admin': isAdmin});
  }

  @override
  Future<void> sendPasswordReset(String email, AppLanguage language) async {
    await _client.auth.resetPasswordForEmail(email.trim(),
        redirectTo: DeepLinkUrls.updatePasswordFor(language));
  }

  @override
  Future<void> updateOwnEmail(String email) async {
    await _client.auth.updateUser(UserAttributes(email: email.trim()),
        emailRedirectTo: DeepLinkUrls.login);
  }

  @override
  Future<void> updateOwnPassword(String password) async {
    await _client.auth.updateUser(UserAttributes(password: password));
  }

  @override
  Future<void> logAccountAction(String action) async {
    await _client.rpc('log_account_action', params: {'p_action': action});
  }

  @override
  Future<ExportBundle> fetchExportData(int myProfileId) async {
    // All four reads are RLS-scoped: the export can only ever contain what
    // this member is already allowed to see in the app.
    // T-104: a data export that stops at the first 1,000 rows is not the
    // member's data — every list is paged in.
    final results = await Future.wait([
      _allPages(() => _client
          .from('care_schedules')
          .select()
          .order('schedule_date')
          .order('id')),
      _allPages(() =>
          _client.from('swap_requests').select().order('created_at').order('id')),
      _allPages(() => _client
          .from('notifications')
          .select()
          .eq('recipient_profile_id', myProfileId)
          .order('created_at')
          .order('id')),
      _allPages(() =>
          _client.from('activity_logs').select().order('created_at').order('id')),
    ]);
    return ExportBundle(
      schedules: (results[0]).map(CareSchedule.fromJson).toList(),
      swapRequests: (results[1]).map(SwapRequest.fromJson).toList(),
      notifications: (results[2]).map(AppNotification.fromJson).toList(),
      activityLog: (results[3]).map(Map<String, dynamic>.from).toList(),
    );
  }

  // ── Lote 4: leaving, family deletion (S-11) and re-consent (S-15) ────────

  @override
  Future<PendingFamilyDeletion?> fetchPendingFamilyDeletion() async {
    final rows = await _client
        .from('family_deletion_requests')
        .select()
        .eq('status', 'pending')
        .limit(1);
    if (rows.isEmpty) return null;
    final request = FamilyDeletionRequest.fromJson(rows.first);
    final answers = await _client
        .from('family_deletion_responses')
        .select()
        .eq('request_id', request.id);
    return PendingFamilyDeletion(
        request, answers.map(FamilyDeletionResponse.fromJson).toList());
  }

  @override
  Future<void> requestFamilyDeletion() async {
    await _client.rpc('request_family_deletion');
  }

  @override
  Future<void> respondFamilyDeletion(bool? agree) async {
    // A null answer DELETES my row server-side — "aguardando" is the absence
    // of a response, not a third value.
    await _client.rpc('respond_family_deletion', params: {'p_agree': agree});
  }

  @override
  Future<void> withdrawFamilyDeletion() async {
    await _client.rpc('withdraw_family_deletion');
  }

  @override
  Future<void> executeFamilyDeletion() async {
    await _client.rpc('execute_family_deletion');
  }

  @override
  Future<void> purgeNow() async {
    try {
      await _client.functions.invoke('purge-deleted');
    } catch (_) {
      // The row is already scheduled for now; the cron finishes the job.
    }
  }

  @override
  Future<void> requestAccountDeletion({int? successorProfileId}) async {
    final params = <String, dynamic>{};
    // Omitted rather than null: the RPC's own default decides whether a
    // successor is even required.
    if (successorProfileId != null) {
      params['p_new_admin_id'] = successorProfileId;
    }
    await _client.rpc('request_account_deletion', params: params);
  }

  @override
  Future<void> cancelAccountDeletion() async {
    await _client.rpc('cancel_account_deletion');
  }

  @override
  Future<void> sendAccountEmail(String emailType, {int? profileId}) async {
    try {
      await _client.functions.invoke('send-account-email', body: {
        'emailType': emailType,
        'profileId': ?profileId,
        'environmentPrefix': environmentPrefix,
      });
    } catch (_) {/* best-effort, as in the web */}
  }

  @override
  Future<void> acceptCurrentPolicy() async {
    await _client.rpc('accept_current_policy',
        params: {'p_version': PolicyVersions.current});
  }

  // ── Lote 4: first-run onboarding (U-23) ──────────────────────────────────

  @override
  Future<bool> hasOpenInvitation() async {
    final rows = await _client
        .from('family_invitations')
        .select('id')
        .isFilter('accepted_at', null)
        .isFilter('revoked_at', null)
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<OnboardingFacts> fetchOnboardingFacts({
    required int myProfileId,
    bool includeSwapParticipation = true,
  }) async {
    // Both reads are `limit(1)`: the question is existence, never a count.
    final planned =
        await _client.from('care_schedules').select('id').limit(1);
    if (!includeSwapParticipation) {
      return OnboardingFacts(hasAnyPlannedDay: planned.isNotEmpty);
    }
    final asRequester = await _client
        .from('swap_requests')
        .select('id')
        .eq('requesting_profile_id', myProfileId)
        .limit(1);
    final asTarget = asRequester.isNotEmpty
        ? const []
        : await _client
            .from('swap_requests')
            .select('id')
            .eq('target_profile_id', myProfileId)
            .limit(1);
    return OnboardingFacts(
      hasAnyPlannedDay: planned.isNotEmpty,
      hasTakenPartInASwap: asRequester.isNotEmpty || asTarget.isNotEmpty,
    );
  }

  @override
  Future<void> stampOnboarding(OnboardingStamp stamp) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    // Idempotent by filter: only an unstamped row is written, so the first
    // date survives.
    await _client
        .from('profiles')
        .update({stamp.column: DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', uid)
        .isFilter(stamp.column, null);
  }

  @override
  Future<void> clearChecklistDismissal() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    await _client
        .from('profiles')
        .update({OnboardingStamp.dismissed.column: null}).eq('user_id', uid);
  }

  // ── Lote 6: reports (audit trail reads) ───────────────────────────────────

  @override
  Future<List<CareSchedule>> fetchSchedulesForPeriod(
      DateTime start, DateTime end) async {
    // T-104: a year is 365 rows per lane — three children pass the cap.
    final rows = await _allPages(() => _client
        .from('care_schedules')
        .select()
        .gte('schedule_date', CareSchedule.isoDate(start))
        .lte('schedule_date', CareSchedule.isoDate(end))
        .order('schedule_date')
        .order('id'));
    return rows.map(CareSchedule.fromJson).toList();
  }

  @override
  Future<List<ActivityLog>> fetchRecentActivityLogs({int offset = 0}) async {
    final rows = await _client
        .from('activity_logs')
        .select()
        .order('created_at', ascending: false)
        .range(offset, offset + auditPageSize - 1);
    return rows.map(ActivityLog.fromJson).toList();
  }

  @override
  Future<List<ActivityLog>> fetchActivityLogsForPeriod(
      DateTime start, DateTime end) async {
    // The web filters on `affected_date` — the DAY the change is about, not
    // when it was made — and orders newest-first for the timeline; the F-33
    // document re-sorts oldest-first in core.
    final rows = await _allPages(() => _client
        .from('activity_logs')
        .select()
        .gte('affected_date', CareSchedule.isoDate(start))
        .lte('affected_date', CareSchedule.isoDate(end))
        .order('created_at', ascending: false)
        .order('id', ascending: false));
    return rows.map(ActivityLog.fromJson).toList();
  }

  @override
  Future<List<AccountLog>> fetchAccountLogsByAction(
      List<String> actions) async {
    if (actions.isEmpty) return const [];
    final rows = await _allPages(() => _client
        .from('account_logs')
        .select()
        .inFilter('action', actions)
        .order('created_at', ascending: true)
        .order('id', ascending: true));
    return rows.map(AccountLog.fromJson).toList();
  }

  @override
  Future<List<AccountLog>> fetchAccountLogs({int offset = 0}) async {
    final rows = await _client
        .from('account_logs')
        .select()
        .order('created_at', ascending: false)
        .range(offset, offset + auditPageSize - 1);
    return rows.map(AccountLog.fromJson).toList();
  }

  @override
  Future<SwapRequest?> fetchDaySwapOrigin(DateTime date, {int? childId}) async {
    final query = _client
        .from('swap_requests')
        .select()
        .eq('schedule_date', CareSchedule.isoDate(date))
        .eq('status', 'approved');
    final rows = await (childId == null
            ? query.isFilter('child_id', null)
            : query.eq('child_id', childId))
        .order('resolved_at', ascending: false)
        .limit(1);
    return rows.isEmpty ? null : SwapRequest.fromJson(rows.first);
  }

  @override
  Future<Set<int>> fetchSwapBaseLogIds(List<int> logIds) async {
    if (logIds.isEmpty) return const {};
    final out = <int>{};
    for (final chunk in _chunks(logIds)) {
      final rows = await _client
          .from('swap_requests')
          .select('pre_edit_log_id')
          .inFilter('pre_edit_log_id', chunk);
      for (final r in rows) {
        final id = r['pre_edit_log_id'];
        if (id is int) out.add(id);
      }
    }
    return out;
  }

  @override
  Future<SwapRequest?> fetchSwapRequest(int id) async {
    final row =
        await _client.from('swap_requests').select().eq('id', id).maybeSingle();
    return row == null ? null : SwapRequest.fromJson(row);
  }

  @override
  Future<Map<int, SwapOrigin>> fetchResolutionOrigins(List<int> logIds) async {
    if (logIds.isEmpty) return const {};
    final rows = await _client
        .from('swap_requests')
        .select()
        .inFilter('resolution_log_id', logIds);

    final origins = <int, SwapOrigin>{};
    for (final row in rows) {
      final request = SwapRequest.fromJson(row);
      final logId = request.resolutionLogId;
      // First wins, as the web's GroupBy().First() does — one log can only
      // have been produced by one resolution.
      if (logId != null && !origins.containsKey(logId)) {
        origins[logId] = SwapOrigin(
          requestingProfileId: request.requestingProfileId,
          targetProfileId: request.targetProfileId,
          status: request.status,
          resolvedBy: request.resolvedBy,
          requestMessage: request.requestMessage,
          approvalNote: request.approvalNote,
        );
      }
    }
    return origins;
  }

  /// The `error` field an Edge Function puts in its body, when there is one.
  static String? _functionErrorText(FunctionException e) {
    final details = e.details;
    if (details is Map && details['error'] is String) {
      final text = (details['error'] as String).trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }
}
