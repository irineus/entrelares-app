// F-117 — the requester's summary of the requests waiting for someone's
// answer, ready for WhatsApp. The text and the picture's cells are pinned in
// core (pending_summary_rules_test); these pin the screens: the three doors
// (Enviadas per person, the Hoje card's one line only when nothing waits for
// MY answer, the preview's banner), the person picker, what each channel
// receives (text with the link last; the PNG only through Compartilhar), the
// picture's marks and the two events.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'package:entrelares_app/deep_link_urls.dart';
import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/analytics_service.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/pending_days_picture.dart';
import 'package:entrelares_app/widgets/pending_summary_launcher.dart';
import 'package:entrelares_app/widgets/pending_summary_sheet.dart';

import 'calendar_preview_f115_test.dart' show openRequest;
import 'calendar_slice_test.dart';
import 'family_page_test.dart' show FakeFunnel;

final l = Localization(AppLanguage.ptBr);

const carla = Member(id: 3, fullName: 'Carla Dias', colorSlot: 3, userId: 'u3');

class _Sent {
  final shared = <(String, Uint8List?)>[];
  final whatsApp = <Uri>[];
  final copied = <String>[];

  late final actions = PendingSummaryActions(
    share: (text, {image}) async => shared.add((text, image)),
    whatsApp: (uri) async => whatsApp.add(uri),
    copy: (text) async => copied.add(text),
  );
}

/// The whole month planned for Bruno (row id = the day).
List<CareSchedule> monthForBruno() => [
      for (var d = 1; d <= DateTime(today.year, today.month + 1, 0).day; d++)
        row(d, dayOfMonth(d), bruno.id),
    ];

/// Mine (Ana's, the reader's): Ana keeps [day], Bruno must answer.
List<SwapRequest> mineTo(int target, int day, {int id = 20}) => [
      openRequest(id, dayOfMonth(day),
          scheduleId: day, requesting: ana.id, target: target, proposed: ana.id),
    ];

Finder _inSheet(String text) => find.descendant(
    of: find.byType(PendingSummarySheet), matching: find.text(text));

Widget notif(FakeCustodyDataSource ds,
        {PendingSummaryActions? actions, AnalyticsService? analytics}) =>
    AppL10n(
      l: l,
      setLanguage: (_) async {},
      child: MaterialApp(
        home: NotificationsScreen(
          dataSource: ds,
          badge: NotificationBadge(ds),
          analytics: analytics,
          onOpenPreview: (_) {},
          pendingSummary: actions,
        ),
      ),
    );

Widget calendar(FakeCustodyDataSource ds,
        {PendingSummaryActions? actions,
        ValueNotifier<String?>? previewRequest}) =>
    AppL10n(
      l: l,
      setLanguage: (_) async {},
      child: MaterialApp(
        home: CalendarScreen(
          dataSource: ds,
          adminMode: AdminMode(),
          previewRequest: previewRequest,
          pendingSummary: actions,
        ),
      ),
    );

Future<void> openSent(WidgetTester tester) async {
  await tester.tap(find.textContaining(l[K.notifTabSent]));
  await tester.pumpAndSettle();
}

void main() {
  group('Enviadas', () {
    testWidgets('one door per person, named; WhatsApp gets the text with '
        'the link alone on the last line', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final funnel = FakeFunnel();
      final sent = _Sent();
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(
          notif(ds, actions: sent.actions, analytics: funnel.service));
      await tester.pumpAndSettle();
      await openSent(tester);

      final door = find.byKey(NotificationsScreen.summaryEntryKey(bruno.id));
      expect(door, findsOneWidget);
      expect(find.text(l.format(KApp.pendingSummarySendTo, ['Bruno'])),
          findsOneWidget);
      await tester.tap(door);
      await tester.pumpAndSettle();

      expect(find.byType(PendingSummarySheet), findsOneWidget);
      expect(find.text(l.format(KApp.pendingSummarySheetTitle, ['Bruno'])),
          findsOneWidget);
      final field = tester.widget<TextField>(
          find.byKey(PendingSummarySheet.fieldKey));
      final draft = field.controller!.text;
      expect(draft, startsWith('*${l[KApp.pendingSummaryTitle]}*\n'));
      expect(draft, contains(l.format(KApp.pendingSummaryHelloOne, ['Bruno'])));
      expect(draft, contains(l.format(KApp.pendingSummaryLineKeep, [
        '*${PendingSummaryRules.dayLabel(l, dayOfMonth(day))}*',
        'Ana',
      ])));
      expect(draft, isNot(contains('Souza')), reason: 'first names only');
      expect(draft, endsWith(l[KApp.pendingSummaryLinkLead]));

      // U-73: with the picture on, the secondary says it takes the text only.
      await tester.tap(_inSheet(l[KApp.shareTextOnlyWhatsApp]));
      await tester.pumpAndSettle();
      expect(sent.whatsApp, hasLength(1));
      expect(sent.whatsApp.single.host, 'wa.me');
      expect(sent.whatsApp.single.queryParameters['text'],
          '$draft\n${DeepLinkUrls.pendingAnswers}');

      expect(funnel.dataOf(AnalyticsEvents.pendingSummaryOpen)?['from'],
          PendingSummaryRules.fromSent);
      final send = funnel.dataOf(AnalyticsEvents.pendingSummarySend)!;
      expect(send['via'], PendingSummaryRules.viaWhatsApp);
      expect(send['image'], 'no');
      expect(send['edited'], 'no');
    });

    testWidgets('"Enviar com a imagem" sends the PNG of the picture; off, '
        'the buttons go back to Compartilhar / Enviar pelo WhatsApp and the '
        'text leaves alone; Copiar copies the text', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final sent = _Sent();
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(notif(ds, actions: sent.actions));
      await tester.pumpAndSettle();
      await openSent(tester);
      await tester
          .tap(find.byKey(NotificationsScreen.summaryEntryKey(bruno.id)));
      await tester.pumpAndSettle();

      // The picture: the requested day is Ana's, swapped, pending.
      final picture = find.byType(PendingDaysPicture);
      expect(picture, findsOneWidget);
      expect(
          find.descendant(
              of: picture, matching: find.byIcon(Icons.hourglass_top)),
          findsWidgets);
      expect(
          find.descendant(of: picture, matching: find.byIcon(Icons.swap_horiz)),
          findsWidgets);
      expect(
          find.descendant(
              of: picture,
              matching: find.text(l[KApp.pendingSummaryImageTitleOne])),
          findsOneWidget);

      // U-73: picture on — the primary says the picture goes.
      expect(_inSheet(l[KApp.commonShare]), findsNothing);
      expect(_inSheet(l[KApp.inviteHelpWhatsApp]), findsNothing);
      await tester.runAsync(() async {
        await tester.tap(_inSheet(l[KApp.shareWithImage]));
        for (var i = 0; i < 50 && sent.shared.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(sent.shared, hasLength(1));
      expect(sent.shared.single.$1,
          endsWith('\n${DeepLinkUrls.pendingAnswers}'));
      expect(sent.shared.single.$2, isNotNull);

      await tester.ensureVisible(find.byKey(PendingSummarySheet.imageToggleKey));
      await tester.tap(find.byKey(PendingSummarySheet.imageToggleKey));
      await tester.pumpAndSettle();
      expect(_inSheet(l[KApp.shareWithImage]), findsNothing);
      expect(_inSheet(l[KApp.shareTextOnlyWhatsApp]), findsNothing);
      expect(_inSheet(l[KApp.inviteHelpWhatsApp]), findsOneWidget);
      await tester.tap(_inSheet(l[KApp.commonShare]));
      await tester.pumpAndSettle();
      expect(sent.shared, hasLength(2));
      expect(sent.shared.last.$2, isNull);

      await tester.ensureVisible(find.byKey(PendingSummarySheet.copyKey));
      await tester.tap(find.byKey(PendingSummarySheet.copyKey));
      await tester.pumpAndSettle();
      expect(sent.copied.single, endsWith('\n${DeepLinkUrls.pendingAnswers}'));
    });

    testWidgets('an edited text is what leaves, the link still last',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final funnel = FakeFunnel();
      final sent = _Sent();
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(
          notif(ds, actions: sent.actions, analytics: funnel.service));
      await tester.pumpAndSettle();
      await openSent(tester);
      await tester
          .tap(find.byKey(NotificationsScreen.summaryEntryKey(bruno.id)));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(PendingSummarySheet.fieldKey), 'Responde, por favor.');
      await tester.ensureVisible(find.byKey(PendingSummarySheet.copyKey));
      await tester.tap(find.byKey(PendingSummarySheet.copyKey));
      await tester.pumpAndSettle();
      expect(sent.copied.single,
          'Responde, por favor.\n${DeepLinkUrls.pendingAnswers}');
      expect(funnel.dataOf(AnalyticsEvents.pendingSummarySend)?['edited'],
          'yes');
    });

    testWidgets('two people: two doors', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [ana, bruno, carla], days: monthForBruno())
        ..sentRequests = [
          ...mineTo(bruno.id, day),
          ...mineTo(carla.id, day, id: 21),
        ];
      await tester.pumpWidget(notif(ds, actions: _Sent().actions));
      await tester.pumpAndSettle();
      await openSent(tester);
      expect(find.byKey(NotificationsScreen.summaryEntryKey(bruno.id)),
          findsOneWidget);
      expect(find.byKey(NotificationsScreen.summaryEntryKey(carla.id)),
          findsOneWidget);
    });

    testWidgets('no door: without the host, for answered requests, or for '
        'requests to me', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..sentRequests = [
          openRequest(20, dayOfMonth(day),
              scheduleId: day,
              requesting: ana.id,
              target: bruno.id,
              proposed: ana.id,
              status: 'approved'),
        ];
      await tester.pumpWidget(notif(ds, actions: _Sent().actions));
      await tester.pumpAndSettle();
      await openSent(tester);
      expect(find.byKey(NotificationsScreen.summaryEntryKey(bruno.id)),
          findsNothing);

      final open = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(notif(open));
      await tester.pumpAndSettle();
      await openSent(tester);
      expect(find.byKey(NotificationsScreen.summaryEntryKey(bruno.id)),
          findsNothing, reason: 'a host without the summary offers none');
    });
  });

  // U-73, third round (owner, 06/12/2026): the door is an app-bar icon with
  // a count; the Hoje card no longer carries a summary line.
  group('the app-bar icon', () {
    final bar = find.byKey(CalendarScreen.summaryEntryKey);

    testWidgets('my requests wait for one person: the icon counts them and '
        'opens their sheet; the Hoje card says nothing', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(calendar(ds, actions: _Sent().actions));
      await tester.pumpAndSettle();
      expect(bar, findsOneWidget);
      expect(
          tester.widget<IconButton>(bar).tooltip,
          l.format(KApp.pendingSummaryBarTooltip,
              [l.format(KApp.pendingSummaryTodayOne, ['Bruno'])]));
      final count = mineTo(bruno.id, day).length;
      expect(find.descendant(of: bar, matching: find.text('$count')),
          findsOneWidget);
      expect(find.text(l.format(KApp.pendingSummaryTodayOne, ['Bruno'])),
          findsNothing, reason: 'no line above the month any more');
      expect(find.text(l[KApp.pendingSummarySend]), findsNothing);

      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect(find.byType(PendingSummarySheet), findsOneWidget);
    });

    testWidgets('something waits for MY answer: its line, and the icon too',
        (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [ana, bruno], days: monthForBruno())
        ..sentRequests = [...mineTo(bruno.id, day)]
        ..pendingForMe = [
          openRequest(30, dayOfMonth(day),
              scheduleId: day,
              requesting: bruno.id,
              target: ana.id,
              proposed: bruno.id),
        ];
      await tester.pumpWidget(calendar(ds, actions: _Sent().actions));
      await tester.pumpAndSettle();
      expect(find.byKey(CalendarScreen.requestStripKey), findsOneWidget);
      expect(bar, findsOneWidget,
          reason: 'the icon takes no line, so it no longer yields');
    });

    testWidgets('two people: counted, then asked to whom', (tester) async {
      final day = futureDay;
      if (day == null) return;
      final ds = FakeCustodyDataSource(
          members: [ana, bruno, carla], days: monthForBruno())
        ..sentRequests = [
          ...mineTo(bruno.id, day),
          ...mineTo(carla.id, day, id: 21),
        ];
      await tester.pumpWidget(calendar(ds, actions: _Sent().actions));
      await tester.pumpAndSettle();
      expect(
          tester.widget<IconButton>(bar).tooltip,
          l.format(KApp.pendingSummaryBarTooltip,
              [l.format(KApp.pendingSummaryTodayManyPeople, [2])]));
      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect(find.text(l[KApp.pendingSummaryPickTitle]), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('pending-summary-pick-${carla.id}')));
      await tester.pumpAndSettle();
      expect(find.text(l.format(KApp.pendingSummarySheetTitle, ['Carla'])),
          findsOneWidget);
    });

    testWidgets('a viewer is offered nothing', (tester) async {
      final day = futureDay;
      if (day == null) return;
      const viewer = Member(
          id: 1,
          fullName: 'Ana Souza',
          colorSlot: 1,
          userId: 'u1',
          membershipType: 'viewer');
      final ds = FakeCustodyDataSource(
          members: [viewer, bruno], days: monthForBruno())
        ..sentRequests = [...mineTo(bruno.id, day)];
      await tester.pumpWidget(calendar(ds, actions: _Sent().actions));
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
    });
  });

  testWidgets('U-73: the preview has no banner door; the app-bar icon stays',
      (tester) async {
    final day = futureDay;
    if (day == null) return;
    final ds = FakeCustodyDataSource(
        members: [ana, bruno], days: monthForBruno())
      ..frozenRequests = [...mineTo(bruno.id, day)]
      ..sentRequests = [...mineTo(bruno.id, day)];
    final request = ValueNotifier<String?>(PendingPreviewRules.fromSent);
    await tester.pumpWidget(
        calendar(ds, actions: _Sent().actions, previewRequest: request));
    await tester.pumpAndSettle();
    final title = tester
        .widget<Text>(find.byKey(CalendarScreen.monthTitleKey))
        .data!;
    expect(title, startsWith(l.format(KApp.previewTitle, [''])),
        reason: 'the preview is on');
    expect(find.text(l.format(KApp.pendingSummarySendTo, ['Bruno'])),
        findsNothing);
    expect(find.byKey(CalendarScreen.summaryEntryKey), findsOneWidget,
        reason: 'third round (owner): the icon covers nothing in the preview');
  });

  testWidgets('U-73: a browser that refuses the file shares the text alone '
      'and says so', (tester) async {
    final day = futureDay;
    if (day == null) return;
    final shared = <(String, Uint8List?)>[];
    final actions = PendingSummaryActions(
      share: (text, {image}) async {
        if (image != null) throw UnsupportedError('no file sharing');
        shared.add((text, image));
      },
      whatsApp: (uri) async {},
      copy: (text) async {},
    );
    final ds = FakeCustodyDataSource(
        members: [ana, bruno], days: monthForBruno())
      ..sentRequests = [...mineTo(bruno.id, day)];
    await tester.pumpWidget(notif(ds, actions: actions));
    await tester.pumpAndSettle();
    await openSent(tester);
    await tester.tap(find.byKey(NotificationsScreen.summaryEntryKey(bruno.id)));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(_inSheet(l[KApp.shareWithImage]));
      for (var i = 0; i < 50 && shared.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pump();
    expect(shared, hasLength(1));
    expect(shared.single.$2, isNull);
    expect(find.text(l[KApp.shareImageDropped]), findsOneWidget);
  });
}
