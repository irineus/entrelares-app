// T-114 — the reads that depend only on the reader's profile leave together.
//
// Measured in production (edge logs, 03/12/2026): each step of a serial chain
// is a round trip to us-west-2, ~0.4 s warm from Porto Alegre and seconds on a
// cold connection. These pin the SHAPE — what starts before what answers —
// with held reads, never with a clock.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:entrelares_db_contracts/models/expense.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'package:entrelares_app/services/notification_badge.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource, ana, bruno;

/// Every count read is held until [release]; [started] says which went out.
class _HeldCounts extends FakeCustodyDataSource {
  _HeldCounts() : super(members: [ana, bruno], days: []);

  final release = Completer<void>();
  final List<String> started = [];
  int profileReads = 0;

  @override
  Future<Member?> fetchOwnProfile() async {
    profileReads++;
    return super.fetchOwnProfile();
  }

  @override
  Future<List<SwapRequest>> fetchPendingForMe(int myProfileId) async {
    started.add('pending');
    await release.future;
    return const [];
  }

  @override
  Future<int> fetchChatUnreadCount(int profileId) async {
    started.add('chat');
    await release.future;
    return 3;
  }

  @override
  Future<List<ExpenseSettlement>> fetchSettlements() async {
    started.add('settlements');
    await release.future;
    return const [];
  }
}

void main() {
  group('NotificationBadge (T-114)', () {
    test('the three counts leave together, after the profile', () async {
      final ds = _HeldCounts();
      final badge = NotificationBadge(ds)
        ..chatOn = true
        ..expensesOn = true;

      final done = badge.refresh();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(ds.started, unorderedEquals(['pending', 'chat', 'settlements']),
          reason: 'none of them waits for another');
      ds.release.complete();
      await done;
      expect(badge.chatUnread, 3);
    });

    test('refreshes asked together run one chain, plus one to catch up',
        () async {
      final ds = _HeldCounts();
      final badge = NotificationBadge(ds)..chatOn = true;

      final a = badge.refresh();
      final b = badge.refresh();
      final c = badge.refresh();
      await Future<void>.delayed(Duration.zero);
      ds.release.complete();
      await Future.wait([a, b, c]);

      expect(ds.profileReads, 2,
          reason: 'the first chain, and one more for what asked meanwhile');
    });
  });
}
