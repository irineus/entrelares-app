// F-119 — the F-114 conveniences become Premium (owner, 06/12/2026): the
// "como fica se aprovar" preview, the summary of my pending requests and
// "Aprovar os N pedidos". A free family SEES each door with the Premium mark
// and the tap opens the plan page with the door's own token (one per feature,
// one operator key for the three); a Premium family uses them as before; a
// failed or missing entitlement read keeps them open (the batch approval is
// the server's to refuse). The swap workflow itself stays free — answering
// one request is untouched.
import 'dart:typed_data';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/analytics_service.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/approve_all_sheet.dart';
import 'package:entrelares_app/widgets/pending_summary_launcher.dart';
import 'package:entrelares_app/widgets/premium_mark.dart';

import 'calendar_preview_f115_test.dart'
    show openRequest, monthForAna, entry, inPreview;
import 'calendar_slice_test.dart';
import 'family_page_test.dart' show FakeFunnel;
import 'pending_summary_f117_test.dart' show monthForBruno, mineTo;

final l = Localization(AppLanguage.ptBr);

Family _family(String plan) => Family(id: 7, name: 'Martins', plan: plan);

final _actions = PendingSummaryActions(
  share: (text, {Uint8List? image}) async {},
  whatsApp: (uri) async {},
  copy: (text) async {},
);

Widget _calendar(FakeCustodyDataSource ds, List<String> plan,
        {AnalyticsService? analytics,
        ValueNotifier<String?>? previewRequest}) =>
    AppL10n(
      l: l,
      setLanguage: (_) async {},
      child: MaterialApp(
        home: CalendarScreen(
          dataSource: ds,
          adminMode: AdminMode(),
          analytics: analytics,
          previewRequest: previewRequest,
          pendingSummary: _actions,
          onOpenPlanFor: plan.add,
        ),
      ),
    );

Widget _notif(FakeCustodyDataSource ds, List<String> plan,
        {List<String>? previews, AnalyticsService? analytics}) =>
    AppL10n(
      l: l,
      setLanguage: (_) async {},
      child: MaterialApp(
        home: NotificationsScreen(
          dataSource: ds,
          badge: NotificationBadge(ds),
          analytics: analytics,
          onOpenPreview: (from) => previews?.add(from),
          pendingSummary: _actions,
          onOpenPlanFor: plan.add,
        ),
      ),
    );

Finder _markOn(Finder door) =>
    find.descendant(of: door, matching: find.byKey(PremiumBadge.markKey));

Finder _sparkleOn(Finder door) =>
    find.descendant(of: door, matching: find.byKey(PremiumLeadingIcon.iconKey));

Future<void> _openSent(WidgetTester tester) async {
  await tester.tap(find.textContaining(l[K.notifTabSent]));
  await tester.pumpAndSettle();
}

void main() {
  group('the calendar\'s preview icon', () {
    testWidgets('a free family sees it with the mark; the tap opens the plan '
        'with swap-preview and counts the click — no preview', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final funnel = FakeFunnel();
      final plan = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
        ..family = _family('free')
        ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
      await tester.pumpWidget(_calendar(ds, plan, analytics: funnel.service));
      await tester.pumpAndSettle();

      expect(entry, findsOneWidget);
      expect(_markOn(entry), findsOneWidget);
      expect(tester.widget<IconButton>(entry).tooltip,
          l.format(KApp.swapToolsLockedTooltip, [l[KApp.previewEnter]]));

      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(plan, [SwapToolsRules.previewGate]);
      expect(inPreview(tester), isFalse);
      expect(funnel.dataOf(AnalyticsEvents.premiumGateClick),
          {'gate': 'swap-preview'});
    });

    testWidgets('a Premium family (or a trial) enters the preview as before',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final plan = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
        ..family = Family(
            id: 7,
            name: 'Martins',
            plan: 'free',
            trialEndsAt: DateTime.now().toUtc().add(const Duration(days: 5)))
        ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
      await tester.pumpWidget(_calendar(ds, plan));
      await tester.pumpAndSettle();

      expect(_markOn(entry), findsNothing);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(inPreview(tester), isTrue);
      expect(plan, isEmpty);
    });

    testWidgets('the operator turned the key off: a free family uses it',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final plan = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
        ..family = _family('free')
        ..publicSettings = const {'swap_tools.premium_only': 'false'}
        ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
      await tester.pumpWidget(_calendar(ds, plan));
      await tester.pumpAndSettle();

      expect(_markOn(entry), findsNothing);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(inPreview(tester), isTrue);
    });

    testWidgets('a failed entitlement read keeps the door open',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
        ..family = _family('free')
        ..throwOnFamily = Exception('offline')
        ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
      await tester.pumpWidget(_calendar(ds, []));
      await tester.pumpAndSettle();
      expect(entry, findsOneWidget);
      expect(_markOn(entry), findsNothing);
    });

    testWidgets('/?preview=pending does not open the preview for a free '
        'family', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final request = ValueNotifier<String?>(PendingPreviewRules.fromIncoming);
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
        ..family = _family('free')
        ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
      await tester.pumpWidget(_calendar(ds, [], previewRequest: request));
      await tester.pumpAndSettle();
      expect(inPreview(tester), isFalse);
      expect(request.value, isNull, reason: 'consumed, like the others');
    });
  });

  group('the summary\'s bar icon', () {
    final bar = find.byKey(CalendarScreen.summaryEntryKey);

    testWidgets('free: the mark IN PLACE of the count, the sentence kept in '
        'the tooltip; the tap opens the plan with swap-summary',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final plan = <String>[];
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..family = _family('free')
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(_calendar(ds, plan));
      await tester.pumpAndSettle();

      expect(bar, findsOneWidget);
      expect(_markOn(bar), findsOneWidget);
      expect(find.descendant(of: bar, matching: find.text('1')), findsNothing,
          reason: 'one badge per icon: the mark replaces the count');
      expect(
          tester.widget<IconButton>(bar).tooltip,
          l.format(KApp.swapToolsLockedTooltip, [
            l.format(KApp.pendingSummaryBarTooltip,
                [l.format(KApp.pendingSummaryTodayOne, ['Bruno'])])
          ]));
      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect(plan, [SwapToolsRules.summaryGate]);
    });

    testWidgets('Premium: the count, and the tap opens the sheet',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final plan = <String>[];
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..family = _family('premium')
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(_calendar(ds, plan));
      await tester.pumpAndSettle();
      expect(_markOn(bar), findsNothing);
      expect(find.descendant(of: bar, matching: find.text('1')), findsOneWidget);
      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect(plan, isEmpty);
    });
  });

  group('Para você / Enviadas', () {
    testWidgets('free: "Aprovar os N pedidos" is tonal with the sparkle and '
        'opens the plan with swap-approve-all — no confirmation, no call',
        (tester) async {
      final funnel = FakeFunnel();
      final plan = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..family = _family('free')
        ..pendingForMe = [
          openRequest(10, DateTime(2030, 1, 12), scheduleId: null),
          openRequest(11, DateTime(2030, 1, 13), scheduleId: null),
        ];
      await tester.pumpWidget(_notif(ds, plan, analytics: funnel.service));
      await tester.pumpAndSettle();

      final door = find.byKey(NotificationsScreen.approveAllKey);
      expect(door, findsOneWidget);
      expect(_sparkleOn(door), findsOneWidget);
      expect(find.text(l.format(KApp.approveAllAction, [2])), findsOneWidget);
      // The answer one by one stays free.
      expect(find.byKey(const ValueKey('swap-request-approve-10')),
          findsOneWidget);

      await tester.tap(door);
      await tester.pumpAndSettle();
      expect(plan, [SwapToolsRules.approveAllGate]);
      expect(find.byType(ApproveAllSheet), findsNothing);
      expect(funnel.dataOf(AnalyticsEvents.premiumGateClick),
          {'gate': 'swap-approve-all'});
    });

    testWidgets('Premium: the door opens the confirmation as before',
        (tester) async {
      final plan = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..family = _family('premium')
        ..pendingForMe = [
          openRequest(10, DateTime(2030, 1, 12), scheduleId: null),
          openRequest(11, DateTime(2030, 1, 13), scheduleId: null),
        ];
      await tester.pumpWidget(_notif(ds, plan));
      await tester.pumpAndSettle();
      final door = find.byKey(NotificationsScreen.approveAllKey);
      expect(_sparkleOn(door), findsNothing);
      await tester.tap(door);
      await tester.pumpAndSettle();
      expect(find.byType(ApproveAllSheet), findsOneWidget);
      expect(plan, isEmpty);
    });

    testWidgets('free: "Ver no calendário como fica" on Para você opens the '
        'plan with swap-preview', (tester) async {
      final plan = <String>[];
      final previews = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..family = _family('free')
        ..pendingForMe = [
          openRequest(10, dayOfMonth(today.day), scheduleId: 1)
        ];
      await tester.pumpWidget(_notif(ds, plan, previews: previews));
      await tester.pumpAndSettle();
      final door = find.byKey(
          NotificationsScreen.previewEntryKey(PendingPreviewRules.fromIncoming));
      expect(_sparkleOn(door), findsOneWidget);
      await tester.tap(door);
      expect(plan, [SwapToolsRules.previewGate]);
      expect(previews, isEmpty);
    });

    testWidgets('free: Enviadas\' preview and "Enviar resumo para Bruno" '
        'lead to the plan', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final plan = <String>[];
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..family = _family('free')
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(_notif(ds, plan, previews: []));
      await tester.pumpAndSettle();
      await _openSent(tester);

      final summary = find.byKey(NotificationsScreen.summaryEntryKey(bruno.id));
      expect(_sparkleOn(summary), findsOneWidget);
      await tester.tap(summary);
      await tester.pumpAndSettle();
      expect(plan, [SwapToolsRules.summaryGate]);

      final preview = find.byKey(
          NotificationsScreen.previewEntryKey(PendingPreviewRules.fromSent));
      await tester.tap(preview);
      expect(plan, [SwapToolsRules.summaryGate, SwapToolsRules.previewGate]);
    });

    testWidgets('a host that cannot open the plan shows no locked door',
        (tester) async {
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..family = _family('free')
        ..pendingForMe = [
          openRequest(10, DateTime(2030, 1, 12), scheduleId: null),
          openRequest(11, DateTime(2030, 1, 13), scheduleId: null),
        ];
      await tester.pumpWidget(AppL10n(
        l: l,
        setLanguage: (_) async {},
        child: MaterialApp(
          home: NotificationsScreen(
              dataSource: ds, badge: NotificationBadge(ds)),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(NotificationsScreen.approveAllKey), findsNothing);
    });
  });
}
