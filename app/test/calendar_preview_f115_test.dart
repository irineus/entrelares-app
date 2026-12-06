// F-115 — "Como fica se aprovar": the calendar painted with every open swap
// request applied, as S-25's approval would write it. The simulation itself
// is pinned in core (pending_preview_rules_test); these pin the screen: the
// entry's rule (owner, 05/12/2026: only while the month on screen has an open
// request), the strip, the marks that stay, the taps, the writes that leave,
// the doors from Para você / Enviadas and the event.
import 'dart:convert';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/analytics_service.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/theme/tokens.dart';
import 'package:entrelares_app/widgets/ui/ui.dart';

import 'calendar_slice_test.dart';

final l = Localization(AppLanguage.ptBr);

/// An open request on [date], written onto row [scheduleId].
SwapRequest openRequest(
  int id,
  DateTime date, {
  required int? scheduleId,
  int requesting = 2,
  int target = 1,
  int proposed = 2,
  String status = 'pending',
  int? preEditLogId,
}) =>
    SwapRequest.fromJson({
      'id': id,
      'schedule_date': CareSchedule.isoDate(date),
      'schedule_id': scheduleId,
      'requesting_profile_id': requesting,
      'target_profile_id': target,
      'proposed_actual_parent_id': proposed,
      'status': status,
      'pre_edit_log_id': preEditLogId,
    });

/// The whole month planned for Ana (row id = the day).
List<CareSchedule> monthForAna() => [
      for (var d = 1; d <= DateTime(today.year, today.month + 1, 0).day; d++)
        row(d, dayOfMonth(d), ana.id),
    ];

Finder get entry => find.byKey(CalendarScreen.previewEntryKey);
/// U-73: the preview has no banner — the month title says it is on.
bool inPreview(WidgetTester tester) => tester
    .widget<Text>(find.byKey(CalendarScreen.monthTitleKey))
    .data!
    .startsWith(l.format(KApp.previewTitle, ['']));

Widget calendar(FakeCustodyDataSource ds,
        {ValueNotifier<String?>? previewRequest,
        AnalyticsService? analytics}) =>
    AppL10n(
      l: l,
      setLanguage: (_) async {},
      child: MaterialApp(
        home: CalendarScreen(
          dataSource: ds,
          adminMode: AdminMode(),
          analytics: analytics,
          previewRequest: previewRequest,
        ),
      ),
    );

void main() {
  testWidgets('no open request in the month: no entry', (tester) async {
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna());
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();
    expect(entry, findsNothing);
  });

  testWidgets('a viewer never gets the entry', (tester) async {
    const viewer = Member(
        id: 3,
        fullName: 'Vera Lopes',
        colorSlot: 3,
        userId: 'u3',
        membershipType: 'viewer');
    final ds = FakeCustodyDataSource(
        members: [viewer, ana, bruno], days: monthForAna())
      ..frozenRequests = [openRequest(10, dayOfMonth(1), scheduleId: 1)];
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();
    expect(entry, findsNothing);
  });

  testWidgets('the entry paints the proposal, keeps the mark, and leaves',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
      ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();

    expect(entry, findsOneWidget);
    expect(inGrid('B'), findsNothing, reason: 'the real plan is all Ana');
    expect(inPreview(tester), isFalse);
    expect(find.byIcon(Icons.preview_outlined), findsOneWidget);

    await tester.tap(entry);
    await tester.pumpAndSettle();

    // U-73: no banner and no snack; the title and the filled icon say it.
    expect(inPreview(tester), isTrue);
    expect(find.descendant(of: entry, matching: find.byIcon(Icons.preview)),
        findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(AppBanner), findsNothing);
    expect(inGrid('B'), findsOneWidget,
        reason: 'the requested day shows the proposed carer');
    // The request is still a request: the bell stays on the cell.
    expect(find.byIcon(Icons.notifications_active), findsOneWidget);
    expect(
        find.bySemanticsLabel(
            RegExp(RegExp.escape(l.format(KApp.previewCellAria, ['Bruno Lima'])))),
        findsOneWidget);
    // Nothing was written.
    expect(ds.openRequestReads, 1);

    // The icon is the way out (U-73); its tooltip says so, with the count.
    expect(tester.widget<IconButton>(entry).tooltip,
        l[KApp.previewExitAppliedOne]);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(inPreview(tester), isFalse);
    expect(inGrid('B'), findsNothing);
    expect(tester.widget<IconButton>(entry).tooltip, l[KApp.previewEnter]);
  });

  testWidgets('U-73: nothing floats over the month — the icon sits on the '
      'info disc while on, and a reload changes nothing', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
      ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();
    Color? disc() => tester
        .widget<IconButton>(entry)
        .style
        ?.backgroundColor
        ?.resolve(const {});
    final info = tester.element(entry).tokens.info;
    expect(disc(), isNull, reason: 'off, the icon is a plain icon');

    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(disc(), info.container);
    expect(
        tester.widget<IconButton>(entry).style?.side?.resolve(const {})?.color,
        info.border);
    expect(find.byType(SnackBar), findsNothing,
        reason: 'a screenshot of the preview carries nothing over the month');

    await tester.drag(find.byType(PageView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(inPreview(tester), isTrue);
    expect(find.byType(SnackBar), findsNothing);
    expect(disc(), info.container);

    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(disc(), isNull);
  });

  testWidgets('U-73: under "reduce motion" the icon swaps at once',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
      ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pump();
    expect(find.descendant(of: entry, matching: find.byIcon(Icons.preview)),
        findsNothing,
        reason: 'no frame shows the filled glyph leaving');
    expect(
        find.descendant(of: entry, matching: find.byIcon(Icons.preview_outlined)),
        findsOneWidget);
  });

  testWidgets('the tooltip counts every open request of the family',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final nextMonth = DateTime(today.year, today.month + 1, 5);
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
      ..frozenRequests = [
        openRequest(10, dayOfMonth(day), scheduleId: day),
        openRequest(11, nextMonth, scheduleId: 999),
      ];
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(entry).tooltip,
        l.format(KApp.previewExitAppliedMany, [2]));
  });

  testWidgets('in the preview a plain day explains itself; the request day '
      'opens its panel', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final plain = day == 1 ? 2 : 1;
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
      ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();

    await openDay(tester, plain);
    expect(find.text(l[KApp.previewTapHint]), findsOneWidget);
    expect(find.text(l[K.commonSave]), findsNothing,
        reason: 'the editor never opens over a proposal');

    // The hint leaves on its own timer, action or not (U-73: a snack with an
    // action used to stay over the month until tapped).
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).persist, isFalse);

    // The snack's action leaves the preview.
    await tester.tap(find.widgetWithText(SnackBarAction, l[KApp.previewExit]));
    await tester.pumpAndSettle();
    expect(inPreview(tester), isFalse);

    await tester.tap(entry);
    await tester.pumpAndSettle();
    await openDay(tester, day);
    expect(find.textContaining(l[K.frozenSwapTitle]), findsOneWidget);
  });

  testWidgets('the preview plans, selects and clears nothing', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
      ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text(l[K.calWizard]), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text(l[K.calWizard]), findsNothing);
    expect(find.text(l[K.calSelectDays]), findsNothing);
    expect(find.byKey(CalendarScreen.askSwapMenuKey), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    // A long press selects nothing.
    await tester.longPress(inGrid('${day == 1 ? 2 : 1}').last);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close), findsNothing,
        reason: 'no contextual selection bar');
  });

  testWidgets('a revert whose snapshot is empty shows the day unplanned',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: [
      for (final d in monthForAna())
        if (d.id == day) row(day, dayOfMonth(day), ana.id, actual: bruno.id)
        else d,
    ])
      ..frozenRequests = [
        openRequest(10, dayOfMonth(day),
            scheduleId: day,
            status: 'revert_pending',
            proposed: ana.id,
            preEditLogId: 77),
      ]
      // The day did not exist before the swapped edit: approval deletes it.
      ..preEditSnapshots = {77: null};
    await tester.pumpWidget(calendar(ds));
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp(RegExp.escape(
            l[KApp.previewCellRemovedAria]))),
        findsOneWidget);
  });

  // The month it lands on is PendingPreviewRules.landingMonth (core).
  testWidgets('a request from Para você lands in the preview and is counted',
      (tester) async {
    final payloads = <Map<String, dynamic>>[];
    final analytics = AnalyticsService(
      websiteId: 'site-1',
      host: 'https://umami.example',
      hostname: 'app.entrelares.app',
      client: MockClient((request) async {
        payloads.add((jsonDecode(request.body) as Map<String, dynamic>)[
            'payload'] as Map<String, dynamic>);
        return http.Response('', 200);
      }),
    );
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(members: [ana, bruno], days: monthForAna())
      ..frozenRequests = [openRequest(10, dayOfMonth(day), scheduleId: day)];
    final request = ValueNotifier<String?>(PendingPreviewRules.fromIncoming);
    await tester.pumpWidget(
        calendar(ds, previewRequest: request, analytics: analytics));
    await tester.pumpAndSettle();

    expect(request.value, isNull, reason: 'consumed once');
    expect(inPreview(tester), isTrue);
    final event = payloads.firstWhere(
        (p) => p['name'] == AnalyticsEvents.calendarPreviewOpen);
    expect((event['data'] as Map)['from'], PendingPreviewRules.fromIncoming);
  });

  group('the doors in Notificações', () {
    Widget notif(FakeCustodyDataSource ds, void Function(String) onOpen) =>
        AppL10n(
          l: l,
          setLanguage: (_) async {},
          child: MaterialApp(
            home: NotificationsScreen(
              dataSource: ds,
              badge: NotificationBadge(ds),
              onOpenPreview: onOpen,
            ),
          ),
        );

    testWidgets('Para você offers it while something waits for me',
        (tester) async {
      final opened = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..pendingForMe = [openRequest(10, dayOfMonth(today.day), scheduleId: 1)];
      await tester.pumpWidget(notif(ds, opened.add));
      await tester.pumpAndSettle();
      final door = find.byKey(
          NotificationsScreen.previewEntryKey(PendingPreviewRules.fromIncoming));
      expect(door, findsOneWidget);
      expect(find.text(l[KApp.previewSeeInCalendar]), findsOneWidget);
      await tester.tap(door);
      expect(opened, [PendingPreviewRules.fromIncoming]);
    });

    testWidgets('nothing waiting: no door', (tester) async {
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: []);
      await tester.pumpWidget(notif(ds, (_) {}));
      await tester.pumpAndSettle();
      expect(find.text(l[KApp.previewSeeInCalendar]), findsNothing);
    });

    testWidgets('Enviadas offers it while one of mine is open',
        (tester) async {
      final opened = <String>[];
      final ds = FakeCustodyDataSource(members: [ana, bruno], days: [])
        ..sentRequests = [
          openRequest(11, dayOfMonth(today.day),
              scheduleId: 1, requesting: 1, target: 2, proposed: 1),
        ];
      await tester.pumpWidget(notif(ds, opened.add));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(l[K.notifTabSent]));
      await tester.pumpAndSettle();
      final door = find.byKey(
          NotificationsScreen.previewEntryKey(PendingPreviewRules.fromSent));
      expect(door, findsOneWidget);
      await tester.tap(door);
      expect(opened, [PendingPreviewRules.fromSent]);
    });
  });
}
