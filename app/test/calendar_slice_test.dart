// The slice against a fake data source: grid painting, the day sheet's write
// path (insert and full-row update), conflict translation, the Realtime
// callback triggering a reload — and, since the U-13 port, that an English
// session renders the same slice in English.
import 'dart:convert';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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
import 'package:entrelares_db_contracts/models/family_invitation.dart';
import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:entrelares_db_contracts/models/invite_info.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/role.dart';
import 'package:entrelares_db_contracts/models/subscription.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/screens/day_sheet.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/analytics_service.dart';
import 'package:entrelares_app/services/custody_data_source.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/today_card.dart';

class FakeCustodyDataSource implements CustodyDataSource {
  /// T-78: set by a test that asserts an event fired from a sheet.
  @override
  AnalyticsService? analytics;

  final List<Member> members;
  List<CareSchedule> days;
  final List<CareSchedule> inserted = [];
  final List<CareSchedule> updated = [];
  final List<int> deleted = [];

  /// F-51: the range calls, as the calendar and the wizard make them.
  final List<({DateTime from, DateTime to})> clearedRanges = [];
  final List<({DateTime from, DateTime to, List<CareSchedule> days})>
      replacedRanges = [];
  Family? family;
  Object? throwOnFamily;
  Map<String, String> publicSettings = const {};
  Object? throwOnWrite;
  void Function()? realtimeCallback;
  int monthFetches = 0;

  /// T-106: every month read, in order — a swipe reads only the month, and
  /// the neighbours are read ahead.
  final List<(int, int)> monthReads = [];

  FakeCustodyDataSource({required this.members, required this.days});

  /// Lote 6: a roster read that fails — the reports screen maps it through the
  /// same central rules every other screen uses.
  Object? throwOnMembers;

  @override
  Future<List<Member>> fetchMembers() async {
    if (throwOnMembers != null) throw throwOnMembers!;
    return members;
  }

  @override
  Future<Member?> fetchOwnProfile() async => members.firstOrNull;

  @override
  Future<List<CareSchedule>> fetchUpcoming(DateTime from, int days) async {
    final start = DateTime(from.year, from.month, from.day);
    final end = start.add(Duration(days: days));
    return this
        .days
        .where((d) =>
            !d.scheduleDate.isBefore(start) && !d.scheduleDate.isAfter(end))
        .toList();
  }

  /// F-70: set to state the plan's end apart from [days] — a scene that
  /// seeds one day to measure something else is not a plan ending today.
  DateTime? lastPlannedDayOverride;

  @override
  Future<DateTime?> fetchLastPlannedDay() async {
    if (lastPlannedDayOverride != null) return lastPlannedDayOverride;
    if (days.isEmpty) return null;
    return days
        .map((d) => d.scheduleDate)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }

  @override
  Future<Family?> fetchOwnFamily() async {
    if (throwOnFamily != null) throw throwOnFamily!;
    return family;
  }

  @override
  Future<Map<String, String>> fetchPublicSettings() async => publicSettings;

  // ── Lote 5: billing reads. Default to the shape of a family that never
  // started a checkout — the state every screen outside the Premium section
  // is written against.
  Subscription? subscription;
  Object? throwOnSubscription;
  List<BillingHistoryEntry> billingHistory = const [];
  Object? throwOnBillingHistory;
  bool premiumInterest = false;
  int billingHistoryFetches = 0;

  @override
  Future<Subscription?> fetchSubscription() async {
    // Mirrors the real source's fail-closed contract: the failure becomes
    // "no subscription", it does not escape to the screen.
    if (throwOnSubscription != null) return null;
    return subscription;
  }

  @override
  Future<List<BillingHistoryEntry>> fetchBillingHistory() async {
    billingHistoryFetches++;
    if (throwOnBillingHistory != null) throw throwOnBillingHistory!;
    return billingHistory;
  }

  @override
  Future<bool> hasRegisteredPremiumInterest() async => premiumInterest;

  final List<String?> registeredInterest = [];
  int cancelCalls = 0;
  int reactivateCalls = 0;
  Object? throwOnBillingAction;

  @override
  Future<void> registerPremiumInterest({String? feature}) async {
    if (throwOnBillingAction != null) throw throwOnBillingAction!;
    registeredInterest.add(feature);
    premiumInterest = true;
  }

  final List<({String action, String cycle})> checkouts = [];
  String checkoutUrl = 'https://pagamento.example/abc';

  @override
  Future<String> startCheckout(String cycle) async {
    if (throwOnBillingAction != null) throw throwOnBillingAction!;
    checkouts.add((action: 'checkout', cycle: cycle));
    return checkoutUrl;
  }

  @override
  Future<String> startAvulso(String cycle) async {
    if (throwOnBillingAction != null) throw throwOnBillingAction!;
    checkouts.add((action: 'avulso', cycle: cycle));
    return checkoutUrl;
  }

  final List<({String productId, String token})> verifiedPurchases = [];
  Object? throwOnVerify;

  @override
  Future<void> verifyStorePurchase({
    required String productId,
    required String purchaseToken,
  }) async {
    if (throwOnVerify != null) throw throwOnVerify!;
    verifiedPurchases.add((productId: productId, token: purchaseToken));
  }

  @override
  Future<void> cancelSubscription() async {
    if (throwOnBillingAction != null) throw throwOnBillingAction!;
    cancelCalls++;
  }

  @override
  Future<void> reactivateSubscription() async {
    if (throwOnBillingAction != null) throw throwOnBillingAction!;
    reactivateCalls++;
  }

  int overdueInvoiceCalls = 0;
  String overdueInvoice = 'https://sandbox.asaas.com/i/overdue';

  @override
  Future<String> overdueInvoiceUrl() async {
    if (throwOnBillingAction != null) throw throwOnBillingAction!;
    overdueInvoiceCalls++;
    return overdueInvoice;
  }

  @override
  Future<void> updateOwnLanguage(int profileId, String languageCode) async {}

  @override
  Future<void> updateDetectedLanguage(
      int profileId, String languageCode) async {}

  @override
  Future<List<CareSchedule>> fetchMonth(int year, int month) async {
    monthFetches++;
    monthReads.add((year, month));
    return days
        .where((d) =>
            d.scheduleDate.year == year && d.scheduleDate.month == month)
        .toList();
  }

  @override
  Future<CareSchedule?> fetchDay(DateTime date, {int? childId}) async {
    for (final d in days) {
      if (CareSchedule.isoDate(d.scheduleDate) == CareSchedule.isoDate(date) &&
          d.childId == childId) {
        return d;
      }
    }
    return null;
  }

  @override
  Future<void> insertDay(CareSchedule day) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    inserted.add(day);
  }

  @override
  Future<void> deleteDay(int id) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    deleted.add(id);
    days = days.where((d) => d.id != id).toList();
  }

  /// The fake's own rule for a range: every row inside it goes (no frozen
  /// or swapped seeds here), and the counts are what the server would say.
  int _dropRange(DateTime from, DateTime to) {
    final before = days.length;
    days = days
        .where((d) => d.scheduleDate.isBefore(from) || d.scheduleDate.isAfter(to))
        .toList();
    return before - days.length;
  }

  @override
  Future<ScheduleRangeResult> clearScheduleRange(DateTime from, DateTime to,
      {int? childId}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    clearedRanges.add((from: from, to: to));
    final removed = _dropRange(from, to);
    return ScheduleRangeResult(
        deleted: removed, keptFrozen: 0, keptSwap: 0, batchId: 'fake-batch');
  }

  /// U-55: every call to the range handoff write, in order.
  final handoffRanges = <({DateTime from, DateTime? to, String time})>[];
  final handoffRangeChildren = <int?>[];

  /// U-55: the server's rule, played on the fake's rows — transition days
  /// from [from] on (never before today) that have no time get it.
  @override
  Future<HandoffRangeResult> setHandoffTimeRange(
      DateTime from, DateTime? to, HandoffTime time,
      {int? childId}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    final wire = '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:00';
    handoffRanges.add((from: from, to: to, time: wire));
    handoffRangeChildren.add(childId);
    final floor = from.isBefore(dateOnly(today)) ? dateOnly(today) : from;
    final byIso = {for (final d in days) CareSchedule.isoDate(d.scheduleDate): d};
    var updated = 0, existing = 0;
    days = [
      for (final d in days)
        () {
          final date = dateOnly(d.scheduleDate);
          if (date.isBefore(floor) || (to != null && date.isAfter(to))) {
            return d;
          }
          final prev = byIso[CareSchedule.isoDate(
              DateTime(date.year, date.month, date.day - 1))];
          final effective = d.actualParentId ?? d.scheduledParentId;
          final transition = prev == null ||
              (prev.actualParentId ?? prev.scheduledParentId) != effective;
          if (!transition) return d;
          if (d.handoffTime != null) {
            existing++;
            return d;
          }
          updated++;
          return d.copyWith(handoffTime: wire);
        }(),
    ];
    return HandoffRangeResult(
        updated: updated,
        keptFrozen: 0,
        keptExisting: existing,
        batchId: 'fake-batch');
  }

  @override
  Future<ScheduleRangeResult> replaceScheduleRange(
      DateTime from, DateTime to, List<CareSchedule> newDays,
      {int? childId}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    replacedRanges.add((from: from, to: to, days: newDays));
    final removed = _dropRange(from, to);
    days = [...days, ...newDays];
    return ScheduleRangeResult(
        deleted: removed,
        keptFrozen: 0,
        keptSwap: 0,
        inserted: newDays.length,
        batchId: 'fake-batch');
  }

  @override
  Future<int> bulkInsertNewDays(List<CareSchedule> newDays,
      {void Function(int percent)? onProgress}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    final existing = {for (final d in days) CareSchedule.isoDate(d.scheduleDate)};
    final now = DateTime.now();
    final todayFloor = DateTime(now.year, now.month, now.day);
    var created = 0;
    for (final d in newDays) {
      if (d.scheduleDate.isBefore(todayFloor)) continue;
      if (existing.contains(CareSchedule.isoDate(d.scheduleDate))) continue;
      inserted.add(d);
      days = [...days, d];
      created++;
    }
    onProgress?.call(100);
    return created;
  }

  @override
  Future<void> updateDay(CareSchedule day) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    updated.add(day);
  }

  void Function(bool connected)? statusCallback;

  @override
  Future<void Function()> watchChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    realtimeCallback = onChange;
    statusCallback = onStatus;
    return () => realtimeCallback = null;
  }

  // ── Lote 3: swap workflow ──────────────────────────────────────────────────

  List<SwapRequest> frozenRequests = [];

  /// F-95: the approved request behind a swapped day, by ISO date.
  Map<String, SwapRequest> daySwapOrigins = {};

  /// F-95: what a fresh read of one request answers; unset ids fall back to
  /// the open lists (so a test that never sets it sees the request as open).
  Map<int, SwapRequest?> swapRequestsById = {};

  @override
  Future<SwapRequest?> fetchDaySwapOrigin(DateTime date, {int? childId}) async =>
      daySwapOrigins[CareSchedule.isoDate(date)];

  /// F-96: the activity logs a swap request's base write produced.
  Set<int> swapBaseLogIds = {};

  @override
  Future<Set<int>> fetchSwapBaseLogIds(List<int> logIds) async =>
      {for (final id in logIds) if (swapBaseLogIds.contains(id)) id};

  @override
  Future<SwapRequest?> fetchSwapRequest(int id) async {
    if (swapRequestsById.containsKey(id)) return swapRequestsById[id];
    for (final r in [...frozenRequests, ...pendingForMe, ...sentRequests]) {
      if (r.id == id) return r;
    }
    return null;
  }
  List<SwapRequest> pendingForMe = [];
  List<SwapRequest> sentRequests = [];
  List<AppNotification> notifications = [];
  PreEditNotes? preEditNotes;
  final List<Map<String, Object?>> createdSwapRequests = [];
  final List<Map<String, Object?>> revertRequests = [];
  final List<({int id, String? note})> approvedSwaps = [];
  final List<({int id, String? reason})> rejectedSwaps = [];
  final List<int> cancelledSwaps = [];
  final List<({int id, String? note})> approvedReverts = [];
  final List<({int id, String? reason})> rejectedReverts = [];
  final List<int> cancelledReverts = [];
  int markAllReadCalls = 0;

  @override
  Future<List<SwapRequest>> fetchFrozenRequestsForMonth(
          int year, int month) async =>
      frozenRequests
          .where((r) =>
              r.scheduleDate.year == year && r.scheduleDate.month == month)
          .toList();

  /// F-115: the preview's reads — every open request (the frozen list,
  /// across months) and the revert snapshots by log id.
  Map<int, Object?> preEditSnapshots = const {};
  int openRequestReads = 0;

  @override
  Future<List<SwapRequest>> fetchOpenRequests() async {
    openRequestReads++;
    return [...frozenRequests]
      ..sort((a, b) => a.scheduleDate.compareTo(b.scheduleDate));
  }

  @override
  Future<Map<int, Object?>> fetchPreEditSnapshots(List<int> logIds) async => {
        for (final id in logIds) id: preEditSnapshots[id],
      };

  @override
  Future<List<SwapRequest>> fetchPendingForMe(int myProfileId) async =>
      pendingForMe;

  @override
  Future<List<SwapRequest>> fetchSentRequests(int myProfileId) async =>
      sentRequests;

  @override
  Future<void> createSwapRequest({
    required CareSchedule schedule,
    required int proposedActualParentId,
    String? proposedHandoffTime,
    String? requestMessage,
    required Member myProfile,
    required List<Member> allProfiles,
  }) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    createdSwapRequests.add({
      'date': CareSchedule.isoDate(schedule.scheduleDate),
      'proposed': proposedActualParentId,
      'handoff': proposedHandoffTime,
      'message': requestMessage,
      'requester': myProfile.id,
      'scheduleId': schedule.id,
      'childId': schedule.childId,
      // F-85: the snapshot the revert replays is the log of a base write made
      // just before the request.
      'baseWritten': updated.any((u) => u.id == schedule.id),
    });
  }

  @override
  Future<void> approveSwap(int swapRequestId,
      {String? approvalNote, required List<Member> allProfiles}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    if (alreadyAnswered.contains(swapRequestId)) {
      throw const SwapAlreadyAnswered(
          'Esta solicitação já foi respondida e não está mais pendente.');
    }
    approvedSwaps.add((id: swapRequestId, note: approvalNote));
  }

  /// S-25: requests the server reports as answered another way.
  Set<int> alreadyAnswered = {};

  /// F-118: each batch call — the ids in the order sent, and the note.
  final approvedBatches = <({List<int> ids, String? note})>[];

  @override
  Future<ApproveAllResult> approveSwaps(List<SwapRequest> requests,
      {String? approvalNote, required List<Member> allProfiles}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    final ids = [for (final r in requests) r.id];
    approvedBatches.add((ids: ids, note: approvalNote));
    return ApproveAllResult(
      approved: [for (final id in ids) if (!alreadyAnswered.contains(id)) id],
      skipped: [for (final id in ids) if (alreadyAnswered.contains(id)) id],
    );
  }

  @override
  Future<void> rejectSwap(int swapRequestId,
      {String? reason, required List<Member> allProfiles}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    rejectedSwaps.add((id: swapRequestId, reason: reason));
  }

  @override
  Future<void> cancelSwap(int swapRequestId,
      {required List<Member> allProfiles}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    cancelledSwaps.add(swapRequestId);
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
    if (throwOnWrite != null) throw throwOnWrite!;
    revertRequests.add({
      'date': CareSchedule.isoDate(scheduleDate),
      'currentActual': currentActualProfileId,
      'scheduled': scheduledParentId,
      'message': requestMessage,
      'restoreNotes': restoreNotes,
      'requester': myProfile.id,
      'childId': childId,
      'scheduleId': scheduleId,
    });
  }

  @override
  Future<void> approveRevert(int swapRequestId,
      {String? approvalNote, required List<Member> allProfiles}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    approvedReverts.add((id: swapRequestId, note: approvalNote));
  }

  @override
  Future<void> rejectRevert(int swapRequestId,
      {String? reason, required List<Member> allProfiles}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    rejectedReverts.add((id: swapRequestId, reason: reason));
  }

  @override
  Future<void> cancelRevert(int swapRequestId,
      {required List<Member> allProfiles}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    cancelledReverts.add(swapRequestId);
  }

  @override
  Future<PreEditNotes?> fetchPreEditNotes(DateTime scheduleDate,
          {int? childId}) async =>
      preEditNotes;

  // ── F-07 ──
  /// Every `set_schedule_mode` call, as (mode, baseChildId).
  final List<(String, int?)> scheduleModeCalls = [];

  @override
  Future<int> setScheduleMode(String mode, {int? baseChildId}) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    scheduleModeCalls.add((mode, baseChildId));
    final current = family;
    if (current != null) {
      family = Family(
        id: current.id,
        name: current.name,
        plan: current.plan,
        trialEndsAt: current.trialEndsAt,
        compPremiumAt: current.compPremiumAt,
        scheduleMode: mode,
      );
    }
    return days.length;
  }

  // ── F-67 ──
  /// Every relato the fake knows about; [addDayAccount] appends to it the way
  /// the RPC would, authored by the first member (the signed-in one).
  List<DayAccount> dayAccounts = [];
  Object? throwOnDayAccount;
  int writtenToday = 0;

  @override
  Future<List<DayAccount>> fetchDayAccounts(
      DateTime start, DateTime end) async {
    final from = DateTime(start.year, start.month, start.day);
    final to = DateTime(end.year, end.month, end.day);
    return [
      for (final a in dayAccounts)
        if (!a.accountDate.isBefore(from) && !a.accountDate.isAfter(to)) a,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<int> addDayAccount({
    required DateTime date,
    required String body,
    int? correctsId,
  }) async {
    if (throwOnDayAccount != null) throw throwOnDayAccount!;
    final id = 900 + dayAccounts.length;
    dayAccounts = [
      ...dayAccounts,
      DayAccount(
        id: id,
        familyId: 1,
        accountDate: DateTime(date.year, date.month, date.day),
        authorProfileId: members.first.id,
        body: body.trim(),
        correctsId: correctsId,
        createdAt: DateTime.now().toUtc(),
      ),
    ];
    writtenToday++;
    return id;
  }

  @override
  Future<int> countDayAccountsWrittenToday(int authorId) async =>
      writtenToday;

  // ── F-76 ──
  /// What [searchHistory] answers, and every query it was asked.
  List<HistorySearchHit> historyHits = [];
  final List<String> historyQueries = [];
  Object? throwOnHistorySearch;

  @override
  Future<List<HistorySearchHit>> searchHistory(String query) async {
    historyQueries.add(query);
    if (throwOnHistorySearch != null) throw throwOnHistorySearch!;
    return historyHits;
  }

  // ── F-75 ──
  /// Every reply the fake knows about; [addDayAccountReply] appends the way
  /// the RPC would, authored by the first member (the signed-in one).
  List<DayAccountReply> dayAccountReplies = [];
  Object? throwOnDayAccountReply;

  @override
  Future<List<DayAccountReply>> fetchDayAccountReplies(
          List<int> accountIds) async =>
      [
        for (final r in dayAccountReplies)
          if (accountIds.contains(r.accountId)) r,
      ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<int> addDayAccountReply({
    required int accountId,
    required String body,
    int? correctsId,
  }) async {
    if (throwOnDayAccountReply != null) throw throwOnDayAccountReply!;
    final id = 700 + dayAccountReplies.length;
    dayAccountReplies = [
      ...dayAccountReplies,
      DayAccountReply(
        id: id,
        familyId: 1,
        accountId: accountId,
        authorProfileId: members.first.id,
        body: body.trim(),
        correctsId: correctsId,
        createdAt: DateTime.now().toUtc(),
      ),
    ];
    return id;
  }

  // ── F-52 ──
  /// Every aviso the fake knows about, newest first — the calendar reads it
  /// through [fetchDayNotices] and the strip decides from it.
  List<DayNotice> dayNotices = const [];
  List<({String reason, int? etaMinutes, String request, String? note})>
      sentNotices = [];
  List<int> cancelledNotices = [];

  @override
  Future<List<DayNotice>> fetchDayNotices(DateTime date) async => dayNotices;

  @override
  Future<int> sendDayNotice({
    required String reason,
    int? etaMinutes,
    required String request,
    String? note,
  }) async {
    sentNotices.add((
      reason: reason,
      etaMinutes: etaMinutes,
      request: request,
      note: note
    ));
    return 1;
  }

  /// The answers this fake received, and the swap id it hands back for a
  /// `keeping` — null stands for "no swap", which is what `helping` produces.
  List<({int noticeId, String outcome, String? note})> answeredNotices = [];
  int? answerSwapId = 77;

  @override
  Future<int?> answerDayNotice({
    required int noticeId,
    required String outcome,
    String? note,
  }) async {
    answeredNotices
        .add((noticeId: noticeId, outcome: outcome, note: note));
    return outcome == 'keeping' ? answerSwapId : null;
  }

  @override
  Future<void> cancelDayNotice(int noticeId) async =>
      cancelledNotices.add(noticeId);

  @override
  Future<List<AppNotification>> fetchNotifications(int myProfileId) async =>
      notifications;

  @override
  Future<void> markAllNotificationsRead(int myProfileId) async {
    markAllReadCalls++;
    notifications = [
      for (final n in notifications)
        AppNotification(
          id: n.id,
          recipientProfileId: n.recipientProfileId,
          type: n.type,
          title: n.title,
          message: n.message,
          params: n.params,
          swapRequestId: n.swapRequestId,
          isRead: true,
          createdAt: n.createdAt,
        ),
    ];
  }

  /// More than one subscriber (calendar + badge) — all get poked.
  final List<void Function()> workflowCallbacks = [];

  void Function()? get workflowCallback =>
      workflowCallbacks.isEmpty ? null : _fireAllWorkflow;

  void _fireAllWorkflow() {
    for (final cb in List.of(workflowCallbacks)) {
      cb();
    }
  }

  @override
  Future<void Function()> watchWorkflowChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    workflowCallbacks.add(onChange);
    return () => workflowCallbacks.remove(onChange);
  }

  // ── Lote 4: sudo elevation (S-10) ──
  /// Passwords the fake accepts; anything else answers like the real 401.
  String? sudoPassword;

  /// What [elevate] reports as `elevated_until`; null exercises the local
  /// 5-minute fallback.
  String? sudoElevatedUntil;

  /// Set to answer with a transport failure instead of a verdict.
  Object? throwOnElevate;

  final List<String> elevateAttempts = [];

  @override
  Future<String?> elevate(String password) async {
    elevateAttempts.add(password);
    if (throwOnElevate != null) throw throwOnElevate!;
    if (sudoPassword != null && password == sudoPassword) {
      return sudoElevatedUntil;
    }
    throw const ElevationRefused(
        serverMessage: 'Senha incorreta.', wrongPassword: true);
  }

  // ── S-21: the second proof ────────────────────────────────────────────────

  /// Codes asked for, in order. `null` entries are impossible: the sheet never
  /// asks without a session.
  int codeRequests = 0;
  final List<String> codeAttempts = [];

  /// The code this fake will accept. Null means every code is refused.
  String? sudoCode;

  /// Set to make the request itself fail — a throttle (429) or an outage.
  ElevationRefused? throwOnRequestCode;

  @override
  Future<int> requestElevationCode() async {
    codeRequests++;
    if (throwOnRequestCode != null) throw throwOnRequestCode!;
    return SudoRules.codeTtl.inMinutes;
  }

  @override
  Future<String?> elevateWithCode(String code) async {
    codeAttempts.add(code);
    if (sudoCode != null && code == sudoCode) return sudoElevatedUntil;
    throw const ElevationRefused(
        serverMessage: 'Código incorreto.', wrongCode: true);
  }

  // ── Lote 4: sign-up and invitations ──
  /// What [fetchInviteInfo] resolves to; null makes every token invalid.
  InviteInfo? inviteInfo;

  /// Refuses the founder branch with this catalog key.
  String? signUpFailureKey;

  /// What [registerInvitee] answers; defaults to success.
  InviteeResult inviteeResult = const InviteeRegistered();

  final List<Map<String, Object?>> signUps = [];
  final List<Map<String, Object?>> inviteeRegistrations = [];

  /// F-80: what `referral_enabled` answers (dark by default, like prod).
  bool referralEnabled = false;
  int referralEnabledFetches = 0;

  /// F-80: what `attribute_referral` answers, and the calls it received.
  String? attributeAnswer = 'attributed';
  final List<Map<String, String>> attributions = [];

  @override
  Future<bool> fetchReferralEnabled() async {
    referralEnabledFetches++;
    return referralEnabled;
  }

  @override
  Future<String?> attributeReferral(
      {required String code, required String channel}) async {
    attributions.add({'code': code, 'channel': channel});
    return attributeAnswer;
  }

  /// F-80 PR 2: what `my_referral_code` answers, and how often it was asked.
  /// The fake answers like the server: nothing while the flag is off.
  String? myReferralCode = 'ABCDEFGH23';
  int referralCodeFetches = 0;

  @override
  Future<String?> fetchMyReferralCode() async {
    referralCodeFetches++;
    if (publicSettings['feature.referral'] != 'true') return null;
    return myReferralCode;
  }

  /// U-69: what [fetchInvitationPreview] answers; null keeps today's form.
  InvitationPreview? invitationPreview;
  int previewLookups = 0;

  @override
  Future<InvitationPreview?> fetchInvitationPreview(String token) async {
    previewLookups++;
    return invitationPreview;
  }

  @override
  Future<InviteInfo?> fetchInviteInfo(String token) async {
    inviteLookups++;
    // F-88: a lookup the server never answered.
    if (inviteUnreachableTimes > 0) {
      inviteUnreachableTimes--;
      throw const InviteUnreachable();
    }
    return InviteFormRules.isTokenShaped(token) ? inviteInfo : null;
  }

  int inviteLookups = 0;
  int inviteUnreachableTimes = 0;

  /// F-88: what `invite_token_status` answers, and the founder's offer.
  String inviteTokenStatus = 'unusable';
  PendingInvitationOffer? pendingInvitation;
  final List<String> joinedFromEmptyFamily = [];

  @override
  Future<String> fetchInviteTokenStatus(String token) async =>
      inviteTokenStatus;

  /// F-113: what `decline_invitation` answers (null = nothing to decline),
  /// the tokens it was called with, and a call that cannot reach the server.
  String? declineAnswer = 'Ana';
  bool declineFails = false;
  final List<String> declinedTokens = [];

  @override
  Future<String?> declineInvitation(String token) async {
    if (declineFails) throw Exception('offline');
    declinedTokens.add(token);
    return declineAnswer;
  }

  /// F-113: the inviter a reopened declined link names.
  String? declinedInviter;

  @override
  Future<String?> fetchDeclinedInviter(String token) async => declinedInviter;

  @override
  Future<PendingInvitationOffer?> fetchMyPendingInvitation() async =>
      pendingInvitation;

  /// F-108: what `invitation_offer_for_token` answers, keyed by token.
  Map<String, PendingInvitationOffer> tokenOffers = {};

  @override
  Future<PendingInvitationOffer?> fetchInvitationOfferForToken(
          String token) async =>
      tokenOffers[token];

  @override
  Future<void> joinInvitationFromEmptyFamily(String token) async {
    if (throwOnWrite != null) throw throwOnWrite!;
    joinedFromEmptyFamily.add(token);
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
    signUps.add({
      'acquisition': acquisition,
      'childFirstName': childFirstName,
      'email': email,
      'fullName': fullName,
      'role': role,
      'familyName': familyName,
      'language': languageCode,
      'referralCode': referralCode,
      'referralChannel': referralChannel,
    });
    if (signUpFailureKey != null) throw SignUpFailure(signUpFailureKey!);
  }

  @override
  Future<InviteeResult> registerInvitee({
    required String token,
    required String fullName,
    required String password,
    bool confirmMigration = false,
  }) async {
    inviteeRegistrations.add({
      'token': token,
      'fullName': fullName,
      'confirmMigration': confirmMigration,
    });
    return inviteeResult;
  }

  /// F-108: the confirmation-path sign-ups of an invitee, in order.
  final List<Map<String, Object?>> inviteeSignUps = [];

  @override
  Future<void> signUpInvitee({
    required String email,
    required String password,
    required String fullName,
    required String inviteToken,
    required String languageCode,
  }) async {
    inviteeSignUps.add({
      'email': email,
      'fullName': fullName,
      'inviteToken': inviteToken,
      'language': languageCode,
    });
    if (signUpFailureKey != null) throw SignUpFailure(signUpFailureKey!);
  }

  // ── F-57: social-login onboarding ──
  /// Refuses [completeOauthOnboarding] with this server text when set.
  String? onboardingRefusalMessage;

  /// What [claimInvitation] answers; defaults to success.
  InviteeResult claimResult = const InviteeRegistered();

  /// What [authProviders] reports — password-only by default.
  List<String> providers = const ['email'];

  /// U-50: what the server answers to [sessionHasPassword] — `true` by
  /// default, the password-only account [providers] describes. `null` is a
  /// server that did not answer. Deliberately NOT derived from [providers]:
  /// the two are independent facts, which is the whole item.
  bool? hasPassword = true;

  /// U-30: what [signInIdentities] reports — none by default, which is the
  /// session shape the F-57 tests were written against (providers only).
  List<SignInIdentity> identities = const [];

  /// What [sessionDisplayName] prefills.
  String? displayName;

  /// What [sessionEmail] reports — the address the onboarding screen shows so
  /// a wrong Google account is identifiable.
  String? sessionEmailValue;

  final List<Map<String, Object?>> onboardings = [];
  final List<Map<String, Object?>> claims = [];

  @override
  Future<void> completeOauthOnboarding({
    required String fullName,
    required String role,
    required String familyName,
    Acquisition? acquisition,
    String? childFirstName,
  }) async {
    onboardings.add({
      'acquisition': acquisition,
      'childFirstName': childFirstName,
      'fullName': fullName,
      'role': role,
      'familyName': familyName,
    });
    if (onboardingRefusalMessage != null) {
      throw OnboardingRefused(onboardingRefusalMessage);
    }
  }

  @override
  Future<InviteeResult> claimInvitation({
    required String token,
    required String fullName,
    bool confirmMigration = false,
  }) async {
    claims.add({
      'token': token,
      'fullName': fullName,
      'confirmMigration': confirmMigration,
    });
    return claimResult;
  }

  @override
  List<String> authProviders() => providers;

  @override
  Future<bool?> sessionHasPassword() async => hasPassword;

  @override
  List<SignInIdentity> signInIdentities() => identities;

  @override
  String? sessionDisplayName() => displayName;

  @override
  String? sessionEmail() => sessionEmailValue;

  // ── Lote 4: family page, invitations and custom roles ──
  List<Role> roles = const [];
  List<FamilyInvitation> invitations = const [];

  /// Thrown by whichever family/invitation/role write is exercised next.
  Object? throwOnFamilyWrite;

  /// Whether [sendInvitationEmail] reports success.
  bool inviteEmailSucceeds = true;

  final List<String> renames = [];
  final List<Map<String, Object?>> createdInvitations = [];
  final List<int> revokedInvitations = [];
  final List<int> mailedInvitations = [];
  final List<Map<String, Object?>> customRoleWrites = [];
  final List<int> deletedRoles = [];

  @override
  Future<List<Role>> fetchRoles() async => roles;

  @override
  Future<void> renameFamily(String name) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    renames.add(name);
    family = Family(id: family?.id ?? 1, name: name, plan: family?.plan ?? 'free');
  }

  @override
  Future<List<FamilyInvitation>> fetchOpenInvitations() async => invitations;

  @override
  Future<int> createInvitation({
    required String? email,
    required int roleId,
    int? profileId,
  }) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    final clean = email?.trim().toLowerCase() ?? '';
    createdInvitations
        .add({'email': email, 'roleId': roleId, 'profileId': profileId});
    final now = DateTime.now().toUtc();
    // F-108: the placeholder's open, unexpired invitation is the one link —
    // sharing again returns it, and an address typed later lands on it.
    final open = profileId == null
        ? null
        : invitations
            .where((i) => i.profileId == profileId && i.isPending(now))
            .firstOrNull;
    if (open != null && (clean.isEmpty || open.isLink)) {
      if (clean.isNotEmpty) {
        invitations = [
          for (final i in invitations)
            if (i.id == open.id)
              FamilyInvitation(
                id: i.id,
                email: clean,
                roleId: i.roleId,
                token: i.token,
                expiresAt: i.expiresAt,
                profileId: i.profileId,
              )
            else
              i,
        ];
      }
      return open.id;
    }
    // F-101: the renewed row is what the page re-reads and shares; the fake
    // keeps the resend semantics (the old open one is gone).
    invitations = [
      for (final i in invitations)
        if (!(clean.isNotEmpty && i.email == clean) &&
            !(profileId != null && i.profileId == profileId))
          i,
      FamilyInvitation(
        id: 42,
        email: clean,
        roleId: roleId,
        token: 'renewed-0000-0000-0000-000000000042',
        expiresAt: now.add(const Duration(days: 7)),
        profileId: profileId,
      ),
    ];
    return 42;
  }

  /// F-56: what the page asked `add_pending_member` for, in order.
  final List<Map<String, Object?>> addedPending = [];
  final List<int> removedPending = [];

  @override
  Future<({int profileId, int? invitationId})> addPendingMember({
    required String fullName,
    required int roleId,
    String? email,
  }) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    addedPending.add({'fullName': fullName, 'roleId': roleId, 'email': email});
    final clean = email?.trim() ?? '';
    final profileId = 500 + addedPending.length;
    if (clean.isEmpty) return (profileId: profileId, invitationId: null);
    // The RPC issues the invitation in the same transaction — the page
    // re-reads it (F-108 shares it right away).
    invitations = [
      ...invitations,
      FamilyInvitation(
        id: 42,
        email: clean.toLowerCase(),
        roleId: roleId,
        token: 'born-0000-0000-0000-000000000042',
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 7)),
        profileId: profileId,
      ),
    ];
    return (profileId: profileId, invitationId: 42);
  }

  @override
  Future<void> removePendingMember(int profileId) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    removedPending.add(profileId);
  }

  /// F-62: what the page asked `attach_pending_member` for, in order.
  final List<Map<String, Object?>> attachedPending = [];

  @override
  Future<int> attachPendingMember({
    required int invitationId,
    required String fullName,
  }) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    attachedPending.add({'invitationId': invitationId, 'fullName': fullName});
    return 600 + attachedPending.length;
  }

  @override
  Future<void> revokeInvitation(int invitationId) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    revokedInvitations.add(invitationId);
  }

  // ── F-50: the Visualizador ──
  final List<String> viewerWrites = [];

  @override
  Future<int> createViewerInvitation(
      {required String email, required int roleId}) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    viewerWrites.add('invite:$email:$roleId');
    return 900 + viewerWrites.length;
  }

  @override
  Future<void> promoteMemberToFull(int profileId) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    viewerWrites.add('promote:$profileId');
  }

  @override
  Future<void> removeViewer(int profileId) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    viewerWrites.add('remove:$profileId');
  }

  @override
  Future<void> leaveFamilyAsViewer() async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    viewerWrites.add('leave');
  }

  @override
  Future<bool> sendInvitationEmail(int invitationId) async {
    mailedInvitations.add(invitationId);
    return inviteEmailSucceeds;
  }

  @override
  Future<void> createCustomRole({required String label, String? emoji}) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    customRoleWrites.add({'label': label, 'emoji': emoji, 'id': null});
  }

  @override
  Future<void> updateCustomRole(
      {required int roleId, required String label, String? emoji}) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    customRoleWrites.add({'label': label, 'emoji': emoji, 'id': roleId});
  }

  @override
  Future<void> deleteCustomRole(int roleId) async {
    if (throwOnFamilyWrite != null) throw throwOnFamilyWrite!;
    deletedRoles.add(roleId);
  }

  // ── F-55: the child entity ──
  List<Child> children = [];
  Object? throwOnChildWrite;
  final List<String> childWrites = [];

  @override
  Future<List<Child>> fetchChildren() async => List.of(children);

  @override
  Future<int> addChild(String firstName) async {
    if (throwOnChildWrite != null) throw throwOnChildWrite!;
    childWrites.add('add:$firstName');
    final id = children.fold<int>(0, (m, c) => c.id > m ? c.id : m) + 1;
    children = [
      ...children,
      Child(
          id: id,
          familyId: family?.id ?? 1,
          firstName: ChildRules.normalize(firstName),
          sortOrder: children.length),
    ];
    return id;
  }

  @override
  Future<void> renameChild(
      {required int childId, required String firstName}) async {
    if (throwOnChildWrite != null) throw throwOnChildWrite!;
    childWrites.add('rename:$childId:$firstName');
    children = [
      for (final c in children)
        c.id == childId
            ? Child(
                id: c.id,
                familyId: c.familyId,
                firstName: ChildRules.normalize(firstName),
                sortOrder: c.sortOrder)
            : c,
    ];
  }

  @override
  Future<void> removeChild(int childId) async {
    if (throwOnChildWrite != null) throw throwOnChildWrite!;
    childWrites.add('remove:$childId');
    children = [for (final c in children) if (c.id != childId) c];
  }

  // ── F-55 PR 2: the day agenda ──
  List<ChildEvent> childEvents = [];
  Object? throwOnEventWrite;
  Object? throwOnEventRead;
  final List<String> eventWrites = [];

  /// The agenda channel's listener, so a test can deliver a change.
  void Function()? agendaListener;

  @override
  Future<void Function()> watchAgendaChanges(void Function() onChange) async {
    agendaListener = onChange;
    return () => agendaListener = null;
  }

  @override
  Future<List<ChildEvent>> fetchChildEvents(DateTime from, DateTime to,
      {bool includeDeleted = false}) async {
    if (throwOnEventRead != null) throw throwOnEventRead!;
    final a = DateTime(from.year, from.month, from.day);
    final b = DateTime(to.year, to.month, to.day);
    return [
      for (final e in childEvents)
        if (!e.eventDate.isBefore(a) &&
            !e.eventDate.isAfter(b) &&
            (includeDeleted || !e.isDeleted))
          e,
    ];
  }

  @override
  Future<int> addChildEvent({
    required DateTime date,
    required String kind,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  }) async {
    if (throwOnEventWrite != null) throw throwOnEventWrite!;
    eventWrites.add('add:$kind:${childId ?? '-'}:${start ?? '-'}:'
        '${end ?? '-'}:${body ?? ''}${_notifyTag(notify)}');
    final id = childEvents.fold<int>(0, (m, e) => e.id > m ? e.id : m) + 1;
    childEvents = [
      ...childEvents,
      ChildEvent(
        id: id,
        familyId: family?.id ?? 1,
        childId: childId,
        eventDate: DateTime(date.year, date.month, date.day),
        startTime: start,
        endTime: end,
        kind: kind,
        body: (body ?? '').trim().isEmpty ? null : body!.trim(),
        createdBy: members.firstOrNull?.id,
        createdAt: DateTime.now().toUtc(),
        notifyTo: notify.to.wire,
        notifyPush: notify.push,
        notifyInApp: notify.inApp,
        remindMinutes: notify.remindMinutes,
      ),
    ];
    return id;
  }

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
    if (throwOnEventWrite != null) throw throwOnEventWrite!;
    eventWrites.add(
        'update:$id:$kind:${start ?? '-'}:${body ?? ''}${_notifyTag(notify)}');
    childEvents = [
      for (final e in childEvents)
        e.id == id
            ? ChildEvent(
                id: e.id,
                familyId: e.familyId,
                childId: childId,
                eventDate: DateTime(date.year, date.month, date.day),
                startTime: start,
                endTime: end,
                kind: kind,
                body: (body ?? '').trim().isEmpty ? null : body!.trim(),
                createdBy: e.createdBy,
                createdAt: e.createdAt,
              )
            : e,
    ];
  }

  @override
  Future<void> deleteChildEvent(int id) async {
    if (throwOnEventWrite != null) throw throwOnEventWrite!;
    eventWrites.add('delete:$id');
    childEvents = [
      for (final e in childEvents)
        e.id == id
            ? ChildEvent(
                id: e.id,
                familyId: e.familyId,
                childId: e.childId,
                eventDate: e.eventDate,
                startTime: e.startTime,
                endTime: e.endTime,
                kind: e.kind,
                body: e.body,
                createdBy: e.createdBy,
                createdAt: e.createdAt,
                deletedBy: members.firstOrNull?.id,
                deletedAt: DateTime.now().toUtc(),
              )
            : e,
    ];
  }

  @override
  Future<void> clearChildEventReminder(int id) async {
    if (throwOnEventWrite != null) throw throwOnEventWrite!;
    eventWrites.add('reminderOff:$id');
    childEvents = [
      for (final e in childEvents)
        e.id == id
            ? ChildEvent(
                id: e.id,
                familyId: e.familyId,
                childId: e.childId,
                eventDate: e.eventDate,
                startTime: e.startTime,
                endTime: e.endTime,
                kind: e.kind,
                body: e.body,
                batchId: e.batchId,
                createdBy: e.createdBy,
                createdAt: e.createdAt,
                notifyTo: e.notifyTo,
                notifyPush: e.notifyPush,
                notifyInApp: e.notifyInApp,
              )
            : e,
    ];
  }

  /// F-55 PR 4: the creator's choice, when there is one, in a write's tag.
  static String _notifyTag(AgendaNotify n) => n.to == AgendaAudience.none
      ? ''
      : ':notify=${n.to.wire}/${n.push ? 'push' : '-'}/'
          '${n.inApp ? 'app' : '-'}/${n.remindMinutes ?? '-'}';

  // ── F-64: the verifiable report ──
  List<ReportAttestation> attestations = [];
  Object? throwOnIssue;
  Object? throwOnAttach;
  final List<String> attestWrites = [];
  Map<String, dynamic> verifyAnswer = const {'state': 'unknown'};

  @override
  Future<({String id, DateTime expiresAt})> issueReportAttestation(
      DateTime from, DateTime to) async {
    if (throwOnIssue != null) throw throwOnIssue!;
    const id = '3f2c9a1e-7b4d-4c2a-9e8f-0a1b2c3d4e5f';
    attestWrites.add('issue');
    return (id: id, expiresAt: DateTime.utc(2027, 9, 24));
  }

  @override
  Future<void> attachReportHash(String id, String sha256) async {
    if (throwOnAttach != null) throw throwOnAttach!;
    attestWrites.add('hash:$sha256');
  }

  @override
  Future<List<ReportAttestation>> fetchReportAttestations() async =>
      attestations;

  @override
  Future<void> revokeReportAttestation(String id) async {
    attestWrites.add('revoke:$id');
  }

  /// F-96: the verify page's read fails this many times, then answers.
  int verifyFailures = 0;

  @override
  Future<Map<String, dynamic>> verifyReportAttestation(String id) async {
    if (verifyFailures > 0) {
      verifyFailures--;
      throw Exception('offline');
    }
    return verifyAnswer;
  }

  // ── F-35: the family's Conversa ──
  List<ChatMessage> chatMessages = [];
  List<ChatRead> chatReads = [];
  bool chatPushMuted = false;
  Object? throwOnChatSend;

  /// Every chat write, in order, as a readable line.
  final List<String> chatWrites = [];
  int _nextChatId = 500;

  /// The profile the fake chat RPCs act as.
  int chatActorId = 1;

  @override
  Future<List<ChatMessage>> fetchChatPage({int? beforeId}) async {
    final older = [
      for (final m in chatMessages)
        if (beforeId == null || m.id < beforeId) m
    ]..sort((a, b) => a.id.compareTo(b.id));
    return older.length <= chatPageSize
        ? older
        : older.sublist(older.length - chatPageSize);
  }

  @override
  Future<List<ChatMessage>> fetchChatMessagesAfter(int afterId) async =>
      [for (final m in chatMessages) if (m.id > afterId) m]
        ..sort((a, b) => a.id.compareTo(b.id));

  @override
  Future<List<ChatMessage>> fetchChatMessagesForPeriod(
          DateTime fromUtc, DateTime toUtcExclusive) async =>
      chatMessages;

  @override
  Future<List<ChatMessage>> fetchChatMessagesByIds(List<int> ids) async =>
      [for (final m in chatMessages) if (ids.contains(m.id)) m];

  @override
  Future<List<ChatRead>> fetchChatReads(List<int> messageIds) async =>
      [for (final r in chatReads) if (messageIds.contains(r.messageId)) r];

  /// The chat channel's listener, so a test can deliver a change.
  void Function()? chatListener;

  @override
  Future<void Function()> watchChatChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    chatListener = onChange;
    return () => chatListener = null;
  }

  @override
  Future<int> sendChatMessage(
      {required String body, int? quoteId, DateTime? quotedDay}) async {
    if (throwOnChatSend != null) throw throwOnChatSend!;
    final id = _nextChatId++;
    final day = quotedDay == null
        ? '-'
        : '${quotedDay.year}-${quotedDay.month.toString().padLeft(2, '0')}-'
            '${quotedDay.day.toString().padLeft(2, '0')}';
    chatWrites.add('send:$body:${quoteId ?? '-'}:$day');
    chatMessages = [
      ...chatMessages,
      ChatMessage(
          id: id,
          authorProfileId: chatActorId,
          body: body.trim(),
          quoteId: quoteId,
          quotedDay: quotedDay,
          createdAt: DateTime.utc(2026, 9, 24, 12)),
    ];
    return id;
  }

  @override
  Future<int> markChatRead(int upToId) async {
    chatWrites.add('read:$upToId');
    var n = 0;
    for (final m in chatMessages) {
      if (m.id > upToId || m.authorProfileId == chatActorId) continue;
      if (chatReads.any(
          (r) => r.messageId == m.id && r.profileId == chatActorId)) {
        continue;
      }
      chatReads = [
        ...chatReads,
        ChatRead(
            messageId: m.id,
            profileId: chatActorId,
            readAt: DateTime.utc(2026, 9, 24, 12, 30)),
      ];
      n++;
    }
    return n;
  }

  @override
  Future<bool> fetchChatPushMuted() async => chatPushMuted;

  @override
  Future<int> fetchChatUnreadCount(int profileId) async => ChatRules.unreadFor(
      profileId,
      [
        for (final m in chatMessages)
          (id: m.id, author: m.authorProfileId, body: m.body)
      ],
      [
        for (final r in chatReads)
          (messageId: r.messageId, profileId: r.profileId, readAt: r.readAt)
      ]);

  @override
  Future<void> setChatPushMuted(bool muted) async {
    chatWrites.add('mute:$muted');
    chatPushMuted = muted;
  }

  /// F-122: the handoff reminder's moment, every write in order, and a
  /// failure to raise on the next write.
  HandoffMoment? handoffMoment;
  final handoffWrites = <HandoffMoment?>[];
  Object? throwOnHandoffWrite;

  @override
  Future<HandoffMoment?> fetchHandoffMoment() async => handoffMoment;

  @override
  Future<void> setHandoffMoment(HandoffMoment? moment) async {
    if (throwOnHandoffWrite case final error?) throw error;
    handoffWrites.add(moment);
    handoffMoment = moment;
  }

  /// F-134: the stored choices, every write as a readable line, and failures
  /// to raise. The Conversa and the handoff come from their own fields above.
  PushPrefs pushPrefs = const PushPrefs();
  final pushPrefWrites = <String>[];
  Object? throwOnPushPrefsRead;
  Object? throwOnPushPrefsWrite;

  @override
  Future<PushPrefs> fetchPushPrefs() async {
    if (throwOnPushPrefsRead case final error?) throw error;
    return pushPrefs
        .withChatMuted(chatPushMuted)
        .withHandoffMoment(handoffMoment);
  }

  @override
  Future<void> setPushCategory(PushCategory category,
      {required bool on}) async {
    if (throwOnPushPrefsWrite case final error?) throw error;
    pushPrefWrites.add('${category.wire}:$on');
    pushPrefs = pushPrefs.withCategory(category, on: on);
  }

  @override
  Future<void> setQuietHours(
      {required bool on,
      required QuietTime from,
      required QuietTime to}) async {
    if (throwOnPushPrefsWrite case final error?) throw error;
    pushPrefWrites.add('quiet:$on '
        '${PushPrefs.wireTime(from)}-${PushPrefs.wireTime(to)}');
    pushPrefs = pushPrefs.withQuiet(on: on, from: from, to: to);
  }

  /// S-27: the Conversa push preview switch.
  bool chatPushPreview = false;

  @override
  Future<bool> fetchChatPushPreview() async => chatPushPreview;

  @override
  Future<void> setChatPushPreview(bool on) async => chatPushPreview = on;

  // ── F-34: shared expenses ──
  List<Expense> expenses = [];
  List<ExpenseHistoryEntry> expenseHistory = [];
  List<ExpenseSettlement> settlements = [];
  Object? throwOnExpenseWrite;

  /// Every write, in order, as a readable line — what the tests assert on.
  final List<String> expenseWrites = [];
  int _nextExpenseId = 100;

  /// The profile the fake RPCs act as (created_by, settlement's from).
  int expenseActorId = 1;

  @override
  Future<List<Expense>> fetchExpenses(
          {DateTime? from, DateTime? to, bool includeDeleted = false}) async =>
      [
        for (final e in expenses)
          if ((includeDeleted || !e.isDeleted) &&
              (from == null || !e.spentOn.isBefore(from)) &&
              (to == null || !e.spentOn.isAfter(to)))
            e
      ];

  @override
  Future<List<ExpenseHistoryEntry>> fetchExpenseHistory(
          List<int> expenseIds) async =>
      [
        for (final h in expenseHistory)
          if (expenseIds.contains(h.expenseId)) h
      ];

  @override
  Future<List<ExpenseSettlement>> fetchSettlements() async => settlements;

  Expense _expenseRow(int id, int? childId, String description, String category,
          int amountCents, int paidBy, DateTime spentOn, String method,
          List<SplitPart> parts) =>
      Expense(
        id: id,
        childId: childId,
        description: description,
        category: category,
        amountCents: amountCents,
        paidBy: paidBy,
        spentOn: spentOn,
        splitMethod: method,
        createdBy: expenseActorId,
        createdAt: DateTime.utc(2026, 9, 24),
        shares: [
          for (final s in ExpenseSplit.split(
              amountCents, SplitMethod.parse(method)!, parts))
            ExpenseShare(
                profileId: s.profileId,
                weight: s.weight,
                shareCents: s.shareCents)
        ],
      );

  String _partsText(List<SplitPart> parts) =>
      [for (final p in parts) '${p.profileId}=${p.value}'].join(',');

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
  }) async {
    if (throwOnExpenseWrite != null) throw throwOnExpenseWrite!;
    final id = _nextExpenseId++;
    expenseWrites.add('add:$description:$category:$amountCents:$paidBy:'
        '$method:${_partsText(parts)}');
    expenses = [
      _expenseRow(id, childId, description, category, amountCents, paidBy,
          spentOn, method, parts),
      ...expenses
    ];
    return id;
  }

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
    if (throwOnExpenseWrite != null) throw throwOnExpenseWrite!;
    expenseWrites.add('update:$id:$description:$amountCents:$method:'
        '${_partsText(parts)}');
    expenses = [
      for (final e in expenses)
        e.id == id
            ? _expenseRow(id, childId, description, category, amountCents,
                paidBy, spentOn, method, parts)
            : e
    ];
  }

  @override
  Future<void> deleteExpense(int id) async {
    if (throwOnExpenseWrite != null) throw throwOnExpenseWrite!;
    expenseWrites.add('delete:$id');
    expenses = [for (final e in expenses) if (e.id != id) e];
  }

  @override
  Future<int> requestSettlement(
      {int? childId,
      required int toProfileId,
      required int amountCents,
      String? reference}) async {
    if (throwOnExpenseWrite != null) throw throwOnExpenseWrite!;
    final id = _nextExpenseId++;
    expenseWrites.add('settle:$toProfileId:$amountCents'
        '${reference == null ? '' : ':$reference'}');
    settlements = [
      ExpenseSettlement(
          id: id,
          childId: childId,
          fromProfile: expenseActorId,
          toProfile: toProfileId,
          amountCents: amountCents,
          status: 'pending',
          createdAt: DateTime.utc(2026, 9, 24),
          reference: reference),
      ...settlements
    ];
    return id;
  }

  Object? throwOnRemind;

  @override
  Future<void> remindSettlement({int? childId, required int toProfileId}) async {
    if (throwOnRemind != null) throw throwOnRemind!;
    expenseWrites.add('remind:$toProfileId');
  }

  /// F-102: the gates the page asked the admins about, in order.
  final List<String> premiumAsks = [];
  Object? throwOnPremiumAsk;

  @override
  Future<int> requestPremiumFromAdmin({required String gate}) async {
    if (throwOnPremiumAsk != null) throw throwOnPremiumAsk!;
    premiumAsks.add(gate);
    return 1;
  }

  /// The expense channel's listener, so a test can deliver a change.
  void Function()? expenseListener;

  @override
  Future<void Function()> watchExpenseChanges(void Function() onChange,
      {void Function(bool connected)? onStatus}) async {
    expenseListener = onChange;
    return () => expenseListener = null;
  }

  ExpenseSettlement _withStatus(ExpenseSettlement s, String status,
          {String? note}) =>
      ExpenseSettlement(
          id: s.id,
          childId: s.childId,
          fromProfile: s.fromProfile,
          toProfile: s.toProfile,
          amountCents: s.amountCents,
          status: status,
          createdAt: s.createdAt,
          answeredAt: DateTime.utc(2026, 9, 24),
          reference: s.reference,
          answerNote: note);

  @override
  Future<void> answerSettlement(int id,
      {required bool received, String? note}) async {
    if (throwOnExpenseWrite != null) throw throwOnExpenseWrite!;
    expenseWrites
        .add('answer:$id:$received${note == null ? '' : ':$note'}');
    settlements = [
      for (final s in settlements)
        s.id == id
            ? _withStatus(s, received ? 'confirmed' : 'rejected', note: note)
            : s
    ];
  }

  @override
  Future<void> cancelSettlement(int id) async {
    if (throwOnExpenseWrite != null) throw throwOnExpenseWrite!;
    expenseWrites.add('cancel:$id');
    settlements = [
      for (final s in settlements) s.id == id ? _withStatus(s, 'cancelled') : s
    ];
  }

  // ── F-55 PR 3: the routine ──
  List<ChildRoutine> childRoutines = [];

  /// The last planned day the fake's routine reaches.
  DateTime planEnd = DateTime(2026, 10, 31);

  @override
  Future<List<ChildRoutine>> fetchChildRoutines() async =>
      [for (final r in childRoutines) if (!r.isStopped) r];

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
    if (throwOnEventWrite != null) throw throwOnEventWrite!;
    final id = routineId ?? 'r${childRoutines.length + 1}';
    eventWrites.add('routine:${routineId ?? 'new'}:$kind:'
        '${weekdays.join(',')}:${childId ?? '-'}:${start ?? '-'}:${body ?? ''}'
        '${_notifyTag(notify)}');
    final days = AgendaRules.routineDays(from, planEnd, weekdays);
    if (routineId != null) {
      childEvents = [
        for (final e in childEvents)
          if (!(e.batchId == routineId && !e.eventDate.isBefore(from))) e,
      ];
    }
    var next = childEvents.fold<int>(0, (m, e) => e.id > m ? e.id : m);
    childEvents = [
      ...childEvents,
      for (final d in days)
        ChildEvent(
          id: ++next,
          familyId: family?.id ?? 1,
          childId: childId,
          eventDate: d,
          startTime: start,
          endTime: end,
          kind: kind,
          body: (body ?? '').trim().isEmpty ? null : body!.trim(),
          batchId: id,
          createdBy: members.firstOrNull?.id,
          createdAt: DateTime.now().toUtc(),
        ),
    ];
    childRoutines = [
      for (final r in childRoutines)
        if (r.id != id) r,
      ChildRoutine(
        id: id,
        familyId: family?.id ?? 1,
        kind: kind,
        childId: childId,
        startTime: start,
        endTime: end,
        body: body,
        weekdays: [...weekdays]..sort(),
        startsOn: from,
        endsOn: planEnd,
      ),
    ];
    return (routineId: id, created: days.length, until: planEnd);
  }

  @override
  Future<int> stopChildRoutine(
      {required String routineId, required DateTime from}) async {
    if (throwOnEventWrite != null) throw throwOnEventWrite!;
    eventWrites.add('stop:$routineId');
    final before = childEvents.length;
    childEvents = [
      for (final e in childEvents)
        if (!(e.batchId == routineId && !e.eventDate.isBefore(from))) e,
    ];
    childRoutines = [
      for (final r in childRoutines)
        if (r.id != routineId) r
    ];
    return before - childEvents.length;
  }

  // ── Lote 4: profile, account and the LGPD export ──
  ExportBundle exportBundle = const ExportBundle();

  /// Thrown by whichever profile/account write is exercised next.
  Object? throwOnProfileWrite;

  final List<Map<String, Object?>> nameUpdates = [];
  final List<Map<String, Object?>> roleUpdates = [];
  final List<Map<String, Object?>> adminUpdates = [];
  final List<String> passwordResets = [];
  final List<String> emailUpdates = [];
  final List<String> passwordUpdates = [];
  final List<String> accountActions = [];
  int exportFetches = 0;

  @override
  Future<void> updateOwnName(int profileId, String fullName) async {
    if (throwOnProfileWrite != null) throw throwOnProfileWrite!;
    nameUpdates.add({'id': profileId, 'name': fullName, 'own': true});
  }

  @override
  Future<void> updateMemberName(int profileId, String fullName) async {
    if (throwOnProfileWrite != null) throw throwOnProfileWrite!;
    nameUpdates.add({'id': profileId, 'name': fullName, 'own': false});
  }

  @override
  Future<void> setMemberRole(
      {required int profileId, required int roleId}) async {
    if (throwOnProfileWrite != null) throw throwOnProfileWrite!;
    roleUpdates.add({'id': profileId, 'roleId': roleId});
  }

  @override
  Future<void> setMemberAdmin(
      {required int profileId, required bool isAdmin}) async {
    if (throwOnProfileWrite != null) throw throwOnProfileWrite!;
    adminUpdates.add({'id': profileId, 'isAdmin': isAdmin});
  }

  @override
  Future<void> sendPasswordReset(String email, AppLanguage language) async {
    if (throwOnProfileWrite != null) throw throwOnProfileWrite!;
    passwordResets.add(email);
  }

  @override
  Future<void> updateOwnEmail(String email) async {
    if (throwOnProfileWrite != null) throw throwOnProfileWrite!;
    emailUpdates.add(email);
  }

  @override
  Future<void> updateOwnPassword(String password) async {
    if (throwOnProfileWrite != null) throw throwOnProfileWrite!;
    passwordUpdates.add(password);
    // F-66: a set password is one the server now reports.
    hasPassword = true;
  }

  @override
  Future<void> logAccountAction(String action) async {
    accountActions.add(action);
  }

  @override
  Future<ExportBundle> fetchExportData(int myProfileId) async {
    exportFetches++;
    return exportBundle;
  }

  // ── Lote 4: leaving, family deletion (S-11) and re-consent (S-15) ──
  PendingFamilyDeletion? pendingDeletion;

  /// Thrown by whichever lifecycle write is exercised next.
  Object? throwOnLifecycle;

  int deletionRequests = 0;
  int withdrawals = 0;
  int executions = 0;
  int purges = 0;
  int policyAccepts = 0;
  int cancelledExits = 0;
  final List<bool?> deletionResponses = [];
  final List<int?> accountDeletions = [];
  final List<String> accountEmails = [];

  @override
  Future<PendingFamilyDeletion?> fetchPendingFamilyDeletion() async =>
      pendingDeletion;

  @override
  Future<void> requestFamilyDeletion() async {
    if (throwOnLifecycle != null) throw throwOnLifecycle!;
    deletionRequests++;
  }

  @override
  Future<void> respondFamilyDeletion(bool? agree) async {
    if (throwOnLifecycle != null) throw throwOnLifecycle!;
    deletionResponses.add(agree);
  }

  @override
  Future<void> withdrawFamilyDeletion() async {
    if (throwOnLifecycle != null) throw throwOnLifecycle!;
    withdrawals++;
  }

  @override
  Future<void> executeFamilyDeletion() async {
    if (throwOnLifecycle != null) throw throwOnLifecycle!;
    executions++;
  }

  @override
  Future<void> purgeNow() async => purges++;

  @override
  Future<void> requestAccountDeletion({int? successorProfileId}) async {
    if (throwOnLifecycle != null) throw throwOnLifecycle!;
    accountDeletions.add(successorProfileId);
  }

  @override
  Future<void> cancelAccountDeletion() async {
    if (throwOnLifecycle != null) throw throwOnLifecycle!;
    cancelledExits++;
  }

  @override
  Future<void> sendAccountEmail(String emailType, {int? profileId}) async {
    accountEmails.add(emailType);
  }

  @override
  Future<void> acceptCurrentPolicy() async {
    if (throwOnLifecycle != null) throw throwOnLifecycle!;
    policyAccepts++;
  }

  // ── Lote 4: first-run onboarding (U-23) ──
  bool openInvitationExists = false;
  OnboardingFacts onboardingFacts = const OnboardingFacts();
  final List<OnboardingStamp> stamps = [];
  int dismissalsCleared = 0;

  /// Records whether the caller asked for the second (optional) read.
  final List<bool> onboardingFactReads = [];

  /// T-76: how often the calendar asked. A family that already has a second
  /// caregiver must never pay for this read.
  int openInvitationChecks = 0;

  @override
  Future<bool> hasOpenInvitation() async {
    openInvitationChecks++;
    return openInvitationExists;
  }

  @override
  Future<OnboardingFacts> fetchOnboardingFacts({
    required int myProfileId,
    bool includeSwapParticipation = true,
  }) async {
    onboardingFactReads.add(includeSwapParticipation);
    return onboardingFacts;
  }

  @override
  Future<void> stampOnboarding(OnboardingStamp stamp) async {
    stamps.add(stamp);
  }

  @override
  Future<void> clearChecklistDismissal() async => dismissalsCleared++;

  // ── Lote 6: reports (audit trail reads) ──
  List<ActivityLog> activityLogs = const [];
  List<AccountLog> accountLogs = const [];
  Map<int, SwapOrigin> resolutionOrigins = const {};
  Object? throwOnOrigins;

  /// Every (offset) the timeline asked for — "Carregar mais" is paging, and a
  /// test that cannot see the offsets cannot prove it.
  final List<int> activityOffsets = [];
  final List<int> accountOffsets = [];
  final List<List<int>> originLookups = [];

  /// Every (start, end) a report asked for — a screen that reloads on filter
  /// change can only be proven by the periods it queried.
  final List<(DateTime, DateTime)> periodReads = [];

  @override
  Future<List<CareSchedule>> fetchSchedulesForPeriod(
      DateTime start, DateTime end) async {
    periodReads.add((start, end));
    return days
        .where((d) =>
            !d.scheduleDate.isBefore(start) && !d.scheduleDate.isAfter(end))
        .toList();
  }

  @override
  Future<List<ActivityLog>> fetchRecentActivityLogs({int offset = 0}) async {
    activityOffsets.add(offset);
    return activityLogs.skip(offset).take(auditPageSize).toList();
  }

  /// Every (start, end) the Histórico asked the trail for.
  final List<(DateTime, DateTime)> periodLogReads = [];

  @override
  Future<List<ActivityLog>> fetchActivityLogsForPeriod(
      DateTime start, DateTime end) async {
    periodLogReads.add((start, end));
    return activityLogs
        .where((l) =>
            !l.affectedDate.isBefore(start) && !l.affectedDate.isAfter(end))
        .toList();
  }

  @override
  Future<List<AccountLog>> fetchAccountLogs({int offset = 0}) async {
    accountOffsets.add(offset);
    return accountLogs.skip(offset).take(auditPageSize).toList();
  }

  /// F-61: every action list the document asked the trail for.
  final List<List<String>> accountActionLookups = [];
  Object? throwOnAccountActions;

  @override
  Future<List<AccountLog>> fetchAccountLogsByAction(
      List<String> actions) async {
    accountActionLookups.add(actions);
    if (throwOnAccountActions != null) throw throwOnAccountActions!;
    return [
      for (final log in accountLogs)
        if (actions.contains(log.action)) log
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<Map<int, SwapOrigin>> fetchResolutionOrigins(List<int> logIds) async {
    originLookups.add(logIds);
    if (throwOnOrigins != null) throw throwOnOrigins!;
    return {
      for (final id in logIds)
        if (resolutionOrigins.containsKey(id)) id: resolutionOrigins[id]!,
    };
  }

  // ── F-09 (unused by the calendar slice, recorded so the fake stays honest) ──
  /// The registry, keyed the way the real table is: on the TOKEN. A device
  /// appears at most once however many times it registers, which is the
  /// UNIQUE constraint the server carries — a fake that allowed the same
  /// token twice would make a repair look like a leak.
  final List<String> registeredPushTokens = [];

  /// Every token [isDeviceRegistered] was asked about, in order. Recorded so a
  /// suite can pin WHICH question was asked: "is this device registered?" and
  /// "does this profile have any device?" are answered identically on the
  /// first phone and differently on the second.
  final List<String> deviceChecks = [];

  /// T-109: every (token, kind) written, in order — a repeat of a token is a
  /// `last_seen_at` touch on the real table.
  final List<(String, PushTargetKind)> pushWrites = [];

  @override
  Future<void> registerPushToken({
    required int myProfileId,
    required String token,
    required String platform,
    PushTargetKind kind = PushTargetKind.token,
    String? deviceLabel,
  }) async {
    pushWrites.add((token, kind));
    if (!registeredPushTokens.contains(token)) registeredPushTokens.add(token);
  }

  /// T-78: every channel the shell reported, in order.
  final List<String> touchedActivity = [];

  @override
  Future<void> touchActivity(String channel) async {
    touchedActivity.add(channel);
  }

  @override
  Future<void> deletePushToken(String token) async {
    registeredPushTokens.remove(token);
  }

  /// Keyed on the token alone: this fake serves one profile, and the server's
  /// own answer for another profile's device is `false` either way — RLS hides
  /// the row, so there is nothing to model.
  /// F-59: what [fetchPushReach] answers — no device anywhere, nothing
  /// unread, unless a scene says otherwise.
  bool accountHasPush = false;
  DateTime? newestUnreadAt;

  @override
  Future<({bool accountHasPush, DateTime? newestUnreadAt})> fetchPushReach(
          int myProfileId) async =>
      (accountHasPush: accountHasPush, newestUnreadAt: newestUnreadAt);

  @override
  Future<bool> isDeviceRegistered({
    required int myProfileId,
    required String token,
  }) async {
    deviceChecks.add(token);
    return registeredPushTokens.contains(token);
  }
}

const ana = Member(id: 1, fullName: 'Ana Souza', colorSlot: 1, userId: 'u1');
const bruno = Member(id: 2, fullName: 'Bruno Lima', colorSlot: 2, userId: 'u2');

/// The fixtures' today is the screen's: the family clock, which a test run can pin
/// (`TEST_TODAY`, flutter_test_config.dart). On the host clock the two agree.
DateTime get today => FamilyTime.now();
DateTime dayOfMonth(int day) => DateTime(today.year, today.month, day);

CareSchedule row(int id, DateTime date, int scheduled,
        {int? actual, int revision = 1, String? handoffTime}) =>
    CareSchedule.fromJson({
      'id': id,
      'schedule_date': CareSchedule.isoDate(date),
      'scheduled_parent_id': scheduled,
      'actual_parent_id': actual,
      'revision': revision,
      'revision_token': 'tok-$id',
      'handoff_time': ?handoffTime,
    });

Widget app(FakeCustodyDataSource ds,
        {AppLanguage language = AppLanguage.ptBr,
        AdminMode? adminMode,
        AnalyticsService? analytics,
        void Function(MemberLinkTarget target, int memberId)? onOpenMember,
        VoidCallback? onOpenChat}) =>
    AppL10n(
      l: Localization(language),
      setLanguage: (_) async {},
      child: MaterialApp(
        home: CalendarScreen(
          dataSource: ds,
          adminMode: adminMode ?? AdminMode(),
          analytics: analytics,
          // F-07: the legend's chips are tappable in the app, so they are
          // measured as targets here too (the U-32 gate reads this app).
          onOpenMember: onOpenMember ?? (_, _) {},
          onOpenChat: onOpenChat,
        ),
      ),
    );

/// A letter in the month grid only: since F-07 the legend's chips wear the
/// carers' initials too, so a bare find.text('A') would read the legend.
Finder inGrid(String t) =>
    find.descendant(of: find.byType(PageView), matching: find.text(t));

/// Tomorrow, unless the month ends today (then the write tests short-circuit
/// — the fixed today of a CI clock never hits it two runs in a row).
int? get futureDay {
  final lastDay = DateTime(today.year, today.month + 1, 0).day;
  return today.day == lastDay ? null : today.day + 1;
}

/// A member's chip in the day sheet, by the name it shows — since U-60 every
/// chip prints it (initial and first name).
Finder memberChip(String name) => find.byKey(ValueKey('member-chip:$name'));

Future<void> openDay(WidgetTester tester, int day) async {
  final finder = find.text('$day').last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// U-56: a day the reader can change, today or ahead, opens straight in the
/// editor; only a PAST day under the admin mode opens as the summary with the
/// U-25 pencil. One helper for both, so a test says "the editor" and not how.
Future<void> openDayEditor(WidgetTester tester, int day) async {
  await openDay(tester, day);
  final pencil = find.byKey(daySheetEditKey);
  if (pencil.evaluate().isNotEmpty) await tapSheet(tester, pencil);
}

/// The full editor is taller than the sheet's viewport — scroll the target
/// into view before tapping.
Future<void> tapSheet(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// U-37: sets a time through the platform picker an [AppTimeField] opens.
///
/// The dial's numbers are painted, not widgets, so the test switches the
/// dialog to keyboard entry and types hour and minute into its two fields.
/// The test host has no localization delegates, so the picker runs on the
/// English defaults — a 12-hour clock — and the period is tapped explicitly
/// rather than inherited from the wall clock the empty field opens on.
Future<void> pickTime(WidgetTester tester, Finder field,
    {required int hour, int minute = 0}) async {
  await tapSheet(tester, field);
  await tester.tap(find.byIcon(Icons.keyboard_outlined));
  await tester.pumpAndSettle();
  final inputs = find.descendant(
      of: find.byType(TimePickerDialog), matching: find.byType(TextFormField));
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  await tester.enterText(inputs.at(0), '$hour12');
  await tester.enterText(inputs.at(1), minute.toString().padLeft(2, '0'));
  await tester.tap(find.text(hour < 12 ? 'AM' : 'PM'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

/// Lets the save/clear SnackBar's dismiss timer fire so none outlives a test.
Future<void> settleSnack(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 9));
  await tester.pumpAndSettle();
}

/// U-28 QA: the month bar capitalises the heading — `formatMonthYear` lowercases
/// because its output usually sits inside a sentence.
String monthHeading(Localization l, DateTime month) {
  final text = l.formatMonthYear(month.year, month.month);
  return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
}

DateTime _monthAfter(DateTime d) => DateTime(d.year, d.month + 1, 1);
DateTime _monthBefore(DateTime d) => DateTime(d.year, d.month - 1, 1);

void main() {
  testWidgets('legend shows active members and the grid paints initials',
      (tester) async {
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(1, dayOfMonth(10), 1), row(2, dayOfMonth(11), 1, actual: 2)],
    );
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bruno'), findsOneWidget);
    // The legend's "Trocado". When day 11 falls inside the Hoje card's window
    // (on the 11th, say) the card wears the same word as its badge — counted
    // apart, or the test reads the calendar's date instead of the legend.
    final inTodayCard = find.descendant(
        of: find.byType(TodayCard), matching: find.text('Trocado'));
    expect(
        find.text('Trocado').evaluate().length -
            inTodayCard.evaluate().length,
        1);
    // Day 10 belongs to Ana ("A"); day 11 is swapped to Bruno ("B").
    expect(inGrid('A'), findsWidgets);
    expect(inGrid('B'), findsWidgets);
  });

  testWidgets('unassigned future day: sheet inserts with the chosen parent',
      (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    final day = futureDay;
    if (day == null) return;
    await openDay(tester, day);
    // Since lote 2 the sheet is the FULL editor — the planned-parent label
    // (U-29 moved the "(Planejado)" explainer into the label's info tip).
    expect(find.text(Localization(AppLanguage.ptBr)[K.editorScheduledParent]),
        findsOneWidget);

    await tapSheet(tester, memberChip('Bruno'));
    await tapSheet(tester, find.text('Salvar'));

    expect(ds.inserted, hasLength(1));
    expect(ds.inserted.single.scheduledParentId, 2);
    expect(ds.inserted.single.scheduleDate, dayOfMonth(day));
    expect(ds.updated, isEmpty);

    // The save confirmation SnackBar (web: Toast.ShowSuccess(K.ToastSaved)).
    expect(find.text('Salvo com sucesso'), findsOneWidget);
    await settleSnack(tester);
  });

  testWidgets(
      'assigned future day: sheet updates the FULL row with the token echo',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(5, dayOfMonth(day), 1, revision: 4)],
    );
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    await openDayEditor(tester, day);
    // S-09 (lote 2): the planned parent of an assigned day is locked for
    // non-admins — the note is the editable surface that triggers the update.
    await tester.enterText(find.byType(TextField), 'Trocar mochila');
    await tapSheet(tester, find.text('Salvar'));

    expect(ds.updated, hasLength(1));
    final sent = ds.updated.single;
    expect(sent.id, 5);
    expect(sent.scheduledParentId, 1);
    expect(sent.notes, 'Trocar mochila');
    final json = sent.toUpdateJson();
    expect(json['submitted_token'], 'tok-5', reason: 'T-35 echo must survive');
    expect(json['revision'], 4, reason: 'T-33 revision as read');

    await settleSnack(tester);
  });

  testWidgets('day conflict shows the "salvou primeiro" message',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(5, dayOfMonth(day), 1)],
    )..throwOnWrite = Exception(
        '{"code":"23505","message":"duplicate key value violates unique '
        'constraint \\"care_schedules_family_schedule_date_key\\""}');
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    await openDayEditor(tester, day);
    await tester.enterText(find.byType(TextField), 'Nota qualquer');
    await tapSheet(tester, find.text('Salvar'));

    expect(
        find.textContaining('salvou este dia primeiro'), findsOneWidget);
  });

  testWidgets('past days are read-only (day-protection mirror)',
      (tester) async {
    // Run this one only when the month has a past day (i.e. not on the 1st).
    if (today.day == 1) return;
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(9, dayOfMonth(1), 1)],
    );
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    final finder = find.text('1').last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    // The amber readonly banner (web: .readonly-banner / K.editorPastReadonly).
    expect(
        find.text('Dia passado — apenas visualização'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.text('Salvar'), findsNothing);
  });

  testWidgets('a Realtime event reloads the visible month', (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();
    final before = ds.monthFetches;

    ds.realtimeCallback!();
    // F-51: the event is coalesced — the reload lands after the quiet window.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(ds.monthFetches, greaterThan(before));
  });

  testWidgets('F-51: a burst of Realtime events — one per row of a range '
      'operation — folds into ONE reload', (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();
    final before = ds.monthFetches;
    final readsBefore = ds.monthReads.length;
    final today = FamilyTime.today();

    for (var i = 0; i < 30; i++) {
      ds.realtimeCallback!();
    }
    // Inside the window nothing has reloaded yet; after it, exactly once.
    await tester.pump(const Duration(milliseconds: 100));
    expect(ds.monthFetches, before);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    // T-106: the reload reads the month on screen once; the months either
    // side are read ahead again (the reload may have changed them).
    expect(
        ds.monthReads
            .skip(readsBefore)
            .where((m) => m == (today.year, today.month)),
        hasLength(1));
    expect(ds.monthReads.length - readsBefore, lessThanOrEqualTo(3));
  });

  // U-13/U-24 — the proof the pilot never gave: the SAME slice, English
  // session. Words come from the catalog, the day sheet question included;
  // names stay user data; the swapped legend translates.
  testWidgets('an English session renders the slice in English',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(1, dayOfMonth(day), 1, actual: 2)],
    );
    await tester.pumpWidget(app(ds, language: AppLanguage.en));
    await tester.pumpAndSettle();

    expect(find.text('Swapped'), findsOneWidget);
    expect(find.text('Trocado'), findsNothing);
    expect(find.text('Ana'), findsOneWidget, reason: 'names never translate');

    await openDayEditor(tester, day);
    // U-56: the planned field is gone for a non-admin; the pills lead.
    expect(find.text(Localization(AppLanguage.en)[K.editorActualParent]),
        findsOneWidget);
    expect(find.text('Planned: Ana Souza'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    // U-28 QA: the redundant "Responsável: X (swapped)" line is gone; the fact
    // it carried now rides as a badge on the field that owns it.
    expect(find.text('Swapped'), findsWidgets);
  });

  // ── U-28: the month bar ────────────────────────────────────────────────────

  testWidgets('the month name sits above the grid, not in the app bar',
      (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    final l = Localization(AppLanguage.ptBr);
    final month = monthHeading(l, today);
    expect(find.text(month), findsOneWidget);
    // The app bar names the TAB now — five actions up there were what
    // truncated the month to "agosto de..." for an admin.
    expect(find.text(l[K.navCalendar]), findsOneWidget);
    expect(
        tester.getTopLeft(find.text(month)).dy >
            tester.getTopLeft(find.text(l[K.navCalendar])).dy,
        isTrue,
        reason: 'the month must sit below the app bar, against its own grid');
  });

  testWidgets('the arrows step the month in both directions', (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    final l = Localization(AppLanguage.ptBr);
    final next = DateTime(today.year, today.month + 1, 1);
    final previous = DateTime(today.year, today.month - 1, 1);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text(monthHeading(l, next)), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text(monthHeading(l, previous)),
        findsOneWidget);
  });

  testWidgets('the calendar app bar carries the account button and nothing else',
      (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    // The language picker and the logout icon moved into the account menu;
    // logout living only here is the defect U-28 closes.
    expect(find.byIcon(Icons.language), findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);
    // U-36: the calendar's OWN actions stay with the calendar, behind ONE ⋮
    // menu with labelled items — no unlabelled action icon in the bar.
    expect(find.byIcon(Icons.more_vert), findsOneWidget);
    expect(find.byIcon(Icons.check_box_outlined), findsNothing);
    expect(find.byIcon(Icons.event_repeat), findsNothing);
    final l = Localization(AppLanguage.ptBr);
    expect(find.text(l[K.calWizard]), findsNothing);
    await tester.tap(find.byTooltip(l[K.calActionsMenu]));
    await tester.pumpAndSettle();
    expect(find.text(l[K.calWizard]), findsOneWidget);
    expect(find.text(l[K.calSelectDays]), findsOneWidget);
  });

  testWidgets('U-28: every assigned cell prints the carer initial',
      (tester) async {
    // This is the non-chromatic vector that lets the active slots drop their
    // hatch (see no_color_literal_test). If a cell ever stops printing the
    // initial, colour becomes the only way to tell two carers apart.
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(1, dayOfMonth(day), 1)],
    );
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byType(GridView), matching: find.text('A')),
        findsWidgets);
  });

  testWidgets('U-28: a handoff day shows the TIME, not an anonymous arrow',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(1, dayOfMonth(day), 1, handoffTime: '18:00')],
    );
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    expect(find.text('18:00'), findsOneWidget);
    expect(find.byIcon(Icons.swap_horiz), findsNothing);
  });

  testWidgets('U-28 QA: the legend names the role and never scrolls sideways',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(1, dayOfMonth(day), 1, actual: 2)],
    );
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    // It WRAPS. "Fernanda (Mãe)" is ~100 dp with its swatch, so four carers
    // plus the swap key is ~490 dp against a 360 dp phone — one line was never
    // going to hold them, and a sideways scroll hides the fourth carer behind
    // a gesture nobody knows is there.
    final l = Localization(AppLanguage.ptBr);
    expect(
        find.ancestor(
            of: find.text(l[K.calSwapped]), matching: find.byType(Wrap)),
        findsWidgets);
    // This fixture carries no roles, so the key is the bare first name; the
    // role suffix is exercised where the roles exist (family_page_test).
    expect(find.text('Ana'), findsWidgets);
  });

  // U-18 parity, in two tests and not one: pumping a second CalendarScreen of
  // the same type reuses the State, so the second data source would never be
  // read and the assertion would pass for the wrong reason.
  testWidgets('U-18 parity: a month with no swap has no swap key',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    // The key would be explaining something that is not on screen, and it costs
    // the grid the width of its own label.
    await tester.pumpWidget(app(FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(1, dayOfMonth(day), 1)],
    )));
    await tester.pumpAndSettle();
    expect(find.text(Localization(AppLanguage.ptBr)[K.calSwapped]), findsNothing);
  });

  testWidgets('U-18 parity: one swapped day brings the key back',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    await tester.pumpWidget(app(FakeCustodyDataSource(
      members: [ana, bruno],
      days: [row(1, dayOfMonth(day), 1, actual: 2)],
    )));
    await tester.pumpAndSettle();
    expect(
        find.text(Localization(AppLanguage.ptBr)[K.calSwapped]), findsOneWidget);
  });

  testWidgets('U-28 QA: the month name is not truncated by the actions',
      (tester) async {
    final l = Localization(AppLanguage.ptBr);
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    // The calendar's actions moved up to the app bar; sharing the month row
    // with them is what put "agosto de 20…" on screen.
    final month = find.text(monthHeading(l, today));
    expect(month, findsOneWidget);
    final text = tester.widget<Text>(month);
    expect(text.overflow, TextOverflow.ellipsis);
    final rendered = tester.renderObject<RenderBox>(month);
    expect(rendered.size.width, greaterThan(120),
        reason: 'the month owns the middle of its own bar now');
  });

  testWidgets('U-28 QA: legend keys are pills that sit side by side',
      (tester) async {
    // The regression this pins: a Container WITH an `alignment` expands to fill
    // whatever it is offered, so every key took a full row of the Wrap and the
    // legend became a stack of banners.
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    final first = tester.getRect(find.text('Ana'));
    final second = tester.getRect(find.text('Bruno'));
    expect(first.top, second.top,
        reason: 'two carers must share a row, not stack');
    expect(second.left, greaterThan(first.right),
        reason: 'and the second sits beside the first');
  });

  testWidgets('U-28 QA: the way back to today is a chip in the month bar',
      (tester) async {
    final l = Localization(AppLanguage.ptBr);
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();

    // On the current month there is nothing to go back from.
    expect(find.text(l[K.calToday]), findsNothing);

    // Looking at the FUTURE: today is behind, so the chip stands to the LEFT
    // of the month and its arrow points back.
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text(l[K.calToday]), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(tester.getRect(find.text(l[K.calToday])).right,
        lessThan(tester.getRect(find.text(monthHeading(l, _monthAfter(today)))).left));

    await tester.tap(find.text(l[K.calToday]));
    await tester.pumpAndSettle();
    expect(find.text(monthHeading(l, today)), findsOneWidget);
    expect(find.text(l[K.calToday]), findsNothing);

    // Looking at the PAST: today is ahead, so the chip crosses to the RIGHT
    // and its arrow turns around.
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
    expect(tester.getRect(find.text(l[K.calToday])).left,
        greaterThan(
            tester.getRect(find.text(monthHeading(l, _monthBefore(today)))).right));
  });

  testWidgets('U-28 QA: the today chip keeps its distance from the arrows',
      (tester) async {
    // A chip a thumb's width from "next month" is a mis-tap waiting to happen,
    // and the two do opposite things.
    final l = Localization(AppLanguage.ptBr);
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
    await tester.pumpWidget(app(ds));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    final chip = tester.getRect(find.text(l[K.calToday]));
    final nextArrow = tester.getRect(find.byIcon(Icons.chevron_right));
    expect(nextArrow.left - chip.right, greaterThan(16),
        reason: 'the chip must not sit against the month arrow');
  });

  // ── T-76: the F-31 invite nudge, measured again ─────────────────────────
  //
  // `invite_nudge_shown` / `invite_nudge_click` fed Umami until the
  // 23/08/2026 cutover and then stopped: the Flutter port kept the widget and
  // dropped the events, so the only loop that brings a NEW adult into the
  // product has been unmeasured ever since. These pin both halves plus the
  // visibility rule the same item added.
  group('T-76 — the invite nudge is measured again', () {
    const soloAdmin = Member(
        id: 1, fullName: 'Ana Souza', colorSlot: 1, userId: 'u1',
        isAdmin: true);

    late List<Map<String, dynamic>> payloads;

    /// The REAL service over a recording client, so the props travel exactly
    /// as they would in production (the family suite's FakeFunnel shape).
    AnalyticsService funnel() {
      payloads = [];
      return AnalyticsService(
        websiteId: 'site-1',
        host: 'https://umami.example',
        hostname: 'app.entrelares.app',
        client: MockClient((request) async {
          payloads.add((jsonDecode(request.body)
              as Map<String, dynamic>)['payload'] as Map<String, dynamic>);
          return http.Response('', 200);
        }),
      );
    }

    List<String> names() =>
        payloads.map((p) => p['name']).whereType<String>().toList();

    /// The nudge's CTA navigates, so the tree needs a router — and the route
    /// it lands on is part of what the tap promises.
    Widget routed(FakeCustodyDataSource ds, AnalyticsService analytics) =>
        AppL10n(
          l: Localization(AppLanguage.ptBr),
          setLanguage: (_) async {},
          child: MaterialApp.router(
            routerConfig: GoRouter(routes: [
              GoRoute(
                  path: '/',
                  builder: (_, _) => CalendarScreen(
                      dataSource: ds,
                      adminMode: AdminMode(),
                      analytics: analytics)),
              GoRoute(
                  path: '/family',
                  builder: (_, _) =>
                      const Scaffold(body: Text('família'))),
            ]),
          ),
        );

    testWidgets('an admin alone sees it, and the impression is sent once',
        (tester) async {
      final l = Localization(AppLanguage.ptBr);
      final ds = FakeCustodyDataSource(members: const [soloAdmin], days: []);
      final analytics = funnel();

      await tester.pumpWidget(app(ds, analytics: analytics));
      await tester.pumpAndSettle();

      expect(find.text(l[K.cardInviteTitle]), findsOneWidget);
      expect(names(), ['invite_nudge_shown']);
      // The channel is the dimension the whole F-48 funnel carries; without
      // it store and web traffic are one indistinguishable number.
      expect(payloads.single['data'], {'channel': analytics.channel});

      // A reload is not a second sighting: the count would then measure the
      // poll, not the reader.
      ds.realtimeCallback?.call();
      await tester.pumpAndSettle();
      expect(names(), ['invite_nudge_shown']);
    });

    testWidgets('T-76: an open invitation silences it, and nothing is sent',
        (tester) async {
      final l = Localization(AppLanguage.ptBr);
      final ds = FakeCustodyDataSource(members: const [soloAdmin], days: [])
        ..openInvitationExists = true;
      final analytics = funnel();

      await tester.pumpWidget(app(ds, analytics: analytics));
      await tester.pumpAndSettle();

      expect(find.text(l[K.cardInviteTitle]), findsNothing,
          reason: 'the admin already reached out — the prompt asks for '
              'something that is already in somebody\'s inbox');
      expect(names(), isEmpty);
    });

    testWidgets('a family with a second caregiver never pays for the read',
        (tester) async {
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
      final analytics = funnel();

      await tester.pumpWidget(app(ds, analytics: analytics));
      await tester.pumpAndSettle();

      expect(ds.openInvitationChecks, 0);
      expect(names(), isEmpty);
    });

    testWidgets('an unreadable answer keeps the prompt on screen',
        (tester) async {
      // Fails towards SHOWING: losing the only invite CTA to a failed bounded
      // read costs more than telling an admin to invite somebody twice.
      final l = Localization(AppLanguage.ptBr);
      final ds = _InvitationReadFails(members: const [soloAdmin], days: []);
      final analytics = funnel();

      await tester.pumpWidget(app(ds, analytics: analytics));
      await tester.pumpAndSettle();

      expect(find.text(l[K.cardInviteTitle]), findsOneWidget);
      expect(names(), ['invite_nudge_shown']);
    });

    testWidgets('the CTA sends invite_nudge_click and lands on Família',
        (tester) async {
      final l = Localization(AppLanguage.ptBr);
      final ds = FakeCustodyDataSource(members: const [soloAdmin], days: []);
      final analytics = funnel();

      await tester.pumpWidget(routed(ds, analytics));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l[K.cardInviteAction]));
      await tester.pumpAndSettle();

      expect(names(), ['invite_nudge_shown', 'invite_nudge_click']);
      expect(payloads.last['data'], {'channel': analytics.channel});
      expect(find.text('família'), findsOneWidget);
    });
  });
}

/// The one read T-76 added, failing the way a network read fails.
class _InvitationReadFails extends FakeCustodyDataSource {
  _InvitationReadFails({required super.members, required super.days});

  @override
  Future<bool> hasOpenInvitation() async =>
      throw Exception('SocketException: Failed host lookup');
}
