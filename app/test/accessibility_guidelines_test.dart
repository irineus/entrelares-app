// U-32 — the accessibility that can be MEASURED without a device.
//
// U-11 gave the Blazor client its ARIA pass; the Flutter app never had one,
// and the coverage it did have was whatever each item happened to need. The
// TalkBack pass on a real phone is the owner's (the card's first deliverable
// and the U-32 protocol page); this file is the half a widget test can hold,
// so the next screen cannot silently ship an unnamed button or a 3:1 label.
//
// Three gates, each with the reason its shape is what it is:
//
// 1. TAP TARGETS — our own walk over the semantics tree (the SDK's
//    `androidTapTargetGuideline` cannot take an exception). Material's 48 dp
//    everywhere, with two measured exceptions: inside the month grid the
//    floor is WCAG 2.5.5's 44 dp, because U-28 decided the whole month is on
//    screen at once and that fixes the cell at (360 − 16 − 6·3)/7 = 45.7 dp
//    on a 360 dp phone (44.3 on a 344 dp one; the 3 dp gutter takes the
//    centre-to-centre distance to 48.7); and the Google button is the
//    vendor's own 40 dp at full width (U-45). Both are listed by rect, never
//    by label, so a third small target near them still fails.
// 2. LABELLED TARGETS — the SDK's guideline as is: a tappable node with no
//    label and no tooltip is what TalkBack reads as "button". The first run
//    (17/09/2026) found two: the ✓/✕ of the family rename row.
// 3. CONTRAST — read from the TOKENS, not sampled from pixels. The SDK's
//    `textContrastGuideline` clusters the pixels under a text node's rect,
//    and on 12–14 px anti-aliased text, on a chip whose rect includes its
//    own tint, or on an emoji the test host cannot draw, it measured 2.60 for
//    a pair whose tokens sit at 4.83, 1.00 for every emoji cell and 1.11 for
//    a segmented button — noise that would be silenced with exceptions until
//    it caught nothing. The tokens are exact: every pair a screen writes text
//    with (`text`/`textMuted` on both surfaces, `onSolid`/`solid` and
//    `onContainer`/`container` of every tone, slot and the swap) clears AA
//    (4.5:1) in BOTH themes, and a `solid` used as an icon clears 1.4.11's
//    3:1 on both surfaces. The first run found three light pairs under AA
//    (slot 0 at 2.54 and 4.39, slot 4 at 3.56, success at 3.30); the tokens
//    moved, the screens did not.
//
// 4. WHAT THE DEVICE HEARD — the owner's TalkBack pass (18/09/2026, the
//    other half of U-32) found three things no guideline measures, pinned
//    here so they stay fixed: an avatar's initial read before the name ("I,
//    Irineu…"), the bell badge read as a bare "2" before "Notificações", and an
//    audit diff whose struck (removed) value was read as if current — the
//    strikethrough and the red/green were the only vector.
//
// Every screen is pumped on a 360×740 phone with the real Inter, in light and
// dark, from the fixtures the screen's own suite uses — so a scene here is the
// screen as shipped, not a mock of it. Sheets are opened the way a finger
// opens them. What the file does NOT check, on purpose: reading order,
// live-region timing and what a hint sounds like — only a screen reader on a
// device can, which is the other half of U-32.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/widgets/today_card.dart';
import 'package:entrelares_app/services/custody_data_source.dart';
import 'package:entrelares_app/services/onboarding_service.dart';
import 'package:entrelares_db_contracts/models/day_account.dart';
import 'package:entrelares_db_contracts/models/day_account_reply.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/history_search_hit.dart';
import 'package:entrelares_app/screens/custom_roles_screen.dart';
import 'package:entrelares_app/screens/day_sheet.dart';
import 'package:entrelares_app/screens/family_plan_screen.dart';
import 'package:entrelares_app/screens/family_screen.dart';
import 'package:entrelares_app/screens/help_screen.dart';
import 'package:entrelares_app/screens/home_shell.dart';
import 'package:entrelares_app/screens/login_screen.dart';
import 'package:entrelares_app/screens/notifications_screen.dart';
import 'package:entrelares_app/screens/profile_screen.dart';
import 'package:entrelares_app/screens/push_prefs_sheet.dart';
import 'package:entrelares_app/screens/register_screen.dart';
import 'package:entrelares_app/screens/reports_audit_tab.dart';
import 'package:entrelares_app/screens/reports_pdf_tab.dart';
import 'package:entrelares_app/screens/reports_screen.dart';
import 'package:entrelares_app/services/account_identity.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/appearance.dart';
import 'package:entrelares_app/services/notification_badge.dart';
import 'package:entrelares_app/services/push_messaging.dart';
import 'package:entrelares_app/services/push_service.dart';
import 'package:entrelares_app/services/sudo_service.dart';
import 'package:entrelares_app/services/support_service.dart';
import 'package:entrelares_app/theme/app_theme.dart';
import 'package:entrelares_app/theme/tokens.dart';
import 'package:entrelares_app/widgets/account_button.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/chat_view.dart';
import 'package:entrelares_app/widgets/ui/ui.dart';
import 'package:entrelares_app/widgets/consent_row.dart';
import 'package:entrelares_app/widgets/google_sign_in_button.dart';
import 'package:entrelares_app/widgets/invite_preview_view.dart';
import 'package:entrelares_db_contracts/models/invite_info.dart';
import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_app/widgets/invite_help_sheet.dart';
import 'package:entrelares_app/widgets/pending_summary_launcher.dart';
import 'package:entrelares_app/widgets/pending_summary_sheet.dart';
import 'package:entrelares_app/widgets/approve_all_sheet.dart';
import 'package:entrelares_app/widgets/premium_mark.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_app/widgets/person_chip.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agenda_validation_test.dart' as agv;
import 'chat_f35_test.dart' as chat;
import 'calendar_slice_test.dart' as cal;
import 'custom_roles_test.dart' as roles;
import 'family_page_test.dart' as fam;
import 'frozen_day_test.dart' as frz;
import 'profile_test.dart' as prof;
import 'set_password_f66_test.dart' as setpw;
import 'push_service_test.dart' as psh;
import 'register_test.dart' as reg;
import 'invite_preview_u69_test.dart' as u69;
import 'reports_audit_test.dart' as audit;
import 'reports_summary_test.dart' as rep;

final pt = Localization(AppLanguage.ptBr);

// ───────────────────────────────────────────────────────── the host ──

/// The theme's family, so a target's width is the real one (the host's
/// fallback font draws every glyph as a square).
Future<void> _loadRealFonts() async {
  Future<ByteData> bytes(String file) async => ByteData.sublistView(
    Uint8List.fromList(await File('assets/fonts/$file').readAsBytes()),
  );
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

const _phone = Size(360, 740);

Future<void> _usePhone(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(_phone);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _host(Widget home, {required bool dark}) => AppL10n(
  l: pt,
  setLanguage: (_) async {},
  child: MaterialApp(
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: home,
  ),
);

typedef _Scene = Future<void> Function(WidgetTester tester, bool dark);

/// U-48 — the reader's font setting, as the card names it: 1.3× is the
/// "large" step of both platforms' accessibility settings.
const double _largeText = 1.3;

/// One scene, both themes, and a third pass in light at 1.3× (U-48): the
/// same measurements, plus whatever a screen throws when its layout does not
/// hold — a `RenderFlex overflowed` is a test failure, so "every screen
/// holds at 1.3× on 360 dp" is a fact this suite states, not a hope.
/// Semantics are on before the first frame.
void _scene(String name, _Scene body) {
  for (final (dark, scale) in [
    (false, 1.0),
    (true, 1.0),
    (false, _largeText),
  ]) {
    final variant = scale == 1.0 ? (dark ? 'dark' : 'light') : 'light, $scale×';
    testWidgets('$name ($variant)', (tester) async {
      await _usePhone(tester);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final handle = tester.ensureSemantics();
      await body(tester, dark);
      handle.dispose();
    });
  }
}

// ──────────────────────────────────────────────────────── the gates ──

const _material = Size(48, 48);
const _wcag = Size(44, 44);
const _google = Size(40, 40);

/// F-07 (owner, 29/09/2026): the legend and lane chips above the month are
/// 40 dp to touch — the Google button's floor — so two rows of them do not
/// take the month grid's height.
const _personChip = Size(40, 40);

/// Where a smaller floor applies, as rects on the screen right now.
({List<Rect> grids, List<Rect> google, List<Rect> chips}) _exceptions(
        WidgetTester tester) => (
  grids: [
    for (final e in find.byType(GridView).evaluate())
      tester.getRect(find.byWidget(e.widget)),
  ],
  google: [
    for (final e in find.byType(GoogleSignInButton).evaluate())
      tester.getRect(find.byWidget(e.widget)),
  ],
  chips: [
    for (final e in find.byType(PersonChip).evaluate())
      tester.getRect(find.byWidget(e.widget)),
  ],
);

/// The SDK's `MinimumTapTargetGuideline` walk, with the two floors above.
Future<void> _expectTapTargets(WidgetTester tester, String where) async {
  final ex = _exceptions(tester);
  final offenders = <String>[];
  final view = tester.view;
  final viewRect = Offset.zero & view.physicalSize;

  bool atBoundary(Rect child, Rect parent) =>
      !(child.left - parent.left > 0.001 &&
          parent.right - child.right > 0.001 &&
          child.top - parent.top > 0.001 &&
          parent.bottom - child.bottom > 0.001);

  void visit(SemanticsNode node) {
    node.visitChildren((child) {
      visit(child);
      return true;
    });
    if (node.isMergedIntoParent) return;
    final data = node.getSemanticsData();
    if ((!data.hasAction(ui.SemanticsAction.tap) &&
            !data.hasAction(ui.SemanticsAction.longPress)) ||
        data.flagsCollection.isHidden ||
        data.flagsCollection.isLink) {
      return;
    }
    var bounds = node.rect;
    for (SemanticsNode? cur = node; cur != null; cur = cur.parent) {
      final t = cur.transform;
      if (t != null) bounds = MatrixUtils.transformRect(t, bounds);
      if (cur.flagsCollection.hasImplicitScrolling &&
          atBoundary(bounds, cur.rect)) {
        return;
      }
    }
    if (atBoundary(bounds, viewRect)) return;
    final size = bounds.size / view.devicePixelRatio;

    final floor = ex.grids.any((g) => g.contains(bounds.center))
        ? _wcag
        : ex.google.any((g) => g.contains(bounds.center))
        ? _google
        : ex.chips.any((g) => g.contains(bounds.center))
        ? _personChip
        : _material;
    if (size.width < floor.width - 1e-10 ||
        size.height < floor.height - 1e-10) {
      final what = data.label.isNotEmpty ? data.label : data.tooltip;
      offenders.add(
        '"$what" at $bounds is ${size.width.toStringAsFixed(1)}×'
        '${size.height.toStringAsFixed(1)} (floor ${floor.width.toInt()})',
      );
    }
  }

  for (final rv in tester.binding.renderViews) {
    visit(rv.owner!.semanticsOwner!.rootSemanticsNode!);
  }
  expect(
    offenders,
    isEmpty,
    reason:
        '[$where] a target under its floor: a thumb misses it and a '
        'switch-access user cannot reach it. Material 48 dp; the month '
        'grid 44 dp (WCAG 2.5.5, U-28); the Google button 40 dp (U-45); '
        'the chips above the month 40 dp (F-07).',
  );
}

Future<void> _expectLabelled(WidgetTester tester, String where) async {
  final r = await labeledTapTargetGuideline.evaluate(tester);
  expect(
    r.passed,
    isTrue,
    reason:
        '[$where] a tappable node with no label and no tooltip is what '
        'TalkBack reads as "button":\n${r.reason}',
  );
}

/// U-64 — how many lines a paragraph was actually laid out on: the distinct
/// tops of its glyph boxes. The tap and label gates never saw "Recente / s"
/// — a word cut across two lines is still a labelled 48 dp target.
int _lines(RenderParagraph p) {
  final len = p.text.toPlainText().length;
  return p
      .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: len))
      .map((b) => b.top.round())
      .toSet()
      .length;
}

void _expectOneLine(WidgetTester tester, Finder text, String where) {
  for (final e in text.evaluate()) {
    final p = e.findRenderObject() is RenderParagraph
        ? e.findRenderObject()! as RenderParagraph
        : tester.renderObject<RenderParagraph>(find.descendant(
            of: find.byWidget(e.widget), matching: find.byType(RichText)));
    expect(_lines(p), 1,
        reason: '[$where] "${p.text.toPlainText()}" breaks across lines');
    expect(p.didExceedMaxLines, isFalse,
        reason: '[$where] "${p.text.toPlainText()}" is cut');
  }
}

Future<void> _measure(WidgetTester tester, String where) async {
  await _expectTapTargets(tester, where);
  await _expectLabelled(tester, where);
}

// ───────────────────────────────────────────────────────── contrast ──

double _channel(double v) =>
    v <= 0.03928 ? v / 12.92 : _pow((v + 0.055) / 1.055, 2.4);

double _pow(double base, double exp) {
  // WCAG's gamma, without dart:math in a test that otherwise needs none.
  var result = 1.0;
  var term = 1.0;
  final x = exp * _ln(base);
  for (var i = 1; i < 60; i++) {
    term *= x / i;
    result += term;
  }
  return result;
}

double _ln(double x) {
  final y = (x - 1) / (x + 1);
  var sum = 0.0;
  var power = y;
  for (var k = 0; k < 80; k++) {
    sum += power / (2 * k + 1);
    power *= y * y;
  }
  return 2 * sum;
}

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

/// WCAG 2.x contrast ratio, 1.0 (none) to 21.0 (black on white).
double contrastRatio(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Every pair a screen paints TEXT with, named as the code names it.
List<(String, Color, Color)> _textPairs(AppTokens t) => [
  ('text on surface', t.text, t.surface),
  ('text on surfaceAlt', t.text, t.surfaceAlt),
  ('textMuted on surface', t.textMuted, t.surface),
  ('textMuted on surfaceAlt', t.textMuted, t.surfaceAlt),
  ('white on dangerBar', Colors.white, t.dangerBar),
  ('white on dangerBarDeep', Colors.white, t.dangerBarDeep),
  // U-73: the month title says "Prévia · …" in the info tone.
  ('info solid on surface (preview title)', t.info.solid, t.surface),
  for (final (name, tone) in [
    ('accent', t.accent),
    ('neutral', t.neutral),
    ('success', t.success),
    ('warning', t.warning),
    ('danger', t.danger),
    ('info', t.info),
    for (var i = 0; i < t.slots.length; i++) ('slot $i', t.slots[i].tone),
  ]) ...[
    ('$name onSolid on solid', tone.onSolid, tone.solid),
    ('$name onContainer on container', tone.onContainer, tone.container),
  ],
];

/// A tone's `solid` is also an ICON on the page (a check, a warning mark, the
/// Premium star): WCAG 1.4.11's 3:1 against both surfaces.
List<(String, Color, Color)> _iconPairs(AppTokens t) => [
  for (final (name, tone) in [
    ('accent', t.accent),
    ('success', t.success),
    ('warning', t.warning),
    ('danger', t.danger),
    ('info', t.info),
  ]) ...[
    ('$name solid on surface', tone.solid, t.surface),
    ('$name solid on surfaceAlt', tone.solid, t.surfaceAlt),
  ],
];

/// U-72: a swapped day's marks — the dashed border and the ⇄ icon — are
/// non-text UI marks (WCAG 1.4.11, 3:1) in [AppTokens.swapInk] of the carer's
/// tone: against the cell's fill AND the page behind the cell's edge, for
/// every slot; the icon also on its own disc (the card surface). The neutral
/// key's dashed outline is held against its own fill.
List<(String, Color, Color)> _swapMarkPairs(AppTokens t) => [
  for (var i = 0; i < t.slots.length; i++) ...[
    ('slot $i swap mark on cell', AppTokens.swapInk(t.slots[i].tone),
        t.slots[i].tone.container),
    ('slot $i swap mark on surface', AppTokens.swapInk(t.slots[i].tone),
        t.surface),
    ('slot $i swap icon on its disc', t.swapBadge(t.slots[i].tone).ink,
        t.swapBadge(t.slots[i].tone).fill),
    // The disc's ring is what lifts it off the cell (owner's preview,
    // 05/12/2026: in light the white disc on a pale cell read as nothing).
    ('slot $i swap disc ring on cell', t.swapBadge(t.slots[i].tone).ring,
        t.slots[i].tone.container),
  ],
  ('split cell swap border on surface', t.text, t.surface),
  for (var i = 0; i < t.slots.length; i++)
    ('split cell swap border on slot $i', t.text,
        t.slots[i].tone.container),
  ('swap key outline on its fill', AppTokens.swapInk(t.swapKey.tone),
      t.swapKey.tone.container),
];

List<String> _under(List<(String, Color, Color)> pairs, double floor) => [
  for (final (name, fg, bg) in pairs)
    if (contrastRatio(fg, bg) < floor)
      '$name: ${_hex(fg)} on ${_hex(bg)} = '
          '${contrastRatio(fg, bg).toStringAsFixed(2)}',
];

// ─────────────────────────────────────────────────────── fixtures ──

/// A month with the four things a cell can carry: today with a handoff time,
/// a swapped day, a frozen day (overdue, awaiting the reader) and the rest
/// unplanned.
/// The fixture's frozen day: early in the month, and never today nor the
/// planned neighbour. It used to be the 2nd outright, so on every 2nd of the
/// month TODAY was frozen and the today-cell assertion below read a frozen
/// label (02/10/2026).
int _frozenDay(int d, int other) =>
    [2, 3, 4].firstWhere((i) => i != d && i != other);

cal.FakeCustodyDataSource _calendarSource() {
  final d = cal.today.day;
  final other = d < 28 ? d + 1 : d - 1;
  return cal.FakeCustodyDataSource(
    members: [cal.ana, cal.bruno],
    days: [
      cal.row(1, cal.dayOfMonth(d), 1, handoffTime: '18:00'),
      cal.row(2, cal.dayOfMonth(other), 2, actual: 1),
    ],
  )..frozenRequests = [frz.swapReq(10, cal.dayOfMonth(_frozenDay(d, other)))];
}

Widget _calendar(cal.FakeCustodyDataSource ds, {required bool dark}) => _host(
  CalendarScreen(
      dataSource: ds,
      adminMode: AdminMode(),
      // F-07: the legend chips are targets in the app — measure them.
      onOpenMember: (_, _) {}),
  dark: dark,
);

void main() {
  setUpAll(_loadRealFonts);

  group('contrast, read from the tokens', () {
    for (final (name, t) in [
      ('light', AppTokens.light),
      ('dark', AppTokens.dark),
    ]) {
      test('$name: every text pair clears AA (4.5:1)', () {
        expect(
          _under(_textPairs(t), 4.5),
          isEmpty,
          reason:
              'a pair a screen writes text with is under WCAG AA — '
              'move the token, never the screen (U-27: colour lives in '
              'tokens.dart alone)',
        );
      });
      test('$name: U-72 swap marks clear 1.4.11 (3:1)', () {
        expect(
          _under(_swapMarkPairs(t), 3.0),
          isEmpty,
          reason: 'a swapped day is told by its dashed border and ⇄ icon '
              'alone now that the cell keeps the carer\'s colour',
        );
      });
      test('$name: every tone icon clears 1.4.11 (3:1) on both surfaces', () {
        expect(
          _under(_iconPairs(t), 3.0),
          isEmpty,
          reason: 'a tone used as an icon or mark is under 3:1',
        );
      });
    }

    test(
      'the ratio is WCAG\'s (black on white is 21, white on white is 1)',
      () {
        expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.01));
        expect(contrastRatio(Colors.white, Colors.white), closeTo(1, 0.001));
        // The pair U-26 measured by hand for the e-mail CTA: #4f46e5 under
        // white is 6.3:1.
        expect(
          contrastRatio(const Color(0xFF4F46E5), Colors.white),
          closeTo(6.3, 0.05),
        );
      },
    );
  });

  group('every screen, phone width, both themes', () {
    _scene('login', (tester, dark) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        _host(
          LoginScreen(
            onSignIn: (_, _) async {},
            onForgotPassword: () {},
            onSignUp: () {},
            prefs: prefs,
            googleEnabled: Future.value(true),
            onSignInWithGoogle: () async {},
            // F-68: the help link is on the first screen everybody meets.
            onHelp: () {},
            // F-116: the note of a login reached through `/pendentes` — the
            // tallest version of the screen, measured at 1.3× too.
            pendingLinkNote: true,
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'login');
      // The two legal links are the smallest targets on the first screen
      // every user meets: 18 dp tall before U-32.
      for (final key in [K.commonPrivacyPolicy, K.commonTermsOfUse]) {
        final link = find.widgetWithText(TextButton, pt[key]);
        expect(
          tester.getSize(link).height,
          greaterThanOrEqualTo(48),
          reason: '${pt[key]} must be a 48 dp target',
        );
      }
    });

    _scene('register', (tester, dark) async {
      await tester.pumpWidget(
        _host(
          RegisterScreen(
            dataSource: reg.source(),
            onSignIn: (_, _) async {},
            onBackToLogin: () {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'register step 1');
      // U-64: an empty "Continuar" names every empty field ON the field, all
      // at once — not one sentence under the button.
      await tester.ensureVisible(reg.continueButton(pt));
      await tester.tap(reg.continueButton(pt));
      await tester.pumpAndSettle();
      for (final key in [
        K.registerErrorNameRequired,
        K.registerErrorEmailRequired,
        K.registerErrorPasswordShort,
      ]) {
        expect(
            find.descendant(
                of: find.byType(TextField), matching: find.text(pt[key])),
            findsOneWidget,
            reason: '${pt[key]} belongs on its field');
        final error = tester.renderObject<RenderParagraph>(find.text(pt[key]));
        expect(error.didExceedMaxLines, isFalse,
            reason: '"${pt[key]}" is cut on its field');
      }
      await _measure(tester, 'register step 1, every field refused');
      await reg.goToFamilyStep(tester);
      await _measure(tester, 'register step 2');
      // U-64: the consent sentence is ONE paragraph with its two documents
      // as links inside — no 48 dp button padding a line in the middle of it.
      final consent = find.byType(ConsentRow);
      expect(
          find.descendant(of: consent, matching: find.byType(TextButton)),
          findsNothing);
      final sentence = tester.renderObject<RenderParagraph>(find.descendant(
          of: consent,
          matching: find.byWidgetPredicate((w) =>
              w is RichText &&
              w.text.toPlainText().contains(pt[K.commonTermsOfUse]))));
      expect(sentence.text.toPlainText(),
          contains(pt[K.commonPrivacyPolicy]));
      if (tester.platformDispatcher.textScaleFactor == 1.0) {
        expect(_lines(sentence), lessThanOrEqualTo(2),
            reason: 'the consent sentence fits two lines at 360 dp');
      }
      // The consent box names what it accepts, as one sentence.
      expect(
        find.bySemanticsLabel(
          RegExp(
            '^${pt[K.registerConsentAccept]} ${pt[K.commonPrivacyPolicy]} '
            '${pt[K.registerConsentAnd]} ${pt[K.commonTermsOfUse]}\$',
          ),
        ),
        findsOneWidget,
      );
    });

    // U-69: the invitation's warm page, before any field — names, the next
    // days in the family's colours, the lines, and the calm "Agora não".
    _scene('invitation preview', (tester, dark) async {
      final ds = reg.source()
        ..inviteInfo = const InviteInfo(
          familyName: 'Souza',
          inviterName: 'Ana Souza',
          invitedEmail: '',
          roleName: 'father',
          inviteeName: 'Bruno',
        )
        ..invitationPreview = u69.preview();
      await tester.pumpWidget(
        _host(
          RegisterScreen(
            dataSource: ds,
            inviteToken: '11111111-2222-3333-4444-555555555555',
            onSignIn: (_, _) async {},
            onBackToLogin: () {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'invitation preview');
      await tester.ensureVisible(find.byKey(InvitePreviewView.laterKey));
      await tester.tap(find.byKey(InvitePreviewView.laterKey));
      await tester.pumpAndSettle();
      await _measure(tester, 'invitation preview, not now');
    });

    // U-56: today opens straight in the editor, the summary's pills on top.
    // The summary alone is measured by the two past-day scenes below.
    _scene('calendar and the day sheet editor', (tester, dark) async {
      final ds = _calendarSource();
      await tester.pumpWidget(_calendar(ds, dark: dark));
      await tester.pumpAndSettle();
      await _measure(tester, 'calendar');
      await cal.openDay(tester, cal.today.day);
      expect(find.byKey(daySheetEditKey), findsNothing);
      await _measure(tester, 'day sheet editor');
    });

    // U-61: the founder's first run — the Hoje card pointing at the wizard,
    // the first-steps strip over the calendar and the checklist sheet, its
    // actions under the text and its two exits pinned (U-38's shape).
    _scene('first steps: plan nudge, launcher and checklist sheet',
        (tester, dark) async {
      final ds = cal.FakeCustodyDataSource(members: [cal.ana], days: []);
      await tester.pumpWidget(
        _host(
          CalendarScreen(
              dataSource: ds,
              adminMode: AdminMode(),
              onboarding: OnboardingService(ds),
              onOpenMember: (_, _) {}),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(TodayCard.planNudgeKey), findsOneWidget);
      await _measure(tester, 'calendar on the first run');
      await tester.tap(find.text(pt[K.onbChecklistTitle]));
      await tester.pumpAndSettle();
      expect(find.text(pt[K.onbChecklistReplayTour]), findsOneWidget);
      await _measure(tester, 'first steps sheet');
    });

    // Owner's validation, 25/09/2026: the agenda mark on the worst cells —
    // two-digit days, two-letter avatars, a handoff time, a frozen day, more
    // than one item — and the compact day sheet over them.
    _scene('calendar with agenda marks, worst cells', (tester, dark) async {
      final ds = agv.worstCaseAgendaSource();
      await tester.pumpWidget(_calendar(ds, dark: dark));
      await tester.pumpAndSettle();
      await _measure(tester, 'calendar with agenda marks');
      await cal.openDay(tester, 10);
      await _measure(tester, 'compact day sheet');
    });

    // F-67 Part B: the past day's door for an admin and the question it
    // raises, pinned in the action row — the U-38 place, at 1.3× too.
    _scene('past day, admin mode offered', (tester, dark) async {
      if (cal.today.day == 1) return; // yesterday is last month
      final yesterday = cal.today.day - 1;
      final ds = cal.FakeCustodyDataSource(
        members: [
          const Member(
              id: 1,
              fullName: 'Ana Souza',
              colorSlot: 1,
              userId: 'u1',
              isAdmin: true),
          cal.bruno,
        ],
        days: [cal.row(1, cal.dayOfMonth(yesterday), 1)],
      );
      await tester.pumpWidget(_calendar(ds, dark: dark));
      await tester.pumpAndSettle();
      await cal.openDay(tester, yesterday);
      await _measure(tester, 'past day with the admin door');
      await cal.tapSheet(tester, find.byKey(daySheetCorrectPlanKey));
      await _measure(tester, 'admin mode offer');
    });

    // F-67 Part A: a past day's relatos and the relato editor.
    _scene('past day, relatos and the relato editor', (tester, dark) async {
      if (cal.today.day == 1) return; // yesterday is last month
      final yesterday = cal.today.day - 1;
      final ds = cal.FakeCustodyDataSource(
        members: [cal.ana, cal.bruno],
        days: [cal.row(1, cal.dayOfMonth(yesterday), 2)],
      )..dayAccounts = [
          DayAccount(
            id: 1,
            familyId: 1,
            accountDate: cal.dayOfMonth(yesterday),
            authorProfileId: 1,
            body: 'Bruno buscou no aeroporto às 17h e deixou em casa às 19h20.',
            createdAt: DateTime.now().toUtc(),
          ),
        ];
      await tester.pumpWidget(_calendar(ds, dark: dark));
      await tester.pumpAndSettle();
      await cal.openDay(tester, yesterday);
      await _measure(tester, 'past day with a relato');
      await cal.tapSheet(tester, find.text(pt[KApp.dayAccountAction]));
      await _measure(tester, 'relato editor');
    });

    _scene('past day, a relato, its reply and the reply editor',
        (tester, dark) async {
      if (cal.today.day == 1) return; // yesterday is last month
      final yesterday = cal.today.day - 1;
      final ds = cal.FakeCustodyDataSource(
        members: [cal.ana, cal.bruno],
        days: [cal.row(1, cal.dayOfMonth(yesterday), 2)],
      )
        ..publicSettings = const {'feature.day_account_replies': 'true'}
        ..dayAccounts = [
          DayAccount(
            id: 1,
            familyId: 1,
            accountDate: cal.dayOfMonth(yesterday),
            authorProfileId: 2,
            body: 'Buscou no aeroporto às 17h e deixou em casa às 19h20.',
            createdAt: DateTime.now().toUtc(),
          ),
          DayAccount(
            id: 2,
            familyId: 1,
            accountDate: cal.dayOfMonth(yesterday),
            authorProfileId: 2,
            body: 'A mochila ficou no carro.',
            createdAt: DateTime.now().toUtc(),
          ),
        ]
        ..dayAccountReplies = [
          DayAccountReply(
            id: 9,
            familyId: 1,
            accountId: 1,
            authorProfileId: 1,
            body: 'Foi às 18h, não às 17h — o voo atrasou.',
            createdAt: DateTime.now().toUtc(),
          ),
        ];
      await tester.pumpWidget(_calendar(ds, dark: dark));
      await tester.pumpAndSettle();
      await cal.openDay(tester, yesterday);
      await _measure(tester, 'past day with a relato and its reply');
      await cal.tapSheet(tester, find.text(pt[KApp.dayAccountReplyAction]));
      await _measure(tester, 'reply editor');
    });

    _scene('frozen day sheet', (tester, dark) async {
      await tester.pumpWidget(_calendar(_calendarSource(), dark: dark));
      await tester.pumpAndSettle();
      await cal.openDay(tester, 2);
      await _measure(tester, 'frozen day sheet');
    });

    // F-115 + U-73: the preview — no banner and no snack; the filled icon on
    // its info disc and the month title "Prévia · …" (the longest title the
    // bar carries, beside the today chip at 1.3×).
    _scene('calendar preview', (tester, dark) async {
      await tester.pumpWidget(_calendar(_calendarSource(), dark: dark));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(CalendarScreen.previewEntryKey));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      await _measure(tester, 'calendar preview');
    });

    // U-73, third round: the fullest bar the calendar carries — an ADMIN's
    // shield, F-117's summary icon with its count, the preview's icon (on,
    // on its disc) and the menu — beside the "Calendário" title at 360 dp
    // and 1.3×. The summary left the Hoje card for this bar.
    _scene('calendar bar, admin with summary and preview', (tester, dark) async {
      const admin = Member(
          id: 1,
          fullName: 'Ana Souza',
          colorSlot: 1,
          userId: 'u1',
          isAdmin: true);
      final d = cal.today.day;
      final ds = cal.FakeCustodyDataSource(
        members: [admin, cal.bruno],
        days: [cal.row(1, cal.dayOfMonth(d), 1, handoffTime: '18:00')],
      )
        ..frozenRequests = [frz.swapReq(10, cal.dayOfMonth(d))]
        ..sentRequests = [
          frz.swapReq(20, cal.dayOfMonth(d),
              requesting: admin.id, target: cal.bruno.id),
        ];
      await tester.pumpWidget(_host(
        CalendarScreen(
            dataSource: ds,
            adminMode: AdminMode(),
            pendingSummary: const PendingSummaryActions(),
            onOpenMember: (_, _) {}),
        dark: dark,
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(CalendarScreen.summaryEntryKey), findsOne);
      await tester.tap(find.byKey(CalendarScreen.previewEntryKey));
      await tester.pumpAndSettle();
      expect(find.byKey(CalendarScreen.summaryEntryKey), findsOne);
      await _measure(tester, 'calendar bar, admin with summary and preview');
    });

    _scene('calendar actions menu and wizard', (tester, dark) async {
      await tester.pumpWidget(_calendar(_calendarSource(), dark: dark));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(pt[K.calActionsMenu]));
      await tester.pumpAndSettle();
      await _measure(tester, 'calendar actions menu');
      await tester.tap(find.text(pt[K.calWizard]));
      await tester.pumpAndSettle();
      await _measure(tester, 'wizard');
      // U-64: the chosen model is said whole — no suffix eating it — and the
      // block rows sit on one line each: the number, the "×" and the bin on
      // the fields' centre, not on hand-tuned top paddings.
      final preset = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.byKey(const Key('wizPreset')),
          matching: find.byType(RichText)).first);
      expect(preset.didExceedMaxLines, isFalse,
          reason: "the model's name is cut: ${preset.text.toPlainText()}");
      for (final mark in ['1.', '2.']) {
        final row = find
            .ancestor(of: find.text(mark), matching: find.byType(Row))
            .first;
        final field = find.descendant(
            of: row, matching: find.byType(DropdownButtonFormField<int>));
        expect(
            (tester.getCenter(find.text(mark)).dy -
                    tester.getCenter(field).dy)
                .abs(),
            lessThan(1.0),
            reason: "block $mark is off its field's centre");
      }
    });

    // U-55: the admin's strip on a plan born without a handoff time, and the
    // sheet it opens — the ✕ is a 48 dp target with a name.
    _scene('handoff strip and sheet', (tester, dark) async {
      const admin = Member(
          id: 1,
          fullName: 'Ana Souza',
          colorSlot: 1,
          userId: 'u1',
          isAdmin: true,
          familyId: 7);
      final t = cal.today;
      final ds = cal.FakeCustodyDataSource(members: [
        admin,
        cal.bruno
      ], days: [
        for (var i = 0; i < 14; i++)
          cal.row(300 + i, DateTime(t.year, t.month, t.day + i), i < 7 ? 1 : 2),
      ]);
      await tester.pumpWidget(_calendar(ds, dark: dark));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-nudge')), findsOneWidget);
      await _measure(tester, 'handoff strip');
      await cal.tapSheet(tester, find.text(pt[K.handoffNudgeAction]));
      await _measure(tester, 'handoff range sheet');
    });

    _scene('selection bar and bulk sheet', (tester, dark) async {
      await tester.pumpWidget(_calendar(_calendarSource(), dark: dark));
      await tester.pumpAndSettle();
      final d = cal.today.day;
      for (final day in [d, d < 28 ? d + 1 : d - 1]) {
        final f = find.text('$day').last;
        await tester.ensureVisible(f);
        await tester.longPress(f);
        await tester.pumpAndSettle();
      }
      await _measure(tester, 'calendar selection bar');
      await tester.tap(find.text(pt.format(K.selectionEdit, [2])));
      await tester.pumpAndSettle();
      await _measure(tester, 'bulk sheet');
    });

    // F-137: the solo family's one question, with the mark on screen, in the
    // day sheet and over a selection.
    _scene('solo family: day sheet and bulk sheet', (tester, dark) async {
      const solo = Member(
          id: 1,
          fullName: 'Ana Souza',
          colorSlot: 1,
          userId: 'u1',
          isAdmin: true);
      const nameOnly =
          Member(id: 5, fullName: 'Eva Pendente', colorSlot: 3, roleId: 2);
      final ds = cal.FakeCustodyDataSource(members: [
        solo,
        nameOnly
      ], days: [
        cal.row(7, cal.dayOfMonth(cal.today.day), 1, actual: 5),
      ]);
      await tester.pumpWidget(_calendar(ds, dark: dark));
      await tester.pumpAndSettle();
      await cal.openDay(tester, cal.today.day);
      expect(find.byKey(daySheetMarkSwappedKey), findsOneWidget);
      await _measure(tester, 'solo day sheet');
      await tester.tap(find.byTooltip(pt[K.commonClose]));
      await tester.pumpAndSettle();
      final f = find.text('${cal.today.day}').last;
      await tester.ensureVisible(f);
      await tester.longPress(f);
      await tester.pumpAndSettle();
      await tester.tap(find.text(pt.format(K.selectionEdit, [1])));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bulkMarkSwapped')), findsOneWidget);
      await _measure(tester, 'solo bulk sheet');
    });

    _scene('shell around the calendar', (tester, dark) async {
      final ds = _calendarSource();
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => HomeShell(
              shell: shell,
              adminMode: AdminMode(),
              identity: AccountIdentity(),
              onSignOut: () async {},
              onOpenProfile: () {},
              onOpenHelp: () {},
              badge: NotificationBadge(ds),
            ),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/',
                    builder: (_, _) =>
                        CalendarScreen(
      dataSource: ds,
      adminMode: AdminMode(),
      // F-07: the legend chips are targets in the app — measure them.
      onOpenMember: (_, _) {}),
                  ),
                ],
              ),
              for (final path in ['/family', '/notifications', '/reports'])
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: path,
                      builder: (_, _) => const Scaffold(body: SizedBox()),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        AppL10n(
          l: pt,
          setLanguage: (_) async {},
          child: MaterialApp.router(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'shell + calendar');

      // F-68: the account menu now carries "Ajuda e contato" — measured OPEN,
      // since a closed menu has none of its items in the tree.
      await tester.tap(find.byType(AppAccountButton).first);
      await tester.pumpAndSettle();
      expect(find.text(pt[KApp.helpTitle]), findsOneWidget);
      await _measure(tester, 'account menu');
    });

    _scene('family roster and the rename row', (tester, dark) async {
      final ds = fam.source(
        members: const [fam.admin, fam.plain, fam.pending, fam.departed],
        invitations: [fam.pendingInvite(), fam.expiredInvite(id: 11)],
      );
      await tester.pumpWidget(
        _host(
          FamilyScreen(
            dataSource: ds,
            adminMode: AdminMode(),
            sudo: SudoService(ds),
            onOpenProfile: (_, _) {},
            onOpenPlan: () {},
            onOpenAdminMode: () {},
            onOpenDeletion: () {},
            onOpenCustomRoles: () {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'family');
      await tester.tap(find.byTooltip(pt[K.famRename]));
      await tester.pumpAndSettle();
      await _measure(tester, 'family rename row');
      expect(find.byTooltip(pt[K.commonSave]), findsOneWidget);
      expect(find.byTooltip(pt[K.commonCancel]), findsOneWidget);
    });

    // U-70 + U-71: the invitation's composer — chips, the editable message,
    // the link line, the picture of the next days, the tips (unfolded by a tap) and the
    // pinned Compartilhar / WhatsApp row, at 360 dp and 1,3×.
    _scene('invitation composer with the picture and the tips',
        (tester, dark) async {
      final invite = fam.pendingInvite(profileId: fam.pending.id);
      final today = FamilyTime.today();
      final ds = fam.source(
          members: const [fam.admin, fam.pending], invitations: [invite])
        ..children = [
          const Child(id: 1, familyId: 1, firstName: 'Lia', sortOrder: 0),
        ]
        ..days = [
          for (var i = 0; i < 14; i++)
            CareSchedule(
              id: 100 + i,
              scheduleDate: today.add(Duration(days: i)),
              scheduledParentId: i < 7 ? fam.admin.id : fam.pending.id,
            ),
        ];
      await tester.pumpWidget(
        _host(
          FamilyScreen(
            dataSource: ds,
            adminMode: AdminMode(),
            sudo: SudoService(ds),
            onOpenProfile: (_, _) {},
            onOpenPlan: () {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
          find.byKey(FamilyScreen.invitationMenuKey(invite.id)));
      await tester.pumpAndSettle();
      await fam.openMenu(tester, FamilyScreen.invitationMenuKey(invite.id));
      await tester.tap(find.text(pt[KApp.famInviteHelpMenu]));
      await tester.pumpAndSettle();
      expect(find.byType(InviteHelpSheet), findsOne);
      await _measure(tester, 'invitation composer');
      final tips = find.text(pt[KApp.inviteTipsTitle]);
      await tester.ensureVisible(tips);
      await tester.pumpAndSettle();
      await tester.tap(tips);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
          find.text(pt[KApp.inviteTipIfNot]), 200,
          scrollable: find
              .descendant(
                  of: find.byType(InviteHelpSheet),
                  matching: find.byType(Scrollable))
              .first);
      await tester.pumpAndSettle();
      await _measure(tester, 'invitation composer, tips');
    });

    // F-80 PR 2: the "Indique uma família" card, with the module on — the
    // link line, the rule sentence and Compartilhar at 360 dp and 1,3×.
    _scene('family referral card', (tester, dark) async {
      // U-61: offered only to a complete, active family.
      final ds = fam.source(settings: const {'feature.referral': 'true'})
        ..onboardingFacts = const OnboardingFacts(hasAnyPlannedDay: true);
      await tester.pumpWidget(
        _host(
          FamilyScreen(
            dataSource: ds,
            adminMode: AdminMode(),
            sudo: SudoService(ds),
            onOpenProfile: (_, _) {},
            onOpenPlan: () {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('family-referral-card'));
      await tester.scrollUntilVisible(card, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(card, findsOne);
      await _measure(tester, 'family referral card');
    });

    _scene('notifications', (tester, dark) async {
      final ds =
          cal.FakeCustodyDataSource(members: [cal.ana, cal.bruno], days: [])
            ..pendingForMe = [
              frz.swapReq(
                10,
                cal.dayOfMonth(cal.today.day),
                message: 'Consulta',
              ),
            ];
      await tester.pumpWidget(
        _host(
          NotificationsScreen(dataSource: ds, badge: NotificationBadge(ds)),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'notifications');
    });

    // F-117: Enviadas with the "Enviar resumo para {nome}" door, then the
    // summary's composer — the editable text, the link line, the picture of
    // the weeks as they would be and the pinned Compartilhar / WhatsApp row.
    _scene('notifications, pending summary composer', (tester, dark) async {
      final day = cal.today;
      final ds = cal.FakeCustodyDataSource(members: [
        cal.ana,
        cal.bruno
      ], days: [
        for (var d = 1; d <= DateTime(day.year, day.month + 1, 0).day; d++)
          cal.row(d, cal.dayOfMonth(d), cal.bruno.id),
      ])
        ..sentRequests = [
          frz.swapReq(20, cal.dayOfMonth(day.day),
              requesting: cal.ana.id, target: cal.bruno.id),
        ];
      await tester.pumpWidget(
        _host(
          NotificationsScreen(
            dataSource: ds,
            badge: NotificationBadge(ds),
            pendingSummary: const PendingSummaryActions(),
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(pt[K.notifTabSent]));
      await tester.pumpAndSettle();
      await _measure(tester, 'notifications, sent with the summary door');
      await tester
          .tap(find.byKey(NotificationsScreen.summaryEntryKey(cal.bruno.id)));
      await tester.pumpAndSettle();
      expect(find.byType(PendingSummarySheet), findsOne);
      await _measure(tester, 'pending summary composer');
      // The picture is drawn in the sheet (a 1,3× overflow in it fails the
      // pump above); it holds no tap target, so the composer's measure is
      // the one that matters. Scrolled to the end, the field stays half in
      // view on this phone and would read as a clipped target.
      expect(find.byKey(PendingSummarySheet.pictureKey), findsOne);
      // U-73: the pinned row's two labels change with the picture — the
      // longer pair ("Enviar com a imagem" / "Só o texto no WhatsApp") is
      // the one measured above; the other pair with the picture off.
      expect(find.text(pt[KApp.shareWithImage]), findsOne);
      await tester.ensureVisible(find.byKey(PendingSummarySheet.imageToggleKey));
      await tester.tap(find.byKey(PendingSummarySheet.imageToggleKey));
      await tester.pumpAndSettle();
      expect(find.text(pt[KApp.inviteHelpWhatsApp]), findsOne);
    });

    // F-118: "Para você" with the "Aprovar os N pedidos" door, then its
    // confirmation — one line per day, the note and the pinned answer row.
    _scene('notifications, approve all', (tester, dark) async {
      final day = cal.today;
      final last = DateTime(day.year, day.month + 1, 0).day;
      final ds = cal.FakeCustodyDataSource(members: [
        cal.ana,
        cal.bruno
      ], days: [
        for (var d = 1; d <= last; d++)
          cal.row(d, cal.dayOfMonth(d), cal.ana.id),
      ])
        ..pendingForMe = [
          for (final d in {day.day, last})
            frz.swapReq(30 + d, cal.dayOfMonth(d), proposed: cal.bruno.id),
          frz.swapReq(29, cal.dayOfMonth(day.day == 1 ? 2 : 1),
              proposed: cal.bruno.id, status: 'revert_pending'),
        ];
      await tester.pumpWidget(
        _host(
          NotificationsScreen(dataSource: ds, badge: NotificationBadge(ds)),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(NotificationsScreen.approveAllKey), findsOne);
      await _measure(tester, 'notifications, approve all door');
      await tester.tap(find.byKey(NotificationsScreen.approveAllKey));
      await tester.pumpAndSettle();
      expect(find.byType(ApproveAllSheet), findsOne);
      await _measure(tester, 'approve all confirmation');
    });

    // F-119: a FREE family's doors — the bar's summary and preview icons
    // carry the sparkle badge in place of the count, and "Para você" offers
    // the batch approval as a tonal button that opens the plan. Same 360 dp,
    // both themes, 1.3× as the Premium shapes above.
    _scene('calendar bar, free family with locked doors', (tester, dark) async {
      final d = cal.today.day;
      final ds = cal.FakeCustodyDataSource(
        members: [cal.ana, cal.bruno],
        days: [cal.row(1, cal.dayOfMonth(d), 1, handoffTime: '18:00')],
      )
        ..family = Family(id: 7, name: 'Martins', plan: 'free')
        ..frozenRequests = [frz.swapReq(10, cal.dayOfMonth(d))]
        ..sentRequests = [
          frz.swapReq(20, cal.dayOfMonth(d),
              requesting: cal.ana.id, target: cal.bruno.id),
        ];
      await tester.pumpWidget(_host(
        CalendarScreen(
            dataSource: ds,
            adminMode: AdminMode(),
            pendingSummary: const PendingSummaryActions(),
            onOpenPlanFor: (_) {}),
        dark: dark,
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(CalendarScreen.summaryEntryKey), findsOne);
      expect(find.byKey(CalendarScreen.previewEntryKey), findsOne);
      expect(find.byKey(PremiumBadge.markKey), findsNWidgets(2));
      await _measure(tester, 'calendar bar, free family with locked doors');
    });

    _scene('notifications, approve all locked', (tester, dark) async {
      final day = cal.today;
      final last = DateTime(day.year, day.month + 1, 0).day;
      final ds = cal.FakeCustodyDataSource(members: [
        cal.ana,
        cal.bruno
      ], days: [
        for (var d = 1; d <= last; d++)
          cal.row(d, cal.dayOfMonth(d), cal.ana.id),
      ])
        ..family = Family(id: 7, name: 'Martins', plan: 'free')
        ..pendingForMe = [
          for (final d in {day.day, last})
            frz.swapReq(30 + d, cal.dayOfMonth(d), proposed: cal.bruno.id),
        ];
      await tester.pumpWidget(
        _host(
          NotificationsScreen(
              dataSource: ds,
              badge: NotificationBadge(ds),
              onOpenPlanFor: (_) {}),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(NotificationsScreen.approveAllKey), findsOne);
      expect(find.byKey(PremiumLeadingIcon.iconKey), findsWidgets);
      await _measure(tester, 'notifications, approve all locked door');
    });

    // U-43: the scene above has no push transport, so it measures the quiet
    // line after the list. This one measures the other two shapes — the OFF
    // card, then the app-bar icon and the sheet it opens once push is ON.
    _scene('notifications, push off then on', (tester, dark) async {
      final ds =
          cal.FakeCustodyDataSource(members: [cal.ana, cal.bruno], days: []);
      final messaging = psh.FakeMessaging(current: PushPermission.notAsked);
      final push = PushService(ds, messaging: messaging);
      await tester.runAsync(() => push.start(1));
      await tester.pumpWidget(
        _host(
          NotificationsScreen(
              dataSource: ds, badge: NotificationBadge(ds), push: push),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'notifications, push off');

      messaging.current = PushPermission.granted;
      await tester.runAsync(push.enable);
      await tester.pumpAndSettle();
      await _measure(tester, 'notifications, push on');

      await tester.tap(find.byKey(NotificationsScreen.pushStatusKey));
      await tester.pumpAndSettle();
      await _measure(tester, 'notifications, push sheet');
    });

    // U-54: an iPhone in Safari gets an actionable banner above the list, and
    // it opens the U-51 install sheet; an installed iPhone that refused gets
    // the Ajustes path as the quiet line after the list.
    _scene('notifications, iPhone push steps', (tester, dark) async {
      const iphoneUa = 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) '
          'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 '
          'Mobile/15E148 Safari/604.1';
      final ds =
          cal.FakeCustodyDataSource(members: [cal.ana, cal.bruno], days: []);
      await tester.pumpWidget(
        _host(
          NotificationsScreen(
              dataSource: ds,
              badge: NotificationBadge(ds),
              installFacts: const BrowserInstallFacts(
                  userAgent: iphoneUa, maxTouchPoints: 5)),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(NotificationsScreen.pushInstallKey), findsOneWidget);
      await _measure(tester, 'notifications, iPhone install step');

      await tester.tap(find.text(pt[KApp.pushInstallHow]));
      await tester.pumpAndSettle();
      await _measure(tester, 'notifications, iPhone install sheet');

      final push = PushService(ds,
          messaging: psh.FakeMessaging(current: PushPermission.denied));
      await tester.runAsync(() => push.start(1));
      await tester.pumpWidget(
        _host(
          NotificationsScreen(
              key: const ValueKey('installed'),
              dataSource: ds,
              badge: NotificationBadge(ds),
              push: push,
              installFacts: const BrowserInstallFacts(
                  userAgent: iphoneUa,
                  maxTouchPoints: 5,
                  navigatorStandalone: true)),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(pt[KApp.pushHintReallowIos]), findsOneWidget);
      await _measure(tester, 'notifications, iPhone re-allow line');
    });

    _scene('profile, Google-only: set a password', (tester, dark) async {
      final ds = setpw.googleOnly();
      await tester.pumpWidget(
        _host(
          ProfileScreen(
            dataSource: ds,
            sudo: SudoService(ds),
            deliverExport: (_, _) async {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'profile, Google-only');
      await tester.tap(find.byKey(const ValueKey('profile-set-password')));
      await tester.pumpAndSettle();
      await _measure(tester, 'set password sheet');
    });

    _scene('profile', (tester, dark) async {
      final ds = prof.source();
      await tester.pumpWidget(
        _host(
          ProfileScreen(
            dataSource: ds,
            sudo: SudoService(ds),
            deliverExport: (_, _) async {},
            // U-12: the Aparência card renders only where the root handed the
            // screen its controller, so the scene has to hand it one — without
            // this the gate would measure a page the app does not ship, and
            // the segmented control's targets and contrast would go unread.
            appearance: Appearance(),
            onOpenHelp: () {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'profile');

      // U-12: the Aparência card sits below the fold on a 740 dp phone, and a
      // `ListView` never lays out what it did not have to — measuring the
      // page as it lands would have measured everything BUT the new control.
      // So the scene scrolls to it the way a thumb does, and measures again.
      await tester.scrollUntilVisible(
          find.text(pt[KApp.appearanceLabel]), 200.0);
      await tester.pumpAndSettle();
      await _measure(tester, 'profile, appearance');

      // F-122: the Notificações card and the sheet with the six choices.
      await tester.scrollUntilVisible(
          find.byKey(ProfileScreen.handoffReminderKey), 200.0);
      await tester.pumpAndSettle();
      await _measure(tester, 'profile, notifications');
      await tester.tap(find.byKey(ProfileScreen.handoffReminderKey));
      await tester.pumpAndSettle();
      await _measure(tester, 'handoff reminder sheet');
      await tester.tap(find.text(pt[K.commonCancel]));
      await tester.pumpAndSettle();

      // F-68: the help row is the last thing on the page.
      await tester.scrollUntilVisible(find.text(pt[KApp.helpTitle]), 200.0);
      await tester.pumpAndSettle();
      await _measure(tester, 'profile, help row');
    });

    // F-134: the push preferences with every module on. The scene is taller
    // than the phone so the whole sheet is measured at once: a switch cut by
    // the edge of a scroll reads as a 16 dp target, which it is not.
    _scene('push preferences', (tester, dark) async {
      const tall = Size(360, 1800);
      await tester.binding.setSurfaceSize(tall);
      tester.view.physicalSize = tall;
      final ds = prof.source()
        ..publicSettings = const {
          'feature.child_agenda': 'true',
          'feature.expenses': 'true',
          'feature.chat': 'true',
        };
      await tester.pumpWidget(_host(
          Builder(
              builder: (context) => Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () => showPushPrefsSheet(
                            context: context, dataSource: ds, isViewer: false),
                        child: const Text('open'),
                      ),
                    ),
                  )),
          dark: dark));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('push-pref-quiet-to')).hitTestable(),
          findsOneWidget);
      await _measure(tester, 'push preferences sheet');
      await tester.tap(find.byKey(const Key('push-pref-swaps')));
      await tester.pumpAndSettle();
      await _measure(tester, 'push preferences sheet, swaps off');
    });

    // F-68: "Ajuda e contato", signed out (the heavier variant: it has the
    // e-mail field), with the technical preview open and an error banner up.
    // F-103: the confirmation before granting admin — the list of powers,
    // the warning and the notice line, at 360 dp and 1.3×.
    _scene('admin change confirmation', (tester, dark) async {
      await tester.pumpWidget(_host(
          Builder(
              builder: (context) => Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () => showAppSheet<bool>(
                          context: context,
                          builder: (_) => const AdminChangeConfirmSheet(
                              name: 'Bruno Lima', granting: true),
                        ),
                        child: const Text('open'),
                      ),
                    ),
                  )),
          dark: dark));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(pt[KApp.adminPowerFamily]), findsOneWidget);
      await _measure(tester, 'admin change confirmation');
    });

    _scene('help', (tester, dark) async {
      await tester.pumpWidget(
        _host(
          HelpScreen(
            accountEmail: null,
            diagnostics: const {
              'appVersion': '2.7.5+125',
              'channel': 'web-installed',
              'platform': 'Android · Samsung Internet',
              'language': 'pt-BR',
              'route': '/family/profile',
            },
            onSend: (_) async =>
                const SupportResult(SupportOutcome.rateLimited),
            onClose: () {},
            openMail: (_) async {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'help');

      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
          find.text(pt[KApp.helpDiagPreview]), 200.0, scrollable: list);
      await tester.tap(find.text(pt[KApp.helpDiagPreview]));
      await tester.pumpAndSettle();
      await _measure(tester, 'help, technical preview');

      await tester.enterText(
          find.descendant(
              of: find.byKey(HelpScreen.messageKey),
              matching: find.byType(EditableText)),
          'Uma mensagem longa o bastante.');
      await tester.enterText(
          find.descendant(
              of: find.byKey(HelpScreen.emailKey),
              matching: find.byType(EditableText)),
          'ana@exemplo.com');
      await tester.scrollUntilVisible(
          find.byKey(HelpScreen.sendKey), 200.0, scrollable: list);
      await tester.tap(find.byKey(HelpScreen.sendKey));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
          find.byKey(HelpScreen.mailtoKey), 200.0, scrollable: list);
      await tester.pumpAndSettle();
      await _measure(tester, 'help, refused + mailto');
    });

    _scene('the three report tabs', (tester, dark) async {
      await tester.pumpWidget(
        _host(ReportsScreen(dataSource: rep.source()), dark: dark),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'reports summary');
      await tester.tap(find.text(pt[K.repTabHistory]));
      await tester.pumpAndSettle();
      expect(find.byType(ReportsAuditTab), findsOneWidget);
      await _measure(tester, 'reports audit');
      // U-64: four segments at 360 dp broke "Recentes" into "Recente / s".
      for (final key in [
        K.auditTabRecent,
        K.repByMonth,
        K.repByYear,
        K.auditTabAccount,
      ]) {
        _expectOneLine(tester, find.text(pt[key]), 'history filter');
      }
      await tester.tap(find.text(pt[K.repTabPdf]));
      await tester.pumpAndSettle();
      expect(find.byType(ReportsPdfTab), findsOneWidget);
      await _measure(tester, 'reports pdf');
    });

    _scene('history search results', (tester, dark) async {
      final ds = audit.source()
        ..historyHits = [
          HistorySearchHit(
            kind: 'relato',
            day: DateTime(2026, 8, 14),
            writtenAt: DateTime.utc(2026, 8, 15, 10),
            authorProfileId: 2,
            body: 'Febre de 38 graus à noite; levei ao pronto-socorro e voltamos às 2h.',
          ),
          HistorySearchHit(
            kind: 'swap_message',
            day: DateTime(2026, 8, 12),
            writtenAt: DateTime.utc(2026, 8, 10, 9),
            authorProfileId: 1,
            body: 'Posso ficar com ela? Ela está com febre.',
          ),
        ];
      await tester.pumpWidget(_host(
          Scaffold(
              body: ReportsAuditTab(
                  dataSource: ds, now: () => audit.today, onOpenDay: (_) {})),
          dark: dark));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.descendant(
              of: find.byKey(const ValueKey('history-search-field')),
              matching: find.byType(TextField)),
          'febre');
      await tester.tap(find.byKey(const ValueKey('history-search')));
      await tester.pumpAndSettle();
      await _measure(tester, 'history search results');
    });

    _scene('plan', (tester, dark) async {
      await tester.pumpWidget(
        _host(
          FamilyPlanScreen(
            dataSource: fam.source(plan: 'free'),
            isStoreChannel: false,
            openExternal: (_) async {},
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'plan');
    });

    for (final viewer in [false, true]) {
      _scene('invitee welcome (${viewer ? 'viewer' : 'caregiver'})',
          (tester, dark) async {
        final ds = viewer
            ? cal.FakeCustodyDataSource(members: const [
                Member(
                    id: 1,
                    fullName: 'Ana Souza',
                    userId: 'u1',
                    membershipType: 'viewer'),
                cal.bruno,
              ], days: [])
            : _calendarSource();
        final onboarding = OnboardingService(ds)
          ..pendingInviteeWelcome = const InviteeWelcome(
              familyName: 'Souza', inviterName: 'Bruno Lima');
        await tester.pumpWidget(_host(
            CalendarScreen(
                dataSource: ds, adminMode: AdminMode(), onboarding: onboarding),
            dark: dark));
        await tester.pumpAndSettle();
        expect(find.text(pt[KApp.welcomeAction]), findsOne);
        await _measure(tester, 'invitee welcome');
      });
    }

    for (final plan in ['premium', 'free']) {
      _scene('chat export sheet ($plan)', (tester, dark) async {
        final ds = chat.source(plan: plan, settings: const {
          'feature.chat': 'true',
          'feature.report_attestation': 'true',
        });
        await tester.pumpWidget(_host(
            Scaffold(
                body: ChatView(
                    dataSource: ds, onOpenPlan: () {}, now: () => chat.today)),
            dark: dark));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chat-export')));
        await tester.pumpAndSettle();
        await _measure(tester, 'chat export sheet');
      });
    }

    // U-66: the composer with its permanence line, a quote that is a way
    // to the quoted text, and the search bar with "Ir para a data" and each
    // result's "Ver na conversa" — at 360 dp and 1.3×.
    _scene('chat thread, quote and search', (tester, dark) async {
      final ds = chat.source()
        ..chatMessages = [
          chat.text(1, chat.bruno.id, 'A mensalidade da escola subiu'),
          chat.text(2, chat.ana.id, 'Vamos conversar', quote: 1),
        ];
      await tester.pumpWidget(_host(
          Scaffold(
              body: ChatView(
                  dataSource: ds, onOpenPlan: () {}, now: () => chat.today)),
          dark: dark));
      await tester.pumpAndSettle();
      expect(find.text(pt[KApp.chatComposerPermanent]), findsOneWidget);
      await _measure(tester, 'chat thread with a quote');
      await tester.tap(find.byKey(const ValueKey('chat-search')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('chat-search-field')), 'mensalidade');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-show-1')), findsOneWidget);
      await _measure(tester, 'chat search with results');
    });

    _scene('custom roles', (tester, dark) async {
      await tester.pumpWidget(
        _host(CustomRolesScreen(dataSource: roles.source()), dark: dark),
      );
      await tester.pumpAndSettle();
      await _measure(tester, 'custom roles');
    });
  });

  group('what TalkBack heard on the device (18/09/2026)', () {
    testWidgets('an avatar initial is never a node of its own: roster and '
        'today card', (tester) async {
      await _usePhone(tester);
      final handle = tester.ensureSemantics();
      final ds = fam.source(members: const [fam.admin, fam.plain]);
      await tester.pumpWidget(
        _host(
          FamilyScreen(
            dataSource: ds,
            adminMode: AdminMode(),
            sudo: SudoService(ds),
            onOpenProfile: (_, _) {},
            onOpenPlan: () {},
            onOpenAdminMode: () {},
            onOpenDeletion: () {},
            onOpenCustomRoles: () {},
          ),
          dark: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A'), findsWidgets, reason: 'the initial is painted');
      expect(
        find.bySemanticsLabel(RegExp(r'^[AB]$')),
        findsNothing,
        reason: 'the reader heard "I" before "Irineu…" on every card',
      );

      // The today card draws its own avatar, by hand.
      await tester.pumpWidget(_calendar(_calendarSource(), dark: false));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'^A$')), findsNothing);
      handle.dispose();
    });

    testWidgets('the bell badge is a sentence, never a bare number', (
      tester,
    ) async {
      await _usePhone(tester);
      final handle = tester.ensureSemantics();
      final ds =
          cal.FakeCustodyDataSource(members: [cal.ana, cal.bruno], days: [])
            ..pendingForMe = [
              frz.swapReq(10, cal.dayOfMonth(cal.today.day)),
              frz.swapReq(11, cal.dayOfMonth(cal.today.day)),
            ];
      final badge = NotificationBadge(ds);
      await badge.refresh();
      expect(badge.count, 2);
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => HomeShell(
              shell: shell,
              adminMode: AdminMode(),
              identity: AccountIdentity(),
              onSignOut: () async {},
              onOpenProfile: () {},
              badge: badge,
            ),
            branches: [
              for (final path in ['/', '/family', '/notifications', '/reports'])
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: path,
                      builder: (_, _) => const Scaffold(body: SizedBox()),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        AppL10n(
          l: pt,
          setLanguage: (_) async {},
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget, reason: 'the badge is painted');
      expect(
        find.bySemanticsLabel(RegExp(r'^2$')),
        findsNothing,
        reason: 'the reader heard "2" and then "Notificações"',
      );
      expect(
        find.bySemanticsLabel(
          RegExp(pt.format(K.navNotificationsManyPending, [2])),
        ),
        findsWidgets,
      );
      handle.dispose();
    });

    testWidgets('F-90: the bell sentence names BOTH numbers the badge adds', (
      tester,
    ) async {
      await _usePhone(tester);
      final handle = tester.ensureSemantics();
      final ds =
          cal.FakeCustodyDataSource(members: [cal.ana, cal.bruno], days: [])
            ..pendingForMe = [
              frz.swapReq(10, cal.dayOfMonth(cal.today.day)),
              frz.swapReq(11, cal.dayOfMonth(cal.today.day)),
            ];
      final badge = NotificationBadge(ds);
      await badge.refresh();
      expect(badge.count, 2);
      // Unread Conversa texts ride on the same badge.
      badge.chatUnread = 3;
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => HomeShell(
              shell: shell,
              adminMode: AdminMode(),
              identity: AccountIdentity(),
              onSignOut: () async {},
              onOpenProfile: () {},
              badge: badge,
            ),
            branches: [
              for (final path in ['/', '/family', '/notifications', '/reports'])
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: path,
                      builder: (_, _) => const Scaffold(body: SizedBox()),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        AppL10n(
          l: pt,
          setLanguage: (_) async {},
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('5'), findsOneWidget, reason: 'the badge adds both');
      expect(
        find.bySemanticsLabel(RegExp(
            '${pt.format(K.navNotificationsManyPending, [2])}, '
            '${pt.format(KApp.chatNewMany, [3])}')),
        findsWidgets,
      );
      handle.dispose();
    });

    testWidgets('an audit diff says which side each value is', (tester) async {
      await _usePhone(tester);
      final handle = tester.ensureSemantics();
      final ds = audit.source(
        logs: [
          audit.activity(
            id: 1,
            oldData: const {'handoff_time': '19:00:00'},
            newData: const {'handoff_time': null},
          ),
          audit.activity(
            id: 2,
            oldData: const {'actual_parent_id': null},
            newData: const {'actual_parent_id': 2},
          ),
        ],
      );
      await audit.pumpAudit(tester, ds);
      // The removed time and the new carer are painted as chips…
      expect(find.text('19:00'), findsOneWidget);
      expect(find.text('Bruno Lima'), findsOneWidget);
      // …and read with their side, never as a bare value. The entry is ONE
      // merged node (what the device read), so the side rides inside it.
      expect(
        find.bySemanticsLabel(RegExp(r'(^|\n)19:00(\n|$)')),
        findsNothing,
        reason:
            'the reader heard "Horário da troca: 19:00" for a time '
            'that had just been removed',
      );
      expect(
        find.bySemanticsLabel(RegExp('${pt[K.auditAriaBefore]}: 19:00')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('${pt[K.auditAriaNow]}: Bruno Lima')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('what the day cell says', () {
    testWidgets('an unplanned day says nobody is set; a tap and a long press '
        'are announced', (tester) async {
      await _usePhone(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_calendar(_calendarSource(), dark: false));
      await tester.pumpAndSettle();

      // Some day that is neither planned nor frozen in the fixture.
      final d = cal.today.day;
      final other = d < 28 ? d + 1 : d - 1;
      final empty = [
        for (var i = 3; i <= 28; i++) i,
      ].firstWhere((i) => i != d && i != other && i != _frozenDay(d, other));
      final node = tester.getSemantics(
        find.bySemanticsLabel(
          RegExp('^$empty, ${pt[K.calAriaNoResponsible]}\$'),
        ),
      );
      // The hints are overrides, not the hint string: TalkBack renders them
      // as "double-tap to <tap>, double-tap and hold to <long press>".
      expect(node.hintOverrides?.onTapHint, pt[K.calAriaTapHint]);
      expect(node.hintOverrides?.onLongPressHint, pt[K.calAriaLongPressHint]);
      // A planned day keeps U-29's sentence — the name, never "nobody".
      expect(
        find.bySemanticsLabel(
          RegExp(
            '^$d, ${pt[K.calToday]}, Ana Souza, ${pt[K.editorHandoffTime]} 18:00\$',
          ),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
