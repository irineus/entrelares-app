import 'package:flutter/foundation.dart';

import 'custody_data_source.dart';

/// The bell badge state — ⚠️ mirror of `MainLayout.RefreshNotificationBadgeAsync`:
/// the count is the OPEN REQUESTS AWAITING ME (`fetchPendingForMe`), NOT the
/// unread notifications (the web's `UnreadCount` exists but nothing renders
/// it). Refreshes on the same triggers as the web: entering the authenticated
/// phase, tab navigation, workflow Realtime events and after page actions.
class NotificationBadge extends ChangeNotifier {
  final CustodyDataSource _dataSource;
  int count = 0;

  /// F-35: texts of others in the Conversa I have not read — counted only
  /// while [chatOn] (the module's flag, set by the app). The bar's bell shows
  /// [total]: pending requests plus unread texts.
  int chatUnread = 0;
  bool chatOn = false;

  /// U-65 (T-103 audit): settle-ups addressed to me that wait for my "Recebi /
  /// Não recebi" — counted nowhere before, so "Pedro diz que pagou" lived only
  /// in a push and a row of "Todas". Counted only while [expensesOn] (the
  /// module's tab is on for this member, set by the app) and shown on the
  /// Despesas tab, where the answer is — not in the bell.
  int settlementsToConfirm = 0;
  bool expensesOn = false;

  int get total => count + chatUnread;
  void Function()? _unwatch;
  void Function()? _unwatchChat;
  bool _disposed = false;

  NotificationBadge(this._dataSource);

  /// Entering the authenticated phase: first count + the Realtime trigger.
  Future<void> start() async {
    await refresh();
    if (_disposed || _unwatch != null) return;
    _unwatch = await _dataSource.watchWorkflowChanges(() => refresh());
    // F-35: a text read on another device of mine drops the Conversa's
    // counter here too; a new text already arrives as a notification row.
    try {
      _unwatchChat = await _dataSource.watchChatChanges(() {
        if (chatOn) refresh();
      });
    } catch (_) {/* the workflow channel and the reads still count */}
    if (_disposed) stop();
  }

  /// Leaving the authenticated phase: no badge for anonymous shells.
  void stop() {
    _unwatch?.call();
    _unwatch = null;
    _unwatchChat?.call();
    _unwatchChat = null;
    _set(0, 0, 0);
  }

  /// Best-effort: a failed read keeps the last known count (web parity — the
  /// badge is a hint, never a gate).
  /// T-114: a refresh asked while one is in flight does not start a second
  /// chain of round trips — it runs once more when the current one ends, so
  /// the change that asked for it is still counted. At boot the expenses tab,
  /// the chat tab and the push start each asked at the same instant.
  Future<void>? _inFlight;
  bool _again = false;

  Future<void> refresh() {
    if (_inFlight != null) {
      _again = true;
      return _inFlight!;
    }
    return _inFlight = () async {
      try {
        do {
          _again = false;
          await _count();
        } while (_again && !_disposed);
      } finally {
        _inFlight = null;
      }
    }();
  }

  /// The profile first (every count is keyed on it), then the three counts
  /// together — they were three round trips one after the other (T-114).
  Future<void> _count() async {
    try {
      final me = await _dataSource.fetchOwnProfile();
      if (me == null) {
        _set(0, 0, 0);
        return;
      }
      final pendingF = _dataSource.fetchPendingForMe(me.id);
      final unreadF = chatOn
          ? _dataSource
              .fetchChatUnreadCount(me.id)
              // The pending count still stands.
              .then<int>((n) => n, onError: (Object _) => 0)
          : Future.value(0);
      final keep = settlementsToConfirm;
      final settlementsF = expensesOn
          ? _dataSource.fetchSettlements().then<int>(
              (rows) => rows
                  .where((s) => s.isPending && s.toProfile == me.id)
                  .length,
              // Keep the last settle-up count.
              onError: (Object _) => keep)
          : Future.value(0);
      await Future.wait<Object?>([pendingF, unreadF, settlementsF]);
      _set((await pendingF).length, await unreadF, await settlementsF);
    } catch (_) {/* keep the last count */}
  }

  void _set(int value, int unread, int settlements) {
    if (_disposed ||
        (value == count &&
            unread == chatUnread &&
            settlements == settlementsToConfirm)) {
      return;
    }
    count = value;
    chatUnread = unread;
    settlementsToConfirm = settlements;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _unwatch?.call();
    _unwatch = null;
    _unwatchChat?.call();
    _unwatchChat = null;
    super.dispose();
  }
}
