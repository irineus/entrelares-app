// F-134 — "O que toca no celular": one switch per category and the quiet hours,
// on by default from 22:00 to 07:00 (owner, 17/12/2026). Every change saves on
// the spot; the list in the app is never filtered by any of it.
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/screens/profile_screen.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/services/push_messaging.dart';
import 'package:entrelares_app/services/push_service.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/chat_view.dart';
import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource;
import 'profile_test.dart' as prof;
import 'push_service_test.dart' show FakeMessaging;

final _pt = Localization(AppLanguage.ptBr);

const _viewer = Member(
    id: 1,
    fullName: 'Vera Dias',
    colorSlot: 0,
    userId: 'u1',
    familyId: 7,
    membershipType: 'viewer');

const _allModules = {
  'feature.child_agenda': 'true',
  'feature.expenses': 'true',
  'feature.chat': 'true',
};

Finder _pref(String key) => find.byKey(Key('push-pref-$key'));

bool _isOn(WidgetTester tester, String key) =>
    tester.widget<SwitchListTile>(_pref(key)).value;

Future<void> _open(WidgetTester tester, FakeCustodyDataSource ds) async {
  await prof.pumpProfile(tester, ds);
  await tester.tap(find.byKey(ProfileScreen.pushPrefsKey));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// The test host's picker is the 12-hour one.
Future<void> _pickHour(
    WidgetTester tester, String field, String hour, String half) async {
  await tester.ensureVisible(_pref('quiet-$field'));
  await tester.pumpAndSettle();
  await _tap(tester, _pref('quiet-$field'));
  await _tap(tester, find.byIcon(Icons.keyboard_outlined));
  final inputs = find.descendant(
      of: find.byType(TimePickerDialog), matching: find.byType(TextFormField));
  await tester.enterText(inputs.first, hour);
  await tester.enterText(inputs.last, '00');
  await _tap(tester, find.text(half));
  await _tap(tester, find.text('OK'));
}

void main() {
  group('the sheet', () {
    testWidgets('a switch saves at once, and only its own category',
        (tester) async {
      final ds = prof.source();
      await _open(tester, ds);
      expect(_isOn(tester, 'notices'), isTrue);
      await _tap(tester, _pref('notices'));
      expect(ds.pushPrefWrites, ['notices:false']);
      expect(_isOn(tester, 'notices'), isFalse);
      expect(_isOn(tester, 'family'), isTrue);
      await _tap(tester, _pref('notices'));
      expect(ds.pushPrefWrites.last, 'notices:true');
    });

    testWidgets('turning the swaps off says what still happens',
        (tester) async {
      await _open(tester, prof.source());
      expect(find.text(_pt[KApp.pushPrefsSwapsOff]), findsNothing);
      await _tap(tester, _pref('swaps'));
      expect(find.text(_pt[KApp.pushPrefsSwapsOff]), findsOneWidget);
    });

    testWidgets('a refused change goes back and says why', (tester) async {
      final ds = prof.source()..throwOnPushPrefsWrite = Exception('boom');
      await _open(tester, ds);
      await _tap(tester, _pref('swaps'));
      expect(_isOn(tester, 'swaps'), isTrue);
      expect(find.text(_pt[K.errSaveFailed]), findsOneWidget);
    });

    testWidgets('a module the family does not have is not offered',
        (tester) async {
      await _open(tester, prof.source());
      for (final key in ['agenda', 'expenses', 'chat']) {
        expect(_pref(key), findsNothing, reason: key);
      }
      await tester.pumpWidget(const SizedBox());
      await _open(tester, prof.source()..publicSettings = _allModules);
      for (final key in ['agenda', 'expenses', 'chat']) {
        expect(_pref(key), findsOneWidget, reason: key);
      }
    });

    testWidgets('a viewer chooses among what reaches a viewer',
        (tester) async {
      await _open(
          tester,
          prof.source(members: const [_viewer, prof.otherMember])
            ..publicSettings = _allModules);
      for (final key in ['swaps', 'handoff', 'expenses']) {
        expect(_pref(key), findsNothing, reason: key);
      }
      for (final key in ['notices', 'agenda', 'chat', 'family', 'quiet']) {
        expect(_pref(key), findsOneWidget, reason: key);
      }
    });

    testWidgets('the handoff row opens its own sheet, and keeps the answer',
        (tester) async {
      final ds = prof.source();
      await _open(tester, ds);
      await _tap(tester, _pref('handoff'));
      await _tap(tester, find.byKey(const Key('handoff-reminder-morning')));
      await _tap(tester, find.text(_pt[K.commonSave]));
      expect(ds.handoffWrites, [HandoffMoment.morning]);
      expect(
          find.descendant(
              of: _pref('handoff'), matching: find.text('No dia, às 08:00')),
          findsOneWidget);
    });

    testWidgets('preferences that cannot be read open no sheet',
        (tester) async {
      final ds = prof.source();
      await prof.pumpProfile(tester, ds);
      ds.throwOnPushPrefsRead = Exception('offline');
      await _tap(tester, find.byKey(ProfileScreen.pushPrefsKey));
      expect(find.text(_pt[KApp.pushPrefsErrLoad]), findsOneWidget);
      expect(_pref('quiet'), findsNothing);
    });
  });

  group('the quiet hours', () {
    testWidgets('on by default; the profile says the hours and follows them',
        (tester) async {
      final ds = prof.source();
      await _open(tester, ds);
      expect(_isOn(tester, 'quiet'), isTrue);
      await _pickHour(tester, 'from', '9', 'PM');
      expect(ds.pushPrefWrites, ['quiet:true 21:00-07:00']);

      await _tap(tester, _pref('quiet'));
      expect(ds.pushPrefWrites.last, 'quiet:false 21:00-07:00',
          reason: 'off keeps the hours for the day it comes back');
      expect(_pref('quiet-from'), findsNothing);

      await _tap(tester, _pref('quiet'));
      await _tap(tester, find.byKey(const Key('sheet-close')));
      expect(
          find.descendant(
              of: find.byKey(ProfileScreen.pushPrefsKey),
              matching: find.text('Silêncio das 21:00 às 07:00')),
          findsOneWidget);
    });

    testWidgets('a start equal to the end is not sent', (tester) async {
      final ds = prof.source();
      await _open(tester, ds);
      await _pickHour(tester, 'from', '7', 'AM');
      expect(ds.pushPrefWrites, isEmpty);
      expect(find.text(_pt[KApp.pushPrefsQuietSame]), findsOneWidget);
    });
  });

  group('where it is found', () {
    testWidgets('a viewer has the card, without the handoff', (tester) async {
      await prof.pumpProfile(tester,
          prof.source(members: const [_viewer, prof.otherMember]));
      expect(find.byKey(ProfileScreen.pushPrefsKey), findsOneWidget);
      expect(find.byKey(ProfileScreen.handoffReminderKey), findsNothing);
    });

    testWidgets('the push sheet on Notificações leads to it', (tester) async {
      final ds = prof.source();
      final push = PushService(ds,
          messaging: FakeMessaging(current: PushPermission.granted));
      await push.start(1);
      await tester.pumpWidget(AppL10n(
        l: _pt,
        setLanguage: (_) async {},
        child: MaterialApp(
            home: NotificationsScreen(
                dataSource: ds, badge: NotificationBadge(ds), push: push)),
      ));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(NotificationsScreen.pushStatusKey));
      await _tap(tester, find.byKey(NotificationsScreen.pushPrefsKey));
      expect(_pref('quiet'), findsOneWidget);
    });

    testWidgets('the Conversa behind the sheet follows its switch',
        (tester) async {
      final ds = prof.source()..publicSettings = _allModules;
      final push = PushService(ds,
          messaging: FakeMessaging(current: PushPermission.granted));
      await push.start(1);
      await tester.pumpWidget(AppL10n(
        l: _pt,
        setLanguage: (_) async {},
        child: MaterialApp(
            home: IndexedStack(index: 1, children: [
          Scaffold(body: ChatView(dataSource: ds, now: DateTime.now)),
          NotificationsScreen(
              dataSource: ds, badge: NotificationBadge(ds), push: push),
        ])),
      ));
      await tester.pumpAndSettle();
      final bell =
          find.byKey(const ValueKey('chat-mute'), skipOffstage: false);
      expect(tester.widget<IconButton>(bell).tooltip, _pt[KApp.chatMute]);

      await _tap(tester, find.byKey(NotificationsScreen.pushStatusKey));
      await _tap(tester, find.byKey(NotificationsScreen.pushPrefsKey));
      await _tap(tester, _pref('chat'));
      expect(ds.chatPushMuted, isTrue);
      expect(tester.widget<IconButton>(bell).tooltip, _pt[KApp.chatUnmute]);
    });
  });
}
