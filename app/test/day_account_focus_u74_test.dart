// U-74 — a relato's notice opens the day on its relatos. The calendar takes
// the request ([CalendarScreen.dayAccountsRequest]), opens the day as a tap
// would and, once the relatos have loaded, scrolls the sheet to them; the
// plain cited day ([CalendarScreen.dayRequest]) keeps opening at the top.
import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:entrelares_app/screens/calendar_screen.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';

import 'calendar_slice_test.dart';
import 'day_account_test.dart' show account;

final l = Localization(AppLanguage.ptBr);

Widget _calendar(FakeCustodyDataSource ds,
        {ValueNotifier<DateTime?>? dayRequest,
        ValueNotifier<DateTime?>? dayAccountsRequest}) =>
    AppL10n(
      l: l,
      setLanguage: (_) async {},
      child: MaterialApp(
        home: CalendarScreen(
          dataSource: ds,
          adminMode: AdminMode(),
          dayRequest: dayRequest,
          dayAccountsRequest: dayAccountsRequest,
        ),
      ),
    );

/// Whether the relatos' header is inside the screen.
bool _headerOnScreen(WidgetTester tester) {
  final header = find.text(l[KApp.dayAccountSection]);
  if (header.evaluate().isEmpty) return false;
  final rect = tester.getRect(header);
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  return rect.top >= 0 && rect.bottom <= size.height;
}

/// How far the sheet holding the relatos' header has scrolled.
double _sheetOffset(WidgetTester tester) => Scrollable.of(
        tester.element(find.text(l[KApp.dayAccountSection])))
    .position
    .pixels;

FakeCustodyDataSource _dayWithLongRelatos(int yesterday) =>
    FakeCustodyDataSource(
        members: [ana, bruno], days: [row(7, dayOfMonth(yesterday), 2)])
      ..dayAccounts = [
        for (var i = 1; i <= 6; i++)
          account(i, dayOfMonth(yesterday), i.isOdd ? 1 : 2,
              'relato $i — ${'o dia foi longo. ' * 12}',
              at: DateTime.now().subtract(Duration(hours: 10 - i))),
      ];

void main() {
  testWidgets('a relato\'s notice opens the day scrolled to its relatos',
      (tester) async {
    if (today.day == 1) return; // yesterday is last month
    tester.view.physicalSize = const Size(360, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final yesterday = today.day - 1;
    final request = ValueNotifier<DateTime?>(null);
    addTearDown(request.dispose);
    await tester.pumpWidget(
        _calendar(_dayWithLongRelatos(yesterday), dayAccountsRequest: request));
    await tester.pumpAndSettle();

    request.value = dayOfMonth(yesterday);
    await tester.pumpAndSettle();

    expect(find.text(l[KApp.dayAccountSection]), findsOneWidget);
    expect(_headerOnScreen(tester), isTrue);
    expect(_sheetOffset(tester), greaterThan(0),
        reason: 'the sheet moved to the relatos');
    expect(request.value, isNull, reason: 'the request is consumed');
  });

  testWidgets('the plain cited day still opens at the top', (tester) async {
    if (today.day == 1) return;
    tester.view.physicalSize = const Size(360, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final yesterday = today.day - 1;
    final request = ValueNotifier<DateTime?>(null);
    addTearDown(request.dispose);
    await tester.pumpWidget(
        _calendar(_dayWithLongRelatos(yesterday), dayRequest: request));
    await tester.pumpAndSettle();

    request.value = dayOfMonth(yesterday);
    await tester.pumpAndSettle();

    expect(find.text(l[KApp.dayAccountSection]), findsOneWidget);
    expect(_sheetOffset(tester), 0,
        reason: 'without the relato\'s request nothing scrolls');
  });
}
