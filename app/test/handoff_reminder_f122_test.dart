// F-122 — the handoff reminder on the app's side: OFF until chosen (owner,
// 16/12/2026), offered where the phone can already ring — right after *Ativar
// notificações* and as the last strip under the Hoje card — and kept as a
// setting on the profile and in the push sheet. One moment per person.
import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/screens/profile_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/handoff_offer_prefs.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/services/push_messaging.dart';
import 'package:entrelares_app/services/push_service.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource, row, today;
import 'profile_test.dart' as prof;
import 'push_service_test.dart' show FakeMessaging;

final _pt = Localization(AppLanguage.ptBr);

// The reader is the FIRST member; not an admin, so U-55's strip stays out.
const _bruno = Member(
    id: 2, fullName: 'Bruno Lima', colorSlot: 2, userId: 'u2', familyId: 7);
const _ana = Member(
    id: 1,
    fullName: 'Ana Souza',
    colorSlot: 1,
    userId: 'u1',
    isAdmin: true,
    familyId: 7);
const _viewer = Member(
    id: 3,
    fullName: 'Vera Dias',
    colorSlot: 0,
    userId: 'u3',
    familyId: 7,
    membershipType: 'viewer');

/// A contiguous plan from yesterday on, the carer changing every [every] days.
List<CareSchedule> _plan({int every = 7}) {
  final t = dateOnly(today);
  return [
    for (var i = -1; i <= 91; i++)
      row(1000 + i, DateTime(t.year, t.month, t.day + i),
          (i ~/ every).isEven ? 1 : 2,
          handoffTime: '18:00:00'),
  ];
}

class _MemoryPrefs implements HandoffOfferPrefs {
  InstallHintDismissals kept = InstallHintDismissals.none;
  @override
  InstallHintDismissals read() => kept;
  @override
  Future<void> dismiss(DateTime now) async => kept = kept.next(now);
}

FakeCustodyDataSource _source(
        {List<Member> members = const [_bruno, _ana],
        List<CareSchedule>? days}) =>
    FakeCustodyDataSource(members: members, days: days ?? _plan());

Future<PushService> _push(
    FakeCustodyDataSource ds, PushPermission permission) async {
  final push = PushService(ds, messaging: FakeMessaging(current: permission));
  await push.start(2);
  return push;
}

Widget _host(Widget home) => AppL10n(
      l: _pt,
      setLanguage: (_) async {},
      child: MaterialApp(home: home),
    );

Future<void> _pumpCalendar(WidgetTester tester, FakeCustodyDataSource ds,
    {PushPermission permission = PushPermission.granted,
    HandoffOfferPrefs? prefs}) async {
  final push = await _push(ds, permission);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(_host(CalendarScreen(
      dataSource: ds,
      adminMode: AdminMode(),
      push: push,
      handoffOfferPrefs: prefs)));
  await tester.pumpAndSettle();
}

final _strip = find.byKey(CalendarScreen.handoffOfferKey);
Finder _option(String wire) => find.byKey(Key('handoff-reminder-$wire'));

void main() {
  group('the strip under the Hoje card', () {
    testWidgets('offers, opens on the eve, and a choice turns it on',
        (tester) async {
      final ds = _source();
      await _pumpCalendar(tester, ds);
      expect(_strip, findsOneWidget);

      await tester.tap(find.text(_pt[KApp.handoffReminderStripAction]));
      await tester.pumpAndSettle();
      expect(_option('off'), findsNothing,
          reason: 'an offer: off is what the reader already has');
      expect(find.text('Na véspera, às 19:00'), findsOneWidget);
      expect(find.text('No dia, às 08:00'), findsOneWidget);
      expect(find.text('1 hora antes'), findsOneWidget);
      expect(find.text('3 horas antes'), findsOneWidget);

      await tester.tap(find.text(_pt[KApp.handoffReminderTurnOn]));
      await tester.pumpAndSettle();
      expect(ds.handoffWrites, [HandoffMoment.eve]);
      expect(_strip, findsNothing);
      expect(find.text(_pt[KApp.handoffReminderOnDone]), findsOneWidget);
    });

    testWidgets('"Agora não" in the sheet is the ✕: quiet, then back (U-54)',
        (tester) async {
      final prefs = _MemoryPrefs();
      final ds = _source();
      await _pumpCalendar(tester, ds, prefs: prefs);
      await tester.tap(find.text(_pt[KApp.handoffReminderStripAction]));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_pt[KApp.handoffReminderLater]));
      await tester.pumpAndSettle();
      expect(ds.handoffWrites, isEmpty);
      expect(_strip, findsNothing);
      expect(prefs.kept.count, 1);

      await _pumpCalendar(tester, ds, prefs: prefs);
      expect(_strip, findsNothing);

      prefs.kept = InstallHintDismissals(
          count: 1,
          last: DateTime.now()
              .subtract(InstallHintRules.snooze + const Duration(hours: 1)));
      await _pumpCalendar(tester, ds, prefs: prefs);
      expect(_strip, findsOneWidget);
    });

    testWidgets('never without push on this phone, with the reminder on, for '
        'a viewer, or with no handoff ahead', (tester) async {
      await _pumpCalendar(tester, _source(),
          permission: PushPermission.notAsked);
      expect(_strip, findsNothing);

      await _pumpCalendar(
          tester, _source()..handoffMoment = HandoffMoment.morning);
      expect(_strip, findsNothing);

      await _pumpCalendar(
          tester, _source(members: const [_viewer, _ana, _bruno]));
      expect(_strip, findsNothing);

      await _pumpCalendar(tester, _source(days: _plan(every: 1000)));
      expect(_strip, findsNothing);
    });
  });

  group('Notificações', () {
    Future<void> pump(WidgetTester tester, FakeCustodyDataSource ds,
        PushService push, {HandoffOfferPrefs? prefs}) async {
      await tester.pumpWidget(_host(NotificationsScreen(
          dataSource: ds,
          badge: NotificationBadge(ds),
          push: push,
          handoffOfferPrefs: prefs)));
      await tester.pumpAndSettle();
    }

    Future<void> enable(WidgetTester tester, FakeCustodyDataSource ds,
        {HandoffOfferPrefs? prefs}) async {
      final messaging = FakeMessaging(current: PushPermission.notAsked);
      final push = PushService(ds, messaging: messaging);
      await push.start(2);
      await pump(tester, ds, push, prefs: prefs);
      messaging.current = PushPermission.granted;
      await tester.tap(find.widgetWithText(FilledButton, _pt[KApp.pushEnable]));
      await tester.pumpAndSettle();
    }

    testWidgets('turning push on offers the reminder; a choice is saved',
        (tester) async {
      final ds = _source();
      await enable(tester, ds);
      expect(find.text(_pt[KApp.handoffReminderIntro]), findsOneWidget);
      await tester.tap(_option('h2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_pt[KApp.handoffReminderTurnOn]));
      await tester.pumpAndSettle();
      expect(ds.handoffWrites, [HandoffMoment.twoHours]);
    });

    testWidgets('declining is remembered for the strip', (tester) async {
      final prefs = _MemoryPrefs();
      await enable(tester, _source(), prefs: prefs);
      await tester.tap(find.text(_pt[KApp.handoffReminderLater]));
      await tester.pumpAndSettle();
      expect(prefs.kept.count, 1);
    });

    testWidgets('no plan, no offer', (tester) async {
      await enable(tester, _source(days: const []));
      expect(find.text(_pt[KApp.handoffReminderIntro]), findsNothing);
    });

    testWidgets('the push sheet opens it as a setting, "Desligado" included',
        (tester) async {
      final ds = _source()..handoffMoment = HandoffMoment.eve;
      await pump(tester, ds, await _push(ds, PushPermission.granted));
      await tester.tap(find.byKey(NotificationsScreen.pushStatusKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(NotificationsScreen.pushHandoffKey));
      await tester.pumpAndSettle();
      await tester.tap(_option('off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_pt[K.commonSave]));
      await tester.pumpAndSettle();
      expect(ds.handoffWrites, [null]);
      expect(find.text(_pt[KApp.handoffReminderOffDone]), findsOneWidget);
    });
  });

  // The shell keeps both tabs alive, so the calendar heard "push is on" and
  // read "no reminder" BEFORE the reader answered on Notificações.
  group('answered on Notificações, the calendar behind it', () {
    Future<void> pumpBoth(WidgetTester tester, FakeCustodyDataSource ds,
        HandoffOfferPrefs prefs) async {
      final messaging = FakeMessaging(current: PushPermission.notAsked);
      final push = PushService(ds, messaging: messaging);
      await push.start(2);
      await tester.pumpWidget(_host(IndexedStack(index: 1, children: [
        CalendarScreen(
            dataSource: ds,
            adminMode: AdminMode(),
            push: push,
            handoffOfferPrefs: prefs),
        NotificationsScreen(
            dataSource: ds,
            badge: NotificationBadge(ds),
            push: push,
            handoffOfferPrefs: prefs),
      ])));
      await tester.pumpAndSettle();
      messaging.current = PushPermission.granted;
      await tester.tap(find.widgetWithText(FilledButton, _pt[KApp.pushEnable]));
      await tester.pumpAndSettle();
      expect(find.byKey(CalendarScreen.handoffOfferKey, skipOffstage: false),
          findsOneWidget,
          reason: 'the state this test exists for');
    }

    for (final answer in [KApp.handoffReminderTurnOn, KApp.handoffReminderLater]) {
      testWidgets('stops offering after $answer', (tester) async {
        await pumpBoth(tester, _source(), _MemoryPrefs());
        await tester.tap(find.text(_pt[answer]));
        await tester.pumpAndSettle();
        expect(find.byKey(CalendarScreen.handoffOfferKey, skipOffstage: false),
            findsNothing);
      });
    }
  });

  group('the profile', () {
    final card = find.byKey(ProfileScreen.handoffReminderKey);

    testWidgets('says how it is left, and changes it in place',
        (tester) async {
      final ds = prof.source();
      await prof.pumpProfile(tester, ds);
      expect(find.descendant(of: card, matching: find.text('Desligado')),
          findsOneWidget);

      await tester.tap(card);
      await tester.pumpAndSettle();
      await tester.tap(_option('morning'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_pt[K.commonSave]));
      await tester.pumpAndSettle();
      expect(ds.handoffWrites, [HandoffMoment.morning]);
      expect(
          find.descendant(of: card, matching: find.text('No dia, às 08:00')),
          findsOneWidget);
    });

    testWidgets('a failed save stays in the sheet, with the reason',
        (tester) async {
      final ds = prof.source()..throwOnHandoffWrite = Exception('boom');
      await prof.pumpProfile(tester, ds);
      await tester.tap(card);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_pt[K.commonSave]));
      await tester.pumpAndSettle();
      expect(find.text(_pt[K.errSaveFailed]), findsOneWidget);
      expect(_option('eve'), findsOneWidget);
    });

    testWidgets('a viewer has no such card, nor anybody else\'s profile',
        (tester) async {
      await prof.pumpProfile(
          tester, prof.source(members: const [_viewer, _ana]));
      expect(card, findsNothing);
      await prof.pumpProfile(
          tester, prof.source(members: const [_ana, _bruno]),
          profileId: 2);
      expect(card, findsNothing);
    });
  });
}
