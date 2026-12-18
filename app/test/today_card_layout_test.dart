// The Hoje card's responsible band on a phone (owner's QA, 18/12/2026).
//
// On a 360 dp phone the band had grown to four lines: the role, "Trocado"
// and the handoff time each wrapped onto a line of their own, because a wide
// one-line "Próxima entrega" box left the column beside it ~105 dp. The fix
// draws the avatar column as a day cell does — the swap mark on the avatar,
// today's time under it — and stacks the handoff box label / date /
// countdown, so the band is three lines on both sides of the name.
//
// The role is the family's label and has its line to itself. The COMMON ones
// — the catalogue's parents, grandparents, step-parents and godparents, in
// both languages — must arrive whole; anything longer (a typed label, an
// emoji prefix) ellipsizes and never pushes the band to a fourth line. With
// the time as a second pill on that line, "Madrasta" and "Grandmother" were
// cut at 360 dp — measured, which is why the time moved. Measured with the
// real Inter, as the app draws it: the test font's square glyphs would make
// every label three times too wide.
import 'dart:io';
import 'dart:typed_data';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:entrelares_app/theme/app_theme.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/today_card.dart';

Future<void> _loadInter() async {
  Future<ByteData> bytes(String file) async => ByteData.sublistView(
      Uint8List.fromList(await File('assets/fonts/$file').readAsBytes()));
  final inter = FontLoader('Inter');
  for (final f in [
    'Inter-Regular.ttf',
    'Inter-Medium.ttf',
    'Inter-SemiBold.ttf',
    'Inter-Bold.ttf',
  ]) {
    inter.addFont(bytes(f));
  }
  await inter.load();
}

const _ana = MemberView(id: 1, fullName: 'Ana Souza', colorSlot: 1);
const _bruno =
    MemberView(id: 2, fullName: 'Bruno Lima de Albuquerque', colorSlot: 2);

/// The catalogue roles a family most often uses, by their keys.
const _commonRoles = [
  'father',
  'mother',
  'grandfather',
  'grandmother',
  'stepfather',
  'stepmother',
  'godfather',
  'godmother',
];

Future<void> _pump(
  WidgetTester tester, {
  required AppLanguage language,
  required String role,
  double width = 360,
  double textScale = 1.0,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 640));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(AppL10n(
    l: Localization(language),
    setLanguage: (_) async {},
    child: MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
            size: Size(width, 640),
            textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: TodayCard(
            glance: todayGlance(
              userProfileId: 1,
              scheduledParentId: 1,
              actualParentId: 2,
              handoffTime: '18:00:00',
              members: const [_ana, _bruno],
            ),
            userFullName: 'Ana Souza',
            responsibleRole: role,
            today: DateTime(2026, 12, 18),
            nextHandoffDate: DateTime(2026, 12, 20),
            viewingCurrentMonth: true,
            showInviteNudge: false,
            onGoToToday: () {},
            onInvite: () {},
          ),
        ),
      ),
    ),
  ));
}

/// Whether the role pill's text got its natural width (not ellipsized).
bool _roleWhole(WidgetTester tester, String role) {
  final text = find.descendant(
      of: find.byKey(TodayCard.roleKey), matching: find.text(role));
  final style = tester.widget<Text>(text).style;
  final painter = TextPainter(
      text: TextSpan(text: role, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(tester.element(text)))
    ..layout();
  return tester.getSize(text).width >= painter.width - 0.5;
}

/// The band's shape: label over name over the role; the avatar with today's
/// time under it, centred on it; the handoff box stacked, beside the column.
void _expectShape(WidgetTester tester, Localization l) {
  final label = tester.getRect(find.text(l[K.cardResponsibleToday]));
  final name = tester.getRect(find.text(_bruno.fullName));
  final role = tester.getRect(find.byKey(TodayCard.roleKey));
  expect(name.top, greaterThanOrEqualTo(label.bottom - 0.5));
  expect(role.top, greaterThanOrEqualTo(name.bottom - 0.5),
      reason: 'label, name, role: three lines');

  final avatar = tester.getRect(find.byType(CircleAvatar));
  final time = tester.getRect(find.byKey(TodayCard.timeKey));
  expect(time.top, greaterThanOrEqualTo(avatar.bottom - 0.5),
      reason: 'the time sits under the avatar, as in a day cell');
  expect(time.center.dx, closeTo(avatar.center.dx, 0.5));
  expect(time.right, lessThanOrEqualTo(label.left),
      reason: 'and never runs into the column');
  expect(find.text(l.formatTimeString('18:00:00')), findsOneWidget);
  expect(find.byKey(TodayCard.swappedKey), findsOneWidget);

  final date = tester.getRect(find.byKey(TodayCard.handoffDateKey));
  final countdown = tester.getRect(find.byKey(TodayCard.handoffCountdownKey));
  expect(countdown.top, greaterThanOrEqualTo(date.bottom - 0.5),
      reason: 'date and countdown are stacked');
  expect(name.right, lessThanOrEqualTo(date.left),
      reason: 'the box sits beside the column');
  // Three lines against three: the box is no taller than the column.
  expect(countdown.bottom, lessThanOrEqualTo(role.bottom + 4));
}

void main() {
  setUpAll(_loadInter);

  for (final language in AppLanguage.values) {
    final l = Localization(language);
    for (final key in _commonRoles) {
      final role = RoleCatalog.translate(key, language);
      testWidgets('${language.name}, 360 dp: "$role" arrives whole, '
          'three lines', (tester) async {
        await _pump(tester, language: language, role: role);
        expect(tester.takeException(), isNull);
        _expectShape(tester, l);
        expect(_roleWhole(tester, role), isTrue,
            reason: '"$role" is a common role: it must not be cut');
      });
    }

    testWidgets('${language.name}, 360 dp: a long typed role ellipsizes, '
        'never a fourth line', (tester) async {
      const role = '👵 Madrinha e cuidadora principal';
      await _pump(tester, language: language, role: role);
      expect(tester.takeException(), isNull);
      _expectShape(tester, l);
      expect(_roleWhole(tester, role), isFalse);
    });

    testWidgets('${language.name}, 360 dp at 1.3×: no overflow with the '
        'longest common role', (tester) async {
      await _pump(tester,
          language: language,
          role: RoleCatalog.translate('grandmother', language),
          textScale: 1.3);
      expect(tester.takeException(), isNull);
    });
  }
}

