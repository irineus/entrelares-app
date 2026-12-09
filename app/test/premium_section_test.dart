// The plan page (`/family/plan`, U-35 — the Premium section of Família until
// then) — the T-39 state machine on screen.
//
// What makes this worth its own suite: the six blocks say different things
// about MONEY, and the wrong one is not a cosmetic bug. A canceled family that
// still has paid time must see the date it runs to (and that renewing adds to
// it); an overdue one must see the real grace deadline, or the promise of
// access past it; a store-channel family must see NO price and NO checkout
// link at all (Play's payments policy). The channel is a build fact, so the
// screen takes it as a parameter here to exercise both rails on the VM.
import 'dart:convert';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:entrelares_app/services/analytics_service.dart';

import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/role.dart';
import 'package:entrelares_db_contracts/models/subscription.dart';
import 'package:entrelares_app/screens/family_plan_screen.dart';
import 'package:entrelares_app/services/custody_data_source.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/ui/ui.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource;

const _admin = Member(
  id: 1,
  fullName: 'Ana Souza',
  colorSlot: 1,
  userId: 'u1',
  isAdmin: true,
  roleId: 1,
  email: 'ana@example.com',
);
const _plain = Member(
  id: 2,
  fullName: 'Bruno Lima',
  colorSlot: 2,
  userId: 'u2',
  roleId: 2,
  email: 'bruno@example.com',
);

/// Billing ON with the F-48 promotional prices — the production shape since
/// the master switch was flipped.
const _billingOn = {
  'billing.enabled': 'true',
  'billing.price_monthly_cents': '549',
  'billing.price_annual_cents': '5490',
  'billing.grace_days': '7',
};

FakeCustodyDataSource _source({
  String plan = 'free',
  DateTime? trialEndsAt,
  DateTime? compPremiumAt,
  Subscription? subscription,
  Map<String, String> settings = _billingOn,
  bool premiumInterest = false,
  List<Member> members = const [_admin, _plain],
}) {
  final ds = FakeCustodyDataSource(members: members, days: [])
    ..family = Family(
      id: 7,
      name: 'Souza',
      plan: plan,
      trialEndsAt: trialEndsAt,
      compPremiumAt: compPremiumAt,
    )
    ..roles = const [Role(id: 1, roleName: 'mother'), Role(id: 2, roleName: 'father')]
    ..publicSettings = settings
    ..subscription = subscription
    ..premiumInterest = premiumInterest;
  return ds;
}

Subscription _subscription({
  String status = 'active',
  String cycle = 'monthly',
  int priceCents = 549,
  DateTime? currentPeriodEnd,
  DateTime? overdueSince,
  String? billingType,
  String? externalCustomerId,
  bool singleCharge = false,
}) =>
    Subscription(
      id: 1,
      familyId: 7,
      status: status,
      cycle: cycle,
      priceCents: priceCents,
      currentPeriodEnd: currentPeriodEnd,
      overdueSince: overdueSince,
      billingType: billingType,
      externalCustomerId: externalCustomerId,
      singleCharge: singleCharge,
    );

/// Every sentence in this section may carry inline emphasis, so the expected
/// text is compared against the STRIPPED catalog entry — `<strong>` is markup
/// for the reader, never characters on screen.
Finder _text(String value) => find.text(stripRichText(value));

/// U-46: the offer's pieces, found by key — the labels change with the cycle.
final Finder _subscribe = find.byKey(const ValueKey('premium-subscribe'));
final Finder _avulso = find.byKey(const ValueKey('premium-avulso'));
final Finder _priceCard = find.byKey(const ValueKey('premium-price-card'));

/// The offer's column — the nearest one above the price card, so a count of
/// buttons inside it is a count of the OFFER's buttons and never of the
/// page's chrome.
Finder get _offer =>
    find.ancestor(of: _priceCard, matching: find.byType(Column)).first;

/// The fill the subscribe CTA resolved to: the brand primary when it IS the
/// primary, the tonal container when another block (F-42) holds that role.
/// `FilledButton.tonal` is the same class as `FilledButton`, so the colour
/// is the only thing a test can read.
Color? _subscribeFill(WidgetTester tester) => tester
    .widget<Material>(
        find.descendant(of: _subscribe, matching: find.byType(Material)).first)
    .color;

ColorScheme _scheme(WidgetTester tester) =>
    Theme.of(tester.element(_subscribe)).colorScheme;

/// The funnel events this screen fires, captured through the REAL service so
/// the props travel exactly as they would in production (channel included).
class _Funnel {
  final List<Map<String, dynamic>> payloads = [];

  late final AnalyticsService service = AnalyticsService(
    websiteId: 'site-1',
    host: 'https://umami.example',
    hostname: 'app.entrelares.app',
    client: MockClient((request) async {
      payloads.add((jsonDecode(request.body) as Map<String, dynamic>)['payload']
          as Map<String, dynamic>);
      return http.Response('', 200);
    }),
  );

  Map<String, dynamic>? event(String name) {
    for (final payload in payloads) {
      if (payload['name'] == name) return payload;
    }
    return null;
  }

  Map<String, dynamic>? dataOf(String name) =>
      event(name)?['data'] as Map<String, dynamic>?;

  int count(String name) =>
      payloads.where((p) => p['name'] == name).length;
}

Future<void> _pump(
  WidgetTester tester,
  FakeCustodyDataSource ds, {
  bool store = false,
  AppLanguage language = AppLanguage.ptBr,
  _Funnel? funnel,
  List<String>? opened,
  String? gate,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 3000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(AppL10n(
    l: Localization(language),
    setLanguage: (_) async {},
    child: MaterialApp(
      home: FamilyPlanScreen(
        dataSource: ds,
        isStoreChannel: store,
        analytics: funnel?.service,
        gate: gate,
        openExternal: opened == null
            ? (_) async {}
            : (url) async => opened.add(url),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  final l = Localization(AppLanguage.ptBr);
  final now = DateTime.now().toUtc();

  group('badge', () {
    testWidgets('a trial family shows the countdown AND the end date',
        (tester) async {
      // U-22: the countdown alone hid the date; both come from trial_ends_at.
      final trialEnd = now.add(const Duration(days: 12));
      await _pump(tester, _source(trialEndsAt: trialEnd));

      final until =
          l.format(K.premBadgeTrialUntil, [l.formatDate(trialEnd.toLocal())]);
      expect(_text(l.format(K.premBadgeTrialMany, [12, until])), findsOne);
    });

    testWidgets('grandfathered premium says so instead of showing a bare badge',
        (tester) async {
      await _pump(tester, _source(plan: 'premium'));

      expect(_text(l[K.premBadgeForever]), findsOne);
      expect(find.textContaining(l[K.premBadgeActive]), findsNothing);
    });

    testWidgets('a free family that HAD a trial is told when it ended',
        (tester) async {
      final trialEnd = now.subtract(const Duration(days: 3));
      await _pump(tester, _source(trialEndsAt: trialEnd));

      expect(_text(l[K.premBadgeFree]), findsOne);
      expect(
        _text(
            l.format(K.premExpiredTrial, [l.formatDate(trialEnd.toLocal())])),
        findsOne,
      );
    });

    testWidgets('a lapsed payer gets the paid wording, not the trial one',
        (tester) async {
      final paidEnd = now.subtract(const Duration(days: 2));
      await _pump(
        tester,
        _source(
            subscription: _subscription(
                status: 'canceled', currentPeriodEnd: paidEnd)),
      );

      expect(
        _text(
            l.format(K.premExpiredPaid, [l.formatDate(paidEnd.toLocal())])),
        findsOne,
      );
    });
  });

  // F-125: the page the "Premium ended" notice opens says what the free plan
  // keeps, what turned read-only and what was in progress.
  group('what changes on the free plan', () {
    const modules = {
      ..._billingOn,
      'feature.child_agenda': 'true',
      'feature.expenses': 'true',
      'feature.chat': 'true',
    };

    testWidgets('a free family reads the block, one line per Premium module',
        (tester) async {
      await _pump(tester, _source(settings: modules));
      final block = find.byKey(const ValueKey('free-plan-changes'));
      expect(block, findsOne);
      Finder inBlock(String text) =>
          find.descendant(of: block, matching: find.text(text));
      expect(inBlock(l[KApp.freePlanTitle]), findsOne);
      expect(inBlock(l[KApp.freePlanLead]), findsOne);
      expect(inBlock(l[KApp.freePlanStays]), findsOne);
      expect(
          inBlock(l.format(KApp.freePlanHorizon,
              [PublicSettings(modules).calendarMonthsFree])),
          findsOne);
      expect(inBlock(l[KApp.agendaFreePlanLine]), findsOne);
      expect(inBlock(l[KApp.expenseFreePlanLine]), findsOne);
      expect(inBlock(l[KApp.chatFreePlanLine]), findsOne);
    });

    testWidgets('a module that is off, or not Premium-only, has no line',
        (tester) async {
      await _pump(
          tester,
          _source(settings: {
            ..._billingOn,
            'feature.expenses': 'true',
            'expenses.premium_only': 'false',
          }));
      expect(find.byKey(const ValueKey('free-plan-changes')), findsOne);
      expect(find.text(l[KApp.expenseFreePlanLine]), findsNothing);
      expect(find.text(l[KApp.agendaFreePlanLine]), findsNothing);
      expect(find.text(l[KApp.chatFreePlanLine]), findsNothing);
    });

    testWidgets('a Premium family has no such block', (tester) async {
      await _pump(tester, _source(plan: 'premium', settings: modules));
      expect(find.byKey(const ValueKey('free-plan-changes')), findsNothing);
    });
  });

  group('state machine', () {
    testWidgets('billing off shows the F-32 waitlist, whatever else is true',
        (tester) async {
      await _pump(
        tester,
        _source(
          settings: const {'billing.enabled': 'false'},
          subscription: _subscription(status: 'active'),
        ),
      );

      expect(_text(l[K.premInterestWant]), findsOne);
      expect(_text(l[K.premInterestHint]), findsOne);
      // No management surface while the switch is off.
      expect(_text(l[K.premCancelButton]), findsNothing);
    });

    testWidgets('the waitlist button registers interest and flips to done',
        (tester) async {
      final ds = _source(settings: const {'billing.enabled': 'false'});
      await _pump(tester, ds);

      await tester.tap(_text(l[K.premInterestWant]));
      await tester.pumpAndSettle();

      expect(ds.registeredInterest, ['family']);
      expect(_text(l[K.premInterestDone]), findsOne);
    });

    testWidgets('an active subscription shows cycle, price and renewal',
        (tester) async {
      final renews = now.add(const Duration(days: 20));
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
              status: 'active', priceCents: 549, currentPeriodEnd: renews),
        ),
      );

      expect(
        _text(l.format(K.premActiveStatus,
            [l[K.premCycleMonthly], 'R\$ 5,49'])),
        findsOne,
      );
      expect(
        _text(
            l.format(K.premActiveRenews, [l.formatDate(renews.toLocal())])),
        findsOne,
      );
    });

    testWidgets('cancel asks first, promises the paid time, then calls',
        (tester) async {
      final paidEnd = now.add(const Duration(days: 20));
      final ds = _source(
        plan: 'premium',
        subscription:
            _subscription(status: 'active', currentPeriodEnd: paidEnd),
      );
      await _pump(tester, ds);

      await tester.tap(_text(l[K.premCancelButton]));
      await tester.pumpAndSettle();
      expect(
        _text(l.format(
            K.premCancelWarningUntil, [l.formatDate(paidEnd.toLocal())])),
        findsOne,
      );
      expect(ds.cancelCalls, 0);

      await tester.tap(_text(l[K.premCancelConfirm]));
      await tester.pump();
      expect(ds.cancelCalls, 1);
      expect(_text(l[K.famSubscriptionCancelled]), findsOne);
    });

    testWidgets('a non-admin never sees the cancel button', (tester) async {
      await _pump(
        tester,
        _source(
          plan: 'premium',
          members: const [_plain, _admin],
          subscription: _subscription(status: 'active'),
        ),
      );

      expect(_text(l[K.premCancelButton]), findsNothing);
    });

    testWidgets('overdue inside the window promises access until the deadline',
        (tester) async {
      final since = now.subtract(const Duration(days: 2));
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription:
              _subscription(status: 'overdue', overdueSince: since),
        ),
      );

      final deadline = since.add(const Duration(days: 7));
      expect(
        _text(
            l.format(K.premOverdueInGrace, [l.formatDate(deadline.toLocal())])),
        findsOne,
      );
    });

    testWidgets('overdue past the window stops promising access',
        (tester) async {
      // The cron already downgraded; the status stays 'overdue' so a late
      // payment still reactivates, and the old copy would be a lie.
      final since = now.subtract(const Duration(days: 30));
      await _pump(
        tester,
        _source(
            subscription:
                _subscription(status: 'overdue', overdueSince: since)),
      );

      final deadline = since.add(const Duration(days: 7));
      expect(
        _text(l.format(
            K.premOverdueGraceEnded, [l.formatDate(deadline.toLocal())])),
        findsOne,
      );
    });

    testWidgets('scheduled says nothing was charged and when it will be',
        (tester) async {
      final dueAt = now.add(const Duration(days: 9));
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
            status: 'scheduled',
            currentPeriodEnd: dueAt,
            billingType: 'PIX',
            priceCents: 549,
          ),
        ),
      );

      expect(_text(l[K.premScheduledStatus]), findsOne);
      expect(
        _text(l.format(K.premScheduledDetailMethod, [
          l.formatDate(dueAt.toLocal()),
          'R\$ 5,49',
          l[K.premCycleMonthly],
          l[K.premMethodPix],
        ])),
        findsOne,
      );
    });
  });

  group('offer — canceled but still paid', () {
    testWidgets('states the date and that renewing is additive',
        (tester) async {
      final paidUntilDate = now.add(const Duration(days: 20));
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
              status: 'canceled', currentPeriodEnd: paidUntilDate),
        ),
      );

      // The QA regression: this family must NOT land on premiumForever, which
      // would hide both the date and the way back.
      expect(
        _text(l.format(
            K.premPaidUntilPeriod, [l.formatDate(paidUntilDate.toLocal())])),
        findsOne,
      );
      expect(_text(l[K.premBadgeForever]), findsNothing);
    });

    testWidgets('an avulso row gets the no-recurrence wording', (tester) async {
      final paidUntilDate = now.add(const Duration(days: 20));
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
            status: 'canceled',
            currentPeriodEnd: paidUntilDate,
            singleCharge: true,
          ),
        ),
      );

      expect(
        _text(l.format(
            K.premPaidUntilAvulso, [l.formatDate(paidUntilDate.toLocal())])),
        findsOne,
      );
    });

    testWidgets('the near lapse is announced next to the way back',
        (tester) async {
      final paidUntilDate = now.add(const Duration(days: 3));
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
            status: 'canceled',
            currentPeriodEnd: paidUntilDate,
            billingType: 'PIX',
            externalCustomerId: 'cus_1',
          ),
        ),
      );

      expect(_text(l.format(K.premExpiringSoonMany, [3])), findsOne);
      expect(_text(l[K.premReactivateButton]), findsOne);
    });

    testWidgets('F-42: Pix gets the way back with the date-and-method hint',
        (tester) async {
      final paidUntilDate = now.add(const Duration(days: 20));
      final ds = _source(
        plan: 'premium',
        subscription: _subscription(
          status: 'canceled',
          currentPeriodEnd: paidUntilDate,
          billingType: 'PIX',
          externalCustomerId: 'cus_1',
        ),
      );
      await _pump(tester, ds);

      expect(
        _text(l.format(K.premReactivateHintMethodDate, [
          'R\$ 5,49',
          l[K.premCycleMonthly],
          l[K.premMethodPix],
          l.formatDate(paidUntilDate.toLocal()),
        ])),
        findsOne,
      );
      // U-46: the way back is the cheaper choice and keeps the ONE filled
      // button — the new-subscription CTA steps down to the tonal fill.
      expect(_subscribeFill(tester), _scheme(tester).secondaryContainer);

      await tester.tap(_text(l[K.premReactivateButton]));
      await tester.pumpAndSettle();
      expect(ds.reactivateCalls, 1);
    });

    testWidgets('F-42: a card family is never offered the way back',
        (tester) async {
      // Resuming an auto-debit needs a token the hosted flow never holds, and
      // the server would refuse — so the button must not exist.
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
            status: 'canceled',
            currentPeriodEnd: now.add(const Duration(days: 20)),
            billingType: 'CREDIT_CARD',
            externalCustomerId: 'cus_1',
          ),
        ),
      );

      expect(_text(l[K.premReactivateButton]), findsNothing);
    });

    testWidgets('a refusal shows the SERVER text, not a generic one',
        (tester) async {
      final ds = _source(
        plan: 'premium',
        subscription: _subscription(
          status: 'canceled',
          currentPeriodEnd: now.add(const Duration(days: 20)),
          billingType: 'PIX',
          externalCustomerId: 'cus_1',
        ),
      )..throwOnBillingAction =
          const BillingRefused('Sua assinatura tinha cartão; refaça a compra.');
      await _pump(tester, ds);

      await tester.tap(_text(l[K.premReactivateButton]));
      await tester.pumpAndSettle();

      expect(_text('Sua assinatura tinha cartão; refaça a compra.'),
          findsOne);
    });

    testWidgets('a member who is not admin is told who can pay — by name '
        '(F-102)', (tester) async {
      await _pump(tester, _source(members: const [_plain, _admin]));

      expect(_text(l.format(KApp.premAdminNamedOne, ['Ana'])), findsOne);
      expect(_text(l[K.premAdminOnly]), findsNothing);
      expect(find.byKey(FamilyPlanScreen.askAdminKey), findsOne);
      expect(_text(l[KApp.premAskAdmin]), findsOne);
    });

    testWidgets('F-102: "Avisar o administrador" asks once, with the gate it '
        'came from, and says who was told', (tester) async {
      final ds = _source(members: const [_plain, _admin]);
      final funnel = _Funnel();
      await _pump(tester, ds, funnel: funnel, gate: 'agenda');

      await tester.tap(find.byKey(FamilyPlanScreen.askAdminKey));
      await tester.pumpAndSettle();

      expect(ds.premiumAsks, ['agenda']);
      expect(_text(l.format(KApp.premAskAdminSent, ['Ana'])), findsOne);
      expect(
          funnel.payloads
              .where((p) => p['name'] == 'premium-ask-admin')
              .map((p) => p['data']),
          [{'gate': 'agenda'}]);
      // Once per visit on the client; the server guards the day.
      expect(
          tester
              .widget<FilledButton>(find.byKey(FamilyPlanScreen.askAdminKey))
              .onPressed,
          isNull);
    });

    testWidgets('F-102: two admins are named together, and the button is '
        'plural', (tester) async {
      const secondAdmin = Member(
          id: 3,
          fullName: 'Carla Dias',
          colorSlot: 3,
          userId: 'u3',
          isAdmin: true);
      await _pump(
          tester, _source(members: const [_plain, _admin, secondAdmin]));

      expect(_text(l.format(KApp.premAdminNamedMany, ['Ana e Carla'])),
          findsOne);
      expect(_text(l[KApp.premAskAdmins]), findsOne);
    });

    testWidgets('F-102: the server\'s refusal (one a day) is shown in its own '
        'words', (tester) async {
      final ds = _source(members: const [_plain, _admin])
        ..throwOnPremiumAsk = Exception(
            '{"code":"P0001","message":"Você já pediu o Premium hoje. Dá para '
            'pedir de novo amanhã."}');
      await _pump(tester, ds);

      await tester.tap(find.byKey(FamilyPlanScreen.askAdminKey));
      await tester.pumpAndSettle();

      expect(find.textContaining('já pediu o Premium hoje'), findsOne);
      expect(ds.premiumAsks, isEmpty);
    });

    testWidgets('F-46: paying during the trial starts the cycle at trial end',
        (tester) async {
      final trialEnd = now.add(const Duration(days: 10));
      await _pump(tester, _source(trialEndsAt: trialEnd));

      expect(
        _text(
            l.format(K.premTrialAdditive, [l.formatDate(trialEnd.toLocal())])),
        findsOne,
      );
    });
  });

  group('store channel (T-38)', () {
    testWidgets('the offer collapses into the neutral note — no price, no link',
        (tester) async {
      await _pump(tester, _source(), store: true);

      expect(_text(l[K.premStoreNote]), findsOne);
      // Nothing that steers to an external purchase, and no price anywhere in
      // the offer: this is what keeps the Play listing compliant.
      expect(_text(l[K.premReactivateButton]), findsNothing);
      expect(find.textContaining('R\$'), findsNothing);
    });

    testWidgets('a store family still learns until when it is covered',
        (tester) async {
      final paidUntilDate = now.add(const Duration(days: 20));
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
              status: 'canceled', currentPeriodEnd: paidUntilDate),
        ),
        store: true,
      );

      expect(
        _text(l.format(K.premStorePaidUntilPeriod,
            [l.formatDate(paidUntilDate.toLocal())])),
        findsOne,
      );
    });

    testWidgets('a store family on trial sees the trial end, no CTA',
        (tester) async {
      final trialEnd = now.add(const Duration(days: 8));
      await _pump(tester, _source(trialEndsAt: trialEnd), store: true);

      expect(
        _text(l.format(
            K.premStoreTrialUntil, [l.formatDate(trialEnd.toLocal())])),
        findsOne,
      );
      expect(_text(l[K.premTrialAdditive]), findsNothing);
    });
  });

  group('checkout rails (web) — U-46, one decision at a time', () {
    testWidgets('annual opens the offer: big price, per-month line, badge',
        (tester) async {
      await _pump(tester, _source());

      expect(_text(l.format(K.premPriceAnnual, ['R\$ 54,90'])), findsOne);
      // 5490 / 12 = 457.5 → rounded UP: the claim never understates.
      expect(_text(l.format(K.premPriceEquivalent, ['R\$ 4,58'])), findsOne);
      // Derived from the prices (10 × monthly), not typed into a string.
      expect(_text(l.format(K.premFreeMonthsMany, [2])), findsOne);
      expect(_text(l.format(K.premPriceMonthly, ['R\$ 5,49'])), findsNothing);
    });

    testWidgets('exactly ONE filled button, and it is the brand primary',
        (tester) async {
      await _pump(tester, _source());

      expect(
          find.descendant(of: _offer, matching: find.byType(FilledButton)),
          findsOne);
      expect(_subscribeFill(tester), _scheme(tester).primary);
      expect(
          find.descendant(of: _offer, matching: find.byType(OutlinedButton)),
          findsOne);
    });

    testWidgets('the subscribe CTA follows the picker: annual, then monthly',
        (tester) async {
      final ds = _source();
      final funnel = _Funnel();
      final opened = <String>[];
      await _pump(tester, ds, funnel: funnel, opened: opened);

      await tester.tap(_subscribe);
      await tester.pumpAndSettle();
      expect(ds.checkouts, [(action: 'checkout', cycle: 'annual')]);
      expect(opened, ['https://pagamento.example/abc']);
      expect(funnel.dataOf('premium-checkout-start'),
          {'channel': 'web', 'cycle': 'annual', 'mode': 'recurring'});

      await tester.tap(_text(l[K.premPickMonthly]));
      await tester.pumpAndSettle();
      // The card changed with the choice: monthly price, no annual facts.
      expect(_text(l.format(K.premPriceMonthly, ['R\$ 5,49'])), findsOne);
      expect(_text(l.format(K.premPriceAnnual, ['R\$ 54,90'])), findsNothing);
      expect(_text(l.format(K.premFreeMonthsMany, [2])), findsNothing);
      expect(find.textContaining(stripRichText(l[K.premPriceEquivalent]
              .replaceAll('{0}', '')
              .trim())),
          findsNothing);

      await tester.tap(_subscribe);
      await tester.pumpAndSettle();
      expect(ds.checkouts.last, (action: 'checkout', cycle: 'monthly'));
    });

    testWidgets('F-48: the Pix path is a different mode, same cycle',
        (tester) async {
      final ds = _source();
      final funnel = _Funnel();
      await _pump(tester, ds, funnel: funnel);

      // The secondary button quotes the selected cycle's price...
      expect(_text(l.format(K.premAvulsoButton, ['R\$ 54,90'])), findsOne);
      await tester.tap(_avulso);
      await tester.pumpAndSettle();
      expect(ds.checkouts, [(action: 'avulso', cycle: 'annual')]);
      expect(funnel.dataOf('premium-checkout-start'),
          {'channel': 'web', 'cycle': 'annual', 'mode': 'avulso'});

      // ...and follows the picker like the primary does.
      await tester.tap(_text(l[K.premPickMonthly]));
      await tester.pumpAndSettle();
      expect(_text(l.format(K.premAvulsoButton, ['R\$ 5,49'])), findsOne);
      await tester.tap(_avulso);
      await tester.pumpAndSettle();
      expect(ds.checkouts.last, (action: 'avulso', cycle: 'monthly'));
      // The no-recurrence sentence stays: the button label does not say it.
      expect(_text(l[K.premAvulsoLead]), findsOne);
    });

    testWidgets('the badge disappears when the prices stop earning it',
        (tester) async {
      // The claim is computed from app_settings — a ratio that is not a whole
      // number of months shows no badge rather than a rounded one.
      await _pump(
        tester,
        _source(settings: const {
          'billing.enabled': 'true',
          'billing.price_monthly_cents': '549',
          'billing.price_annual_cents': '5000',
          'billing.grace_days': '7',
        }),
      );

      expect(_text(l.format(K.premPriceAnnual, ['R\$ 50,00'])), findsOne);
      expect(_text(l.format(K.premFreeMonthsMany, [2])), findsNothing);
      // The roster's admin pill is an AppBadge too — scope to the card.
      expect(find.descendant(of: _priceCard, matching: find.byType(AppBadge)),
          findsNothing);
    });

    testWidgets('the 7-day guarantee is on the payment surface', (tester) async {
      // A visible mirror of Terms §10 / CDC art. 49 — same promise, same
      // channel, so it must not be reachable only from the legal page.
      await _pump(tester, _source());

      expect(
          _text(l.format(K.premGuarantee, [SupportRules.supportEmail])),
          findsOne);
      expect(_text(l[K.premPaymentHint]), findsOne);
    });

    testWidgets('F-79: the guarantee ends on the support address, both '
        'languages', (tester) async {
      // It used to stop at "É só escrever para" — a promise with no address.
      for (final language in AppLanguage.values) {
        final lang = Localization(language);
        await _pump(tester, _source(), language: language);
        final sentence = stripRichText(
            lang.format(K.premGuarantee, [SupportRules.supportEmail]));
        expect(sentence, endsWith('${SupportRules.supportEmail}.'));
        expect(find.text(sentence), findsOne);
        // The address is the support constant, never typed in the catalog.
        expect(lang[K.premGuarantee], isNot(contains('@')));
        expect(lang[K.payGuarantee], isNot(contains('@')));
      }
    });

    testWidgets('a refused checkout says what the SERVER said, and goes nowhere',
        (tester) async {
      final opened = <String>[];
      final ds = _source()
        ..throwOnBillingAction = const BillingRefused('Cobrança desativada.');
      await _pump(tester, ds, opened: opened);

      await tester.tap(_subscribe);
      await tester.pumpAndSettle();

      expect(_text('Cobrança desativada.'), findsOne);
      expect(opened, isEmpty);
    });

    testWidgets('the store channel has no checkout button at all',
        (tester) async {
      await _pump(tester, _source(), store: true);

      expect(_subscribe, findsNothing);
      expect(_avulso, findsNothing);
      expect(_priceCard, findsNothing);
    });
  });

  group('F-43 payment history', () {
    testWidgets('loads once on the first expand and lists the entries',
        (tester) async {
      final occurred = DateTime.utc(2026, 7, 15, 12);
      final ds = _source(
        plan: 'premium',
        subscription: _subscription(status: 'active'),
      )..billingHistory = [
          BillingHistoryEntry(
            occurredAt: occurred,
            category: 'payment',
            amount: 54.90,
            billingType: 'PIX',
          ),
        ];
      await _pump(tester, ds);

      await tester.tap(_text(l[K.premHistoryToggle]));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
            '${l.formatDate(occurred.toLocal())} · ${l[K.premHistoryPayment]}'),
        findsOne,
      );
      // The amount arrives as a decimal; rounding it wrong prints R$ 54,89.
      // (The subscription's own price line shows R$ 5,49, so this also pins
      // that the row states the ENTRY's amount, not the plan's.)
      expect(find.textContaining('R\$ 54,90'), findsOne);
      expect(ds.billingHistoryFetches, 1);

      // Collapsing and expanding again reads the cache, not the RPC.
      await tester.tap(_text(l[K.premHistoryToggle]));
      await tester.pumpAndSettle();
      await tester.tap(_text(l[K.premHistoryToggle]));
      await tester.pumpAndSettle();
      expect(ds.billingHistoryFetches, 1);
    });

    testWidgets('U-49: the open/closed state is a chevron, not a glyph in the '
        'label', (tester) async {
      final ds = _source(
        plan: 'premium',
        subscription: _subscription(status: 'active'),
      );
      await _pump(tester, ds);

      expect(find.textContaining('▸'), findsNothing);
      expect(find.textContaining('▾'), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsOne);

      await tester.tap(_text(l[K.premHistoryToggle]));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.expand_more), findsOne);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('a failed load closes the panel and says so', (tester) async {
      final ds = _source(
        plan: 'premium',
        subscription: _subscription(status: 'active'),
      )..throwOnBillingHistory = Exception('boom');
      await _pump(tester, ds);

      await tester.tap(_text(l[K.premHistoryToggle]));
      await tester.pumpAndSettle();

      expect(_text(l[K.famBillingHistoryLoadFailed]), findsOne);
      expect(_text(l[K.premHistoryEmpty]), findsNothing);
    });

    testWidgets('a family with no subscription has no ledger to offer',
        (tester) async {
      await _pump(tester, _source());

      expect(find.textContaining(l[K.premHistoryToggle]), findsNothing);
    });

    testWidgets('a non-admin never sees the toggle — the RPC would refuse',
        (tester) async {
      await _pump(
        tester,
        _source(
          plan: 'premium',
          members: const [_plain, _admin],
          subscription: _subscription(status: 'active'),
        ),
      );

      expect(find.textContaining(l[K.premHistoryToggle]), findsNothing);
    });
  });

  group('F-79 — the decision above the list', () {
    final benefits = find.byKey(const ValueKey('premium-benefits'));
    double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

    testWidgets('an admin on the web rail meets "Assinar" before the benefits',
        (tester) async {
      await _pump(tester, _source());

      expect(benefits, findsOne);
      expect(top(tester, _priceCard), lessThan(top(tester, benefits)));
      expect(top(tester, _subscribe), lessThan(top(tester, benefits)));
      // The one line of value stays above the button...
      expect(top(tester, _text(l[K.premIntroOffer])),
          lessThan(top(tester, _subscribe)));
      // ...and the rest of the payment surface follows the list, with the
      // free-essentials sentence between them. Nothing was dropped.
      expect(top(tester, _text(l[K.premIntro])),
          greaterThan(top(tester, benefits)));
      expect(top(tester, _avulso), greaterThan(top(tester, benefits)));
      expect(
          top(tester,
              _text(l.format(K.premGuarantee, [SupportRules.supportEmail]))),
          greaterThan(top(tester, _avulso)));
    });

    testWidgets('the trial line sits right under "Assinar", same sentence',
        (tester) async {
      final trialEnd = now.add(const Duration(days: 10));
      await _pump(tester, _source(trialEndsAt: trialEnd));

      final trial = _text(
          l.format(K.premTrialAdditive, [l.formatDate(trialEnd.toLocal())]));
      expect(trial, findsOne);
      expect(top(tester, trial), greaterThan(top(tester, _subscribe)));
      expect(top(tester, trial), lessThan(top(tester, benefits)));
    });

    testWidgets('the F-42 way back still leads, above the list', (tester) async {
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(
            status: 'canceled',
            currentPeriodEnd: now.add(const Duration(days: 20)),
            billingType: 'PIX',
            externalCustomerId: 'cus_1',
          ),
        ),
      );

      final back = _text(l[K.premReactivateButton]);
      expect(back, findsOne);
      expect(top(tester, back), lessThan(top(tester, _subscribe)));
      expect(top(tester, _subscribe), lessThan(top(tester, benefits)));
    });

    testWidgets('a member who cannot pay reads the note first, no price',
        (tester) async {
      await _pump(tester, _source(members: const [_plain, _admin]));

      expect(top(tester, _text(l.format(KApp.premAdminNamedOne, ['Ana']))),
          lessThan(top(tester, benefits)));
      expect(_priceCard, findsNothing);
      expect(_avulso, findsNothing);
    });

    testWidgets('a store build with nothing on sale keeps the note after the '
        'list', (tester) async {
      await _pump(tester, _source(), store: true);

      expect(top(tester, _text(l[K.premStoreNote])),
          greaterThan(top(tester, benefits)));
    });

    testWidgets('every other state keeps the old order', (tester) async {
      await _pump(tester,
          _source(plan: 'premium', subscription: _subscription()));

      expect(top(tester, _text(l[K.premIntro])),
          lessThan(top(tester, benefits)));
    });
  });

  group('funnel (T-37)', () {
    // U-35: "visit" is a visit to THIS page — the roster no longer counts.
    testWidgets('the paywall view fires once per visit, only on the offer',
        (tester) async {
      final funnel = _Funnel();
      await _pump(tester, _source(), funnel: funnel);

      expect(funnel.count('premium-paywall-view'), 1);
      // F-79: same name, same moment — plus who saw it.
      expect(funnel.dataOf('premium-paywall-view'),
          {'channel': 'web', 'admin': true, 'buyable': true});

      // A reload within the same visit must not count again.
      await tester.drag(find.byType(RefreshIndicator), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(funnel.count('premium-paywall-view'), 1);
    });

    testWidgets('an active subscriber is not a paywall view', (tester) async {
      final funnel = _Funnel();
      await _pump(
        tester,
        _source(plan: 'premium', subscription: _subscription(status: 'active')),
        funnel: funnel,
      );

      expect(funnel.count('premium-paywall-view'), 0);
    });

    testWidgets('the store cohort is tagged as store, not web', (tester) async {
      // This dimension is the whole reason the funnel exists: it is what tells
      // the store cohort apart from the web one.
      final funnel = _Funnel();
      await _pump(tester, _source(), funnel: funnel, store: true);

      // F-79: no store rail on this build — the note only, nothing to buy.
      expect(funnel.dataOf('premium-paywall-view'),
          {'channel': 'store', 'admin': true, 'buyable': false});
    });

    testWidgets('F-79: a member who cannot pay is still a view, not a buyer',
        (tester) async {
      final funnel = _Funnel();
      await _pump(tester, _source(members: const [_plain, _admin]),
          funnel: funnel);

      expect(funnel.count('premium-paywall-view'), 1);
      expect(funnel.dataOf('premium-paywall-view'),
          {'channel': 'web', 'admin': false, 'buyable': false});
    });
  });

  group('U-13', () {
    testWidgets('an English session reads the section in English',
        (tester) async {
      final english = Localization(AppLanguage.en);
      await _pump(tester, _source(plan: 'premium'),
          language: AppLanguage.en);

      expect(_text(english[K.premBadgeForever]), findsOne);
      expect(_text(l[K.premBadgeForever]), findsNothing);
    });

    testWidgets('the price stays Brazilian in an English session',
        (tester) async {
      // The amount is charged in reais; swapping the separator is how someone
      // misreads what they owe (U-24 does not reach the billing surface).
      await _pump(
        tester,
        _source(
          plan: 'premium',
          subscription: _subscription(status: 'active', priceCents: 5490),
        ),
        language: AppLanguage.en,
      );

      expect(find.textContaining('R\$ 54,90'), findsOne);
    });
  });

  group('U-57 — the feature list states the live numbers', () {
    testWidgets('the seed reads as before', (tester) async {
      await _pump(tester, _source());

      expect(_text(l.format(K.premFeatureCaregivers, [2])), findsOne);
      expect(_text(l.format(K.premFeatureHorizon, [6])), findsOne);
      expect(l.format(K.premFeatureHorizon, [6]), 'Planejar além de 6 meses à frente');
    });

    testWidgets('an operator edit reaches the sentence with no rebuild',
        (tester) async {
      await _pump(
          tester,
          _source(settings: const {
            ..._billingOn,
            'free_caregivers': '3',
            'calendar_months_free': '9',
          }));

      expect(_text('Mais de 3 responsáveis na família'), findsOne);
      expect(_text('Planejar além de 9 meses à frente'), findsOne);
    });
  });
}
