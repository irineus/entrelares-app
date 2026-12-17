// The Família page: roster, rename, invitations and the F-37 seat arithmetic.
//
// The seat rules are the interesting part, and they are asymmetric on purpose:
// a PENDING invitation holds a seat (so a family cannot invite its way past the
// cap), a DEPARTED member does not, and the invitation list is only fetched
// while a seat is free — which is also why the arithmetic reads an empty list
// at the cap without that being a bug.
import 'dart:convert';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/family_invitation.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/role.dart';
import 'package:entrelares_db_contracts/models/subscription.dart';
import 'package:entrelares_app/screens/family_screen.dart';
import 'package:entrelares_app/widgets/invite_help_sheet.dart';
import 'package:entrelares_app/widgets/role_picker.dart';
import 'package:entrelares_app/services/admin_mode.dart';
import 'package:entrelares_app/services/analytics_service.dart';
import 'package:entrelares_app/services/sudo_service.dart';
import 'package:entrelares_app/widgets/app_l10n.dart';
import 'package:entrelares_app/widgets/ui/ui.dart';

import 'calendar_slice_test.dart' show FakeCustodyDataSource;

const roleMother = Role(id: 1, roleName: 'mother');
const roleFather = Role(id: 2, roleName: 'father');
const roleCustom =
    Role(id: 90, roleName: 'Vovó Coruja', familyId: 7, emoji: '🦉');

const admin = Member(
  id: 1,
  fullName: 'Ana Souza',
  colorSlot: 1,
  userId: 'u1',
  isAdmin: true,
  roleId: 1,
  email: 'ana@example.com',
);
const plain = Member(
  id: 2,
  fullName: 'Bruno Lima',
  colorSlot: 2,
  userId: 'u2',
  roleId: 2,
  email: 'bruno@example.com',
);
const departed = Member(
  id: 3,
  fullName: 'Carla Dias',
  colorSlot: 3,
  userId: 'u3',
  leftAt: '2026-07-01T00:00:00Z',
  roleId: 2,
  email: 'carla@example.com',
);

/// F-56: no account yet — `user_id` null, `left_at` null. Holds a seat and a
/// colour; the card says so and offers the admin's two moves.
const pending = Member(
  id: 6,
  fullName: 'Eva Pendente',
  colorSlot: 3,
  roleId: 2,
);

FamilyInvitation pendingInvite({
  int id = 10,
  String email = 'vovo@example.com',
  int? profileId,
  bool emailSent = true,
}) =>
    FamilyInvitation(
      id: id,
      email: email,
      roleId: 1,
      token: '11111111-2222-3333-4444-555555555555',
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 5)),
      profileId: profileId,
      // F-101: the fixture's e-mail LEFT unless a test says otherwise.
      emailSentAt: emailSent ? DateTime.now().toUtc() : null,
    );

/// F-56: the form names the person before anything else.
Future<void> enterInviteName(WidgetTester tester, Localization l,
    [String name = 'Vovó Lurdes']) async {
  await tester.enterText(
      find.widgetWithText(TextField, l[KApp.famInviteName]), name);
  await tester.pumpAndSettle();
}

FamilyInvitation expiredInvite({int id = 11}) => FamilyInvitation(
      id: id,
      email: 'antigo@example.com',
      roleId: 1,
      token: '22222222-2222-3333-4444-555555555555',
      expiresAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );

/// U-70: every "Compartilhar" opens the composer; its pinned "Compartilhar"
/// is what reaches the system share sheet.
Future<void> shareFromComposer(WidgetTester tester, Localization l) async {
  final share = find.descendant(
      of: find.byType(InviteHelpSheet),
      matching: find.widgetWithText(FilledButton, l[KApp.commonShare]));
  expect(share, findsOne, reason: 'the composer is open');
  await tester.tap(share);
  await tester.pumpAndSettle();
}

/// U-47: opens a card's ⋮ and waits for the menu.
Future<void> openMenu(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// U-47: a LABELLED button — what "a button inside a tappable tile" and "at
/// most two visible buttons per card" count. The ⋮ is an `IconButton`, which
/// Material 3 also builds on `ButtonStyleButton`, so the type alone would
/// count the overflow as a button; these four are the ones with a word on
/// them.
final labelledButton = find.byWidgetPredicate((w) =>
    w is TextButton || w is FilledButton || w is OutlinedButton ||
    w is ElevatedButton);

FakeCustodyDataSource source({
  List<Member> members = const [admin, plain],
  List<FamilyInvitation> invitations = const [],
  String plan = 'free',
  Map<String, String> settings = const {},
  Member? me,
}) {
  final ds = FakeCustodyDataSource(members: members, days: [])
    ..family = Family(id: 7, name: 'Souza', plan: plan)
    ..roles = const [roleMother, roleFather, roleCustom]
    ..invitations = invitations
    ..publicSettings = settings;
  return ds;
}

Future<void> pumpFamily(
  WidgetTester tester,
  FakeCustodyDataSource ds, {
  AdminMode? adminMode,
  AppLanguage language = AppLanguage.ptBr,
  VoidCallback? onOpenCustomRoles,
  VoidCallback? onOpenPlan,
  VoidCallback? onOpenAdminMode,
  VoidCallback? onOpenDeletion,
  AnalyticsService? analytics,
  Future<void> Function(String message)? onShareInvite,
  void Function(Member member, bool isOwn)? onOpenProfile,
  VoidCallback? onOpenChildren,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(AppL10n(
    l: Localization(language),
    setLanguage: (_) async {},
    child: MaterialApp(
      home: FamilyScreen(
        dataSource: ds,
        adminMode: adminMode ?? AdminMode(),
        sudo: SudoService(ds),
        onOpenCustomRoles: onOpenCustomRoles,
        onOpenPlan: onOpenPlan,
        onOpenAdminMode: onOpenAdminMode,
        onOpenDeletion: onOpenDeletion,
        analytics: analytics,
        // U-70: the screen hands the PNG too; these tests read the text.
        onShareInvite: onShareInvite == null
            ? null
            : (message, {image}) => onShareInvite(message),
        onOpenProfile: onOpenProfile,
        onOpenChildren: onOpenChildren,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// The funnel events the roster fires, captured through the REAL service so
/// the props travel exactly as they would in production.
class FakeFunnel {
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

  Map<String, dynamic>? dataOf(String name) {
    for (final payload in payloads) {
      if (payload['name'] == name) return payload['data'] as Map<String, dynamic>?;
    }
    return null;
  }

  int count(String name) => payloads.where((p) => p['name'] == name).length;
}

const _billingOn = {
  'billing.enabled': 'true',
  'billing.price_monthly_cents': '549',
  'billing.price_annual_cents': '5490',
  'billing.grace_days': '7',
};

/// U-57: the free-cap sentence as the screen formats it — the count is the
/// live `free_caregivers`, the ordinal the next seat.
String capNotice(Localization l, [int free = 2]) =>
    l.format(K.famFreeCapNotice, [free, l.ordinal(free + 1)]);

void main() {
  final l = Localization(AppLanguage.ptBr);

  group('roster', () {
    testWidgets('lists members with the role label and the admin badge',
        (tester) async {
      await pumpFamily(tester, source());

      // U-28: the name owns ONE line and carries the "(você)" mark inline —
      // as two widgets sharing the row with the badges, a full legal name came
      // out four lines tall on the admin's card.
      expect(find.text('Ana Souza ${l[K.famYou]}'), findsOne);
      expect(find.text('Bruno Lima'), findsOne);
      expect(find.text('Mãe'), findsOne);
      expect(find.text('Pai'), findsOne);
      expect(find.text(l[K.famAdminBadge]), findsOne);
    });

    testWidgets('a departed member keeps their card, marked "Saiu"',
        (tester) async {
      await pumpFamily(tester, source(members: [admin, plain, departed]));

      expect(find.text('Carla Dias'), findsOne);
      expect(find.text(l[K.famLeftBadge]), findsOne);
    });

    testWidgets('a custom role renders raw, with its emoji', (tester) async {
      const withCustom = Member(
          id: 4, fullName: 'Dora Melo', userId: 'u4', roleId: 90);
      await pumpFamily(tester, source(members: [admin, withCustom]));

      expect(find.text('🦉 Vovó Coruja'), findsOne);
    });
  });

  group('rename', () {
    testWidgets('an admin sees the pencil', (tester) async {
      await pumpFamily(tester, source());

      expect(find.byIcon(Icons.edit_outlined), findsOne);
    });

    testWidgets('a non-admin does not', (tester) async {
      // The fake reports the FIRST member as "me", so ordering picks the
      // signed-in profile.
      final nonAdmin =
          FakeCustodyDataSource(members: const [plain, admin], days: [])
            ..family = const Family(id: 7, name: 'Souza', plan: 'free')
            ..roles = const [roleMother, roleFather];
      await pumpFamily(tester, nonAdmin);

      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });

    testWidgets('saves a new name', (tester) async {
      final ds = source();
      await pumpFamily(tester, ds);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Souza Lima');
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(ds.renames, ['Souza Lima']);
    });

    testWidgets('an unchanged name writes nothing — no audit row for a no-op',
        (tester) async {
      final ds = source();
      await pumpFamily(tester, ds);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(ds.renames, isEmpty);
    });

    testWidgets('a blank name is refused before reaching the server',
        (tester) async {
      final ds = source();
      await pumpFamily(tester, ds);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '   ');
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(ds.renames, isEmpty);
      expect(find.text(l[K.famErrFamilyNameRequired]), findsOne);
    });
  });

  group('invitations and the F-37 cap', () {
    testWidgets('a free family at the free limit gets the notice, not a form',
        (tester) async {
      // 2 active members = the free cap.
      await pumpFamily(tester, source());

      expect(find.text(capNotice(l)), findsOne);
      expect(find.text(l[K.famSendInvite]), findsNothing);
    });

    testWidgets('U-57: the notice states the LIVE free_caregivers, not the seed',
        (tester) async {
      // An operator raised the free tier to 3: three seats (two members and a
      // placeholder) are the cap, and the sentence says so — 3, and a 4th.
      await pumpFamily(
          tester,
          source(
              members: const [admin, plain, pending],
              settings: const {'free_caregivers': '3'}));

      expect(find.text(capNotice(l, 3)), findsOne);
      expect(capNotice(l, 3), contains('3 responsáveis'));
      expect(capNotice(l, 3), contains('4º cuidador'));
    });

    testWidgets('a premium family below the hard cap gets the form',
        (tester) async {
      await pumpFamily(tester, source(plan: 'premium'));

      // F-56: with the address blank the button promises a calendar entry,
      // not an e-mail — the form is there either way.
      expect(find.text(l[KApp.famAddWithoutInvite]), findsOne);
      expect(find.text(capNotice(l)), findsNothing);
    });

    testWidgets('a PENDING invitation holds a seat', (tester) async {
      // 1 active member + 1 pending invitation = 2 seats = the free cap.
      await pumpFamily(
          tester,
          source(members: const [admin], invitations: [pendingInvite()]));

      expect(find.text(capNotice(l)), findsOne);
    });

    testWidgets('a DEPARTED member holds none', (tester) async {
      await pumpFamily(
          tester, source(members: const [admin, departed], plan: 'premium'));

      expect(find.text(l[KApp.famAddWithoutInvite]), findsOne);
    });

    testWidgets('the whole block disappears once every seat is a live member',
        (tester) async {
      const third = Member(id: 4, fullName: 'Dora', userId: 'u4', roleId: 1);
      const fourth = Member(id: 5, fullName: 'Elis', userId: 'u5', roleId: 1);
      await pumpFamily(
          tester,
          source(
              members: const [admin, plain, third, fourth], plan: 'premium'));

      expect(find.text(l[K.famInviteSection]), findsNothing);
    });

    testWidgets('a non-admin is told invitations are not theirs to send',
        (tester) async {
      final ds = FakeCustodyDataSource(members: const [plain, admin], days: [])
        ..family = const Family(id: 7, name: 'Souza', plan: 'premium')
        ..roles = const [roleMother, roleFather];
      await pumpFamily(tester, ds);

      expect(find.text(l[K.famOnlyAdminsInvite]), findsOne);
      expect(find.text(l[K.famSendInvite]), findsNothing);
    });

    testWidgets('sends an invitation and reports the mail', (tester) async {
      final ds = source(plan: 'premium');
      await pumpFamily(tester, ds);

      // F-56: the placeholder is born with the invitation, in ONE RPC.
      await enterInviteName(tester, l);
      await tester.enterText(
          find.widgetWithText(TextField, l[K.commonEmail]), 'vovo@example.com');
      // F-101: the sign-up's picker (U-44) — a chip, not a 21-item dropdown.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mãe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l[K.famSendInvite]));
      await tester.pumpAndSettle();

      expect(ds.addedPending, [
        {'fullName': 'Vovó Lurdes', 'roleId': 1, 'email': 'vovo@example.com'}
      ]);
      expect(ds.createdInvitations, isEmpty);
      expect(ds.mailedInvitations, [42]);
    });

    testWidgets('F-101: the family\'s custom role is behind "Outro…" and maps '
        'back to its id', (tester) async {
      final ds = source(plan: 'premium');
      await pumpFamily(tester, ds);

      await enterInviteName(tester, l);
      await tester.tap(find.byKey(RolePicker.otherKey));
      await tester.pumpAndSettle();
      expect(find.text(roleCustom.displayLabel(l.current)), findsOne);
      await tester.tap(find.text(roleCustom.displayLabel(l.current)));
      await tester.pumpAndSettle();
      // The chosen custom role shows as a selected chip.
      expect(find.widgetWithText(ChoiceChip, roleCustom.displayLabel(l.current)),
          findsOne);
      await tester.tap(find.text(l[KApp.famAddWithoutInvite]));
      await tester.pumpAndSettle();

      expect(ds.addedPending.single['roleId'], roleCustom.id);
    });

    testWidgets('F-101: an address that already has an account gets the way '
        'out, not the RPC\'s dead end', (tester) async {
      final ds = source(plan: 'premium')
        ..throwOnFamilyWrite =
            Exception('Este e-mail já possui cadastro no aplicativo.');
      await pumpFamily(tester, ds);

      await enterInviteName(tester, l);
      await tester.enterText(
          find.widgetWithText(TextField, l[K.commonEmail]), 'ex@example.com');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pai'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l[K.famSendInvite]));
      await tester.pumpAndSettle();

      expect(find.text(l[KApp.famInviteEmailTaken]), findsOne);
      expect(find.textContaining('já possui cadastro'), findsNothing);
    });

    testWidgets('refuses a missing name before any round-trip',
        (tester) async {
      final ds = source(plan: 'premium');
      await pumpFamily(tester, ds);

      await tester.enterText(
          find.widgetWithText(TextField, l[K.commonEmail]), 'vovo@example.com');
      await tester.pumpAndSettle(); // the button relabels on the address
      await tester.tap(find.text(l[K.famSendInvite]));
      await tester.pumpAndSettle();

      expect(find.text(l[KApp.inviteErrNameRequired]), findsOne);
      expect(ds.addedPending, isEmpty);
    });

    testWidgets('refuses inviting yourself before any round-trip',
        (tester) async {
      final ds = source(plan: 'premium');
      await pumpFamily(tester, ds);

      await enterInviteName(tester, l);
      await tester.enterText(
          find.widgetWithText(TextField, l[K.commonEmail]), 'ANA@example.com');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mãe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l[K.famSendInvite]));
      await tester.pumpAndSettle();

      expect(find.text(l[K.famErrOwnEmail]), findsOne);
      expect(ds.addedPending, isEmpty);
    });

    testWidgets('refuses a missing role with the catalogued sentence',
        (tester) async {
      final ds = source(plan: 'premium');
      await pumpFamily(tester, ds);

      await enterInviteName(tester, l);
      await tester.enterText(
          find.widgetWithText(TextField, l[K.commonEmail]), 'vovo@example.com');
      await tester.pumpAndSettle(); // the button relabels on the address
      await tester.tap(find.text(l[K.famSendInvite]));
      await tester.pumpAndSettle();

      expect(find.text(l[KApp.inviteErrRoleRequired]), findsOne);
      expect(ds.addedPending, isEmpty);
    });

    testWidgets('a pending invitation shows ONE primary (Compartilhar) and '
        'keeps copy, resend and revoke behind the ⋮ (U-47)', (tester) async {
      await pumpFamily(
          tester,
          source(
              members: const [admin],
              invitations: [pendingInvite()],
              plan: 'premium'));

      expect(find.text('vovo@example.com'), findsOne);
      expect(find.text(l[K.famInviteSentBadge]), findsOne);
      expect(find.widgetWithText(FilledButton, l[KApp.commonShare]), findsOne,
          reason: 'the native share is the card\'s one filled action');
      expect(find.text(l[K.famCopyLink]), findsNothing);
      expect(find.text(l[K.famResendInvite]), findsNothing);
      expect(find.text(l[K.famRevoke]), findsNothing);

      await openMenu(tester, FamilyScreen.invitationMenuKey(10));
      expect(find.text(l[K.famCopyLink]), findsOne);
      expect(find.text(l[K.famResendInvite]), findsOne);
      expect(find.text(l[K.famRevoke]), findsOne);
    });

    testWidgets('F-101: an invitation whose e-mail did not leave says so and '
        'keeps Compartilhar as the one action', (tester) async {
      await pumpFamily(
          tester,
          source(
              members: const [admin],
              invitations: [pendingInvite(emailSent: false)],
              plan: 'premium'));

      expect(find.text(l[KApp.famInviteEmailUnsentBadge]), findsOne);
      expect(find.text(l[K.famInviteSentBadge]), findsNothing);
      expect(find.text(l[KApp.famInviteEmailUnsentHint]), findsOne);
      expect(find.widgetWithText(FilledButton, l[KApp.commonShare]), findsOne);
    });

    testWidgets('F-63: sharing sends the sentence with the link, in the '
        "sender's language", (tester) async {
      for (final language in AppLanguage.values) {
        final shared = <String>[];
        await pumpFamily(
          tester,
          source(
              members: const [admin],
              invitations: [pendingInvite()],
              plan: 'premium'),
          language: language,
          onShareInvite: (message) async => shared.add(message),
        );
        final lang = Localization(language);

        await tester.tap(find.text(lang[KApp.commonShare]));
        await tester.pumpAndSettle();
        await shareFromComposer(tester, lang);

        // U-70: the composer's first template, in the sender's language — no
        // seat behind this fixture, so "Oi!" and the child-less wording.
        expect(shared, hasLength(1), reason: '$language');
        expect(shared.single, startsWith(lang[KApp.inviteHelpHelloAnon]),
            reason: '$language');
        expect(shared.single, contains(lang[KApp.inviteHelpMsgShortNoChild]),
            reason: '$language');
        // Close the composer before the next language pumps over it.
        await tester.tap(find.descendant(
            of: find.byType(InviteHelpSheet),
            matching: find.byTooltip(lang[K.commonClose])));
        await tester.pumpAndSettle();
        expect(
            shared.single,
            endsWith('/register?invite='
                '11111111-2222-3333-4444-555555555555'),
            reason: '$language');
      }
    });

    testWidgets('an EXPIRED invitation drops the link and explains why',
        (tester) async {
      await pumpFamily(
          tester,
          source(
              members: const [admin],
              invitations: [expiredInvite()],
              plan: 'premium'));

      expect(find.text(l[K.famInviteExpiredBadge]), findsOne);
      expect(find.text(l[K.famInviteExpiredHint]), findsOne);
      expect(find.text(l[K.famCopyLink]), findsNothing);
      // U-47 + F-101: with no link left, "Compartilhar de novo" (a new link
      // straight to the share sheet) is the primary; the menu holds the
      // plain resend and revoke — no copy or share for a dead link.
      expect(
          find.widgetWithText(FilledButton, l[KApp.famShareAgain]), findsOne);
      expect(find.text(l[KApp.commonShare]), findsNothing);
      expect(find.text(l[K.famResendInvite]), findsNothing);

      await openMenu(tester, FamilyScreen.invitationMenuKey(11));
      expect(find.text(l[K.famRevoke]), findsOne);
      expect(find.text(l[K.famResendInvite]), findsOne);
      expect(find.text(l[K.famCopyLink]), findsNothing);
      expect(find.text(l[KApp.commonShare]), findsNothing);
      expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsNWidgets(2));
    });

    testWidgets('F-101: "Compartilhar de novo" re-creates for the same address '
        'and role and hands the NEW link to the share sheet', (tester) async {
      final shared = <String>[];
      final ds = source(
          members: const [admin],
          invitations: [expiredInvite()],
          plan: 'premium');
      await pumpFamily(tester, ds,
          onShareInvite: (message) async => shared.add(message));

      await tester.tap(find.text(l[KApp.famShareAgain]));
      await tester.pumpAndSettle();
      await shareFromComposer(tester, l);

      expect(ds.createdInvitations, [
        {'email': 'antigo@example.com', 'roleId': 1, 'profileId': null}
      ]);
      expect(ds.mailedInvitations, [42]);
      expect(shared, hasLength(1));
      expect(shared.single,
          endsWith('/register?invite=renewed-0000-0000-0000-000000000042'));
      expect(shared.single, startsWith(l[KApp.inviteHelpHelloAnon]));
    });

    testWidgets('the plain resend (behind the ⋮) re-creates and mails only',
        (tester) async {
      final ds = source(
          members: const [admin],
          invitations: [expiredInvite()],
          plan: 'premium');
      await pumpFamily(tester, ds);

      await openMenu(tester, FamilyScreen.invitationMenuKey(11));
      await tester.tap(find.text(l[K.famResendInvite]));
      await tester.pumpAndSettle();

      expect(ds.createdInvitations, [
        {'email': 'antigo@example.com', 'roleId': 1, 'profileId': null}
      ]);
    });

    testWidgets('revoking asks first (U-47), then calls the RPC',
        (tester) async {
      final ds = source(
          members: const [admin],
          invitations: [pendingInvite()],
          plan: 'premium');
      await pumpFamily(tester, ds);

      await openMenu(tester, FamilyScreen.invitationMenuKey(10));
      await tester.tap(find.text(l[K.famRevoke]));
      await tester.pumpAndSettle();

      // The question is a sheet of the app's own shape (U-38): the frame,
      // with the question in the pinned row's place.
      expect(find.byType(AppSheetFrame), findsOne);
      expect(find.byKey(AppSheetFrame.confirmationKey), findsOne);
      expect(find.text(l[KApp.famRevokeTitle]), findsOne);
      expect(find.text(l.format(KApp.famRevokeConfirm, ['vovo@example.com'])),
          findsOne);
      expect(ds.revokedInvitations, isEmpty, reason: 'nothing before the answer');

      // The menu is closed, so the "Revogar" left is the sheet's danger yes.
      await tester.tap(find.text(l[K.famRevoke]).last);
      await tester.pumpAndSettle();

      expect(ds.revokedInvitations, [10]);
      expect(find.byType(AppSheetFrame), findsNothing);
    });

    testWidgets('"Cancelar" on the revoke question revokes nothing (U-47)',
        (tester) async {
      final ds = source(
          members: const [admin],
          invitations: [pendingInvite()],
          plan: 'premium');
      await pumpFamily(tester, ds);

      await openMenu(tester, FamilyScreen.invitationMenuKey(10));
      await tester.tap(find.text(l[K.famRevoke]));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l[K.commonCancel]));
      await tester.pumpAndSettle();

      expect(ds.revokedInvitations, isEmpty);
      expect(find.byType(AppSheetFrame), findsNothing);
      expect(find.text('vovo@example.com'), findsOne, reason: 'card intact');
    });

    testWidgets('a placeholder\'s revoke question names the person, not the '
        'address (U-47)', (tester) async {
      await pumpFamily(
          tester,
          source(
              members: const [admin, pending],
              invitations: [
                pendingInvite(profileId: 6, email: 'eva@example.com')
              ],
              plan: 'premium'));

      await openMenu(tester, FamilyScreen.invitationMenuKey(10));
      await tester.tap(find.text(l[K.famRevoke]));
      await tester.pumpAndSettle();

      expect(find.text(l.format(KApp.famRevokeConfirm, ['Eva Pendente'])),
          findsOne);
    });

    testWidgets('the server\'s own cap refusal is shown verbatim',
        (tester) async {
      final ds = source(plan: 'premium')
        ..throwOnFamilyWrite = Exception(
            '{"code":"23514","message":"Esta família já atingiu o limite de 4 '
            'responsáveis (contando convites pendentes)."}');
      await pumpFamily(tester, ds);

      await enterInviteName(tester, l);
      await tester.enterText(
          find.widgetWithText(TextField, l[K.commonEmail]), 'vovo@example.com');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mãe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l[K.famSendInvite]));
      await tester.pumpAndSettle();

      expect(find.textContaining('já atingiu o limite de 4'), findsOne);
    });
  });

  group('F-56 pending member', () {
    testWidgets('holds a seat, wears its colour, and the card offers the '
        'admin\'s two moves', (tester) async {
      // 1 active + 1 pending = 2 seats = the free cap.
      await pumpFamily(tester, source(members: const [admin, pending]));

      expect(find.text('Eva Pendente'), findsOne);
      expect(find.text(l[KApp.famPendingBadge]), findsOne);
      expect(find.text(l[KApp.famPendingHint]), findsOne);
      expect(find.text(l[K.famLeftBadge]), findsNothing);
      expect(find.text(capNotice(l)), findsOne);

      // U-47: the two moves are behind the card's ⋮, not buttons in the tile.
      expect(find.text(l[KApp.famPendingInvite]), findsNothing);
      expect(find.text(l[KApp.famPendingRemove]), findsNothing);
      expect(find.byKey(FamilyScreen.memberMenuKey(6)), findsOne);
      await openMenu(tester, FamilyScreen.memberMenuKey(6));
      expect(find.text(l[KApp.famPendingInvite]), findsOne);
      expect(find.text(l[KApp.famPendingRemove]), findsOne);
    });

    testWidgets('a non-admin sees the badge but no moves', (tester) async {
      final ds = FakeCustodyDataSource(
          members: const [plain, admin, pending], days: [])
        ..family = const Family(id: 7, name: 'Souza', plan: 'premium')
        ..roles = const [roleMother, roleFather];
      await pumpFamily(tester, ds);

      expect(find.text(l[KApp.famPendingBadge]), findsOne);
      expect(find.text(l[KApp.famPendingInvite]), findsNothing);
      expect(find.text(l[KApp.famPendingRemove]), findsNothing);
      expect(find.byKey(FamilyScreen.memberMenuKey(6)), findsNothing,
          reason: 'U-47: no menu for a reader who has no moves');
    });

    testWidgets('without an e-mail the form adds to the calendar and sends '
        'nothing', (tester) async {
      final ds = source(plan: 'premium');
      await pumpFamily(tester, ds);

      // The button says what will happen while the address is blank.
      expect(find.text(l[KApp.famAddWithoutInvite]), findsOne);
      expect(find.text(l[K.famSendInvite]), findsNothing);

      await enterInviteName(tester, l);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mãe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l[KApp.famAddWithoutInvite]));
      await tester.pumpAndSettle();

      expect(ds.addedPending, [
        {'fullName': 'Vovó Lurdes', 'roleId': 1, 'email': null}
      ]);
      expect(ds.mailedInvitations, isEmpty);
    });

    testWidgets('inviting a placeholder later issues the invitation FOR it',
        (tester) async {
      final ds = source(members: const [admin, pending], plan: 'premium');
      await pumpFamily(tester, ds);

      await openMenu(tester, FamilyScreen.memberMenuKey(6));
      await tester.tap(find.text(l[KApp.famPendingInvite]));
      await tester.pumpAndSettle();
      expect(
          find.text(l.format(KApp.famPendingInviteTitle, ['Eva Pendente'])),
          findsOne);
      // The sheet's field is the LAST e-mail field on screen — the invite
      // form below it has one too.
      await tester.enterText(
          find.widgetWithText(TextField, l[K.commonEmail]).last,
          'eva@example.com');
      await tester.tap(find.text(l[K.famSendInvite]).last);
      await tester.pumpAndSettle();

      expect(ds.createdInvitations, [
        {'email': 'eva@example.com', 'roleId': 2, 'profileId': 6}
      ]);
      expect(ds.mailedInvitations, [42]);
    });

    testWidgets('with an invitation out the card stops offering "Convidar" '
        'and the invitation names the placeholder', (tester) async {
      await pumpFamily(
          tester,
          source(
              members: const [admin, pending],
              invitations: [pendingInvite(profileId: 6, email: 'eva@example.com')],
              plan: 'premium'));

      expect(find.text('Eva Pendente'), findsNWidgets(2));
      expect(find.text('eva@example.com'), findsOne);
      expect(find.widgetWithText(FilledButton, l[KApp.commonShare]), findsOne,
          reason: 'the invitation card is there, with its primary');

      // U-47: the member's ⋮ offers "Remover" alone while a link is out.
      await openMenu(tester, FamilyScreen.memberMenuKey(6));
      expect(find.text(l[KApp.famPendingInvite]), findsNothing);
      expect(find.text(l[KApp.famPendingRemove]), findsOne);
    });

    testWidgets('removing asks first, then calls the RPC', (tester) async {
      final ds = source(members: const [admin, pending], plan: 'premium');
      await pumpFamily(tester, ds);

      await openMenu(tester, FamilyScreen.memberMenuKey(6));
      await tester.tap(find.text(l[KApp.famPendingRemove]));
      await tester.pumpAndSettle();
      // U-47: the question wears the app's sheet chrome (U-38) — the frame,
      // the question in the pinned row's place — instead of a bare Column.
      expect(find.byType(AppSheetFrame), findsOne);
      expect(find.byKey(AppSheetFrame.confirmationKey), findsOne);
      expect(find.text(l.format(KApp.famPendingRemoveTitle, ['Eva Pendente'])),
          findsOne);
      expect(
          find.text(
              l.format(KApp.famPendingRemoveConfirm, ['Eva Pendente'])),
          findsOne);
      expect(ds.removedPending, isEmpty, reason: 'nothing before the answer');

      await tester.tap(find.text(l[KApp.famPendingRemove]).last);
      await tester.pumpAndSettle();

      expect(ds.removedPending, [6]);
    });
  });

  group('F-62 legacy invitation gets its placeholder', () {
    // The card's button reads "Adicionar ao calendário" — the same words the
    // invite form's button uses with a blank address, on purpose: both put a
    // person on the calendar. The icon is what tells the card's apart.
    final attachButton = find.byIcon(Icons.person_add_alt_1_outlined);

    testWidgets('a legacy invitation offers "Adicionar ao calendário"; a '
        'placeholder\'s does not', (tester) async {
      // At the free cap on purpose: the attach never trips the gate for a
      // valid invitation, so the button is there even without a form.
      await pumpFamily(
          tester,
          source(members: const [admin], invitations: [pendingInvite()]));
      expect(attachButton, findsOne);
      expect(find.byType(TextField), findsNothing,
          reason: 'no form at the cap — the button is the card\'s');
      expect(find.text(l[KApp.famAttachInvite]), findsOne);
    });

    testWidgets('a placeholder\'s invitation does not offer it', (tester) async {
      await pumpFamily(
          tester,
          source(
              members: const [admin, pending],
              invitations: [pendingInvite(profileId: 6)],
              plan: 'premium'));
      expect(attachButton, findsNothing);
      expect(find.text(l[KApp.commonShare]), findsOne,
          reason: 'the card is there — only the attach is not');
    });

    testWidgets('an EXPIRED legacy invitation offers it too', (tester) async {
      await pumpFamily(
          tester,
          source(
              members: const [admin],
              invitations: [expiredInvite()],
              plan: 'premium'));
      expect(attachButton, findsOne);
    });

    testWidgets('the sheet asks the name and attaches to THAT invitation',
        (tester) async {
      final ds = source(members: const [admin], invitations: [pendingInvite()]);
      await pumpFamily(tester, ds);

      await tester.tap(find.text(l[KApp.famAttachInvite]));
      await tester.pumpAndSettle();
      expect(
          find.text(l.format(KApp.famAttachTitle, ['vovo@example.com'])),
          findsOne);
      expect(find.text(l[KApp.famAttachHint]), findsOne);

      // Empty name: refused before any round-trip.
      await tester.tap(find.text(l[KApp.famAttachInvite]).last);
      await tester.pumpAndSettle();
      expect(find.text(l[KApp.inviteErrNameRequired]), findsOne);
      expect(ds.attachedPending, isEmpty);

      await tester.enterText(
          find.widgetWithText(TextField, l[KApp.famInviteName]),
          '  Vovó Lurdes ');
      await tester.tap(find.text(l[KApp.famAttachInvite]).last);
      await tester.pumpAndSettle();

      expect(ds.attachedPending, [
        {'invitationId': 10, 'fullName': 'Vovó Lurdes'}
      ]);
      expect(ds.createdInvitations, isEmpty,
          reason: 'no resend — the token the person holds stays alive');
      expect(find.text(l.format(KApp.famAttached, ['Vovó Lurdes'])), findsOne);
    });

    testWidgets('the server\'s refusal is shown verbatim', (tester) async {
      final ds = source(members: const [admin], invitations: [pendingInvite()])
        ..throwOnFamilyWrite = Exception(
            '{"code":"23514","message":"Este convite já foi aceito — a pessoa '
            'já está na família."}');
      await pumpFamily(tester, ds);

      await tester.tap(find.text(l[KApp.famAttachInvite]));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, l[KApp.famInviteName]), 'Vovó');
      await tester.tap(find.text(l[KApp.famAttachInvite]).last);
      await tester.pumpAndSettle();

      expect(find.textContaining('já foi aceito'), findsOne);
    });
  });

  // U-47: the roster's action hierarchy — one primary per card, the rest
  // behind ⋮, and no button nested inside a tile that is itself a target.
  // Measured on a 360 dp phone at the reader's real width, because the
  // defect was a Wrap of five buttons that only a narrow screen showed.
  group('U-47 action hierarchy', () {
    Future<void> pumpPhone(WidgetTester tester, FakeCustodyDataSource ds) async {
      // With a profile page to open, so the tiles ARE tap targets (F-16):
      // that is the case the nested buttons used to live in.
      await pumpFamily(tester, ds, onOpenProfile: (_, _) {});
      await tester.binding.setSurfaceSize(const Size(360, 2400));
      await tester.pumpAndSettle();
    }

    /// The tappable tiles on screen — a tile with an `onTap` is a target,
    /// and nothing with a word on it may be tapped inside it.
    final tappableTile =
        find.byWidgetPredicate((w) => w is ListTile && w.onTap != null);

    testWidgets('no labelled button renders inside a tappable tile',
        (tester) async {
      // An admin looking at a placeholder: the tile opens the profile AND
      // the admin has two moves — the case that used to nest buttons.
      await pumpPhone(
          tester,
          source(members: const [admin, pending], plan: 'premium'));
      expect(tappableTile, findsAtLeast(1),
          reason: 'the pending member\'s tile opens the profile for an admin');
      expect(find.descendant(of: tappableTile, matching: labelledButton),
          findsNothing);
      expect(find.byKey(FamilyScreen.memberMenuKey(6)), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('each invitation card shows at most two labelled buttons',
        (tester) async {
      // Both flavours at once: a legacy pending invitation (attach + share)
      // and a legacy expired one (attach + resend) — the most a card shows.
      await pumpPhone(
          tester,
          source(
              members: const [admin],
              invitations: [pendingInvite(), expiredInvite()],
              plan: 'premium'));
      for (final id in [10, 11]) {
        final card = find.ancestor(
            of: find.byKey(FamilyScreen.invitationMenuKey(id)),
            matching: find.byType(Card));
        expect(card, findsOne);
        expect(
            find.descendant(of: card.first, matching: labelledButton)
                .evaluate()
                .length,
            lessThanOrEqualTo(2),
            reason: 'invitation $id');
      }
      // And the primary of each is the one the card's state calls for.
      expect(find.widgetWithText(FilledButton, l[KApp.commonShare]), findsOne);
      expect(
          find.widgetWithText(FilledButton, l[KApp.famShareAgain]), findsOne);
      expect(tester.takeException(), isNull,
          reason: 'no overflow on a 360 dp phone');
    });

    testWidgets('a placeholder\'s pending invitation shows the primary alone',
        (tester) async {
      await pumpPhone(
          tester,
          source(
              members: const [admin, pending],
              invitations: [pendingInvite(profileId: 6, email: 'eva@example.com')],
              plan: 'premium'));
      final card = find.ancestor(
          of: find.byKey(FamilyScreen.invitationMenuKey(10)),
          matching: find.byType(Card));
      expect(find.descendant(of: card.first, matching: labelledButton),
          findsOne);
      expect(find.widgetWithText(FilledButton, l[KApp.commonShare]), findsOne);
    });

    testWidgets('the F-62 attach and the F-56 invite/remove stay within two '
        'taps, in English too', (tester) async {
      for (final language in AppLanguage.values) {
        final lang = Localization(language);
        final ds = source(
            members: const [admin, pending],
            invitations: [pendingInvite()],
            plan: 'premium');
        await pumpFamily(tester, ds, language: language);

        // Attach: one tap, on the card — found by its icon, because the
        // invite form's blank-address button uses the same words (F-56).
        await tester.tap(find.byIcon(Icons.person_add_alt_1_outlined));
        await tester.pumpAndSettle();
        expect(
            find.text(lang.format(KApp.famAttachTitle, ['vovo@example.com'])),
            findsOne,
            reason: '$language');
        await tester.tap(find.text(lang[K.commonCancel]));
        await tester.pumpAndSettle();

        // Invite: ⋮ then the item.
        await openMenu(tester, FamilyScreen.memberMenuKey(6));
        await tester.tap(find.text(lang[KApp.famPendingInvite]));
        await tester.pumpAndSettle();
        expect(
            find.text(
                lang.format(KApp.famPendingInviteTitle, ['Eva Pendente'])),
            findsOne,
            reason: '$language');
        await tester.tap(find.text(lang[K.commonCancel]));
        await tester.pumpAndSettle();

        // Remove: ⋮ then the item, and the question opens.
        await openMenu(tester, FamilyScreen.memberMenuKey(6));
        await tester.tap(find.text(lang[KApp.famPendingRemove]));
        await tester.pumpAndSettle();
        expect(find.byType(AppSheetFrame), findsOne, reason: '$language');
        await tester.tap(find.text(lang[K.commonCancel]));
        await tester.pumpAndSettle();
        expect(ds.removedPending, isEmpty, reason: '$language');
      }
    });
  });

  // U-35: the three things that are not the family are rows now, one tap
  // away, each saying its state — and nothing of what they open is on the
  // roster.
  group('the sub-page rows', () {
    final planRow = find.byKey(const ValueKey('family-plan-row'));
    final adminRow = find.byKey(const ValueKey('family-admin-mode-row'));
    final deleteRow = find.byKey(const ValueKey('family-delete-row'));

    testWidgets('F-137: a solo family has no admin-mode row', (tester) async {
      await pumpFamily(tester, source(members: const [admin, pending, departed]),
          onOpenPlan: () {}, onOpenAdminMode: () {}, onOpenDeletion: () {});
      expect(planRow, findsOne);
      expect(adminRow, findsNothing);
    });

    testWidgets('the roster carries no offer, no toggle and no danger zone',
        (tester) async {
      await pumpFamily(tester, source(settings: _billingOn),
          onOpenPlan: () {}, onOpenAdminMode: () {}, onOpenDeletion: () {});

      expect(find.text(l[K.premTitle]), findsNothing);
      expect(find.byKey(const ValueKey('premium-subscribe')), findsNothing);
      expect(find.text(l[K.famAdminActivate]), findsNothing);
      expect(find.text(l[K.famDelReqOpen]), findsNothing);
      expect(planRow, findsOne);
      expect(adminRow, findsOne);
      expect(deleteRow, findsOne);
    });

    testWidgets('a free family\'s plan row says Gratuito', (tester) async {
      await pumpFamily(tester, source(settings: _billingOn), onOpenPlan: () {});

      expect(find.descendant(of: planRow, matching: find.text(l[KApp.famPlanRowFree])),
          findsOne);
    });

    testWidgets('a trial family\'s plan row counts the days', (tester) async {
      final ds = source(settings: _billingOn)
        ..family = Family(
            id: 7,
            name: 'Souza',
            plan: 'free',
            trialEndsAt: DateTime.now().toUtc().add(const Duration(days: 4, hours: 12)));
      await pumpFamily(tester, ds, onOpenPlan: () {});

      expect(
          find.descendant(
              of: planRow,
              matching: find.text(l.format(KApp.famPlanRowTrialMany, [5]))),
          findsOne);
    });

    testWidgets('a paying family\'s plan row names the date the period runs to',
        (tester) async {
      final end = DateTime.now().toUtc().add(const Duration(days: 20));
      final ds = source(plan: 'premium', settings: _billingOn)
        ..subscription = Subscription(
            id: 1,
            familyId: 7,
            status: 'active',
            cycle: 'monthly',
            priceCents: 549,
            currentPeriodEnd: end);
      await pumpFamily(tester, ds, onOpenPlan: () {});

      expect(
          find.descendant(
              of: planRow,
              matching: find.text(l.format(KApp.famPlanRowPremiumUntil,
                  [l.formatDate(end.toLocal())]))),
          findsOne);
    });

    testWidgets('grandfathered premium is plain Premium — no date by design',
        (tester) async {
      await pumpFamily(tester, source(plan: 'premium', settings: _billingOn),
          onOpenPlan: () {});

      expect(
          find.descendant(
              of: planRow, matching: find.text(l[KApp.famPlanRowPremium])),
          findsOne);
    });

    testWidgets('the plan row opens the plan page', (tester) async {
      var opened = false;
      await pumpFamily(tester, source(), onOpenPlan: () => opened = true);

      await tester.tap(planRow);
      await tester.pumpAndSettle();
      expect(opened, isTrue);
    });

    testWidgets('the admin-mode row is the admin\'s, and reads the mode live',
        (tester) async {
      final mode = AdminMode();
      var opened = false;
      await pumpFamily(tester, source(),
          adminMode: mode, onOpenAdminMode: () => opened = true);

      expect(
          find.descendant(
              of: adminRow, matching: find.text(l[KApp.famAdminRowOff])),
          findsOne);

      mode.toggle();
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: adminRow, matching: find.text(l[KApp.famAdminRowOn])),
          findsOne);

      await tester.tap(adminRow);
      await tester.pumpAndSettle();
      expect(opened, isTrue);
    });

    testWidgets('a non-admin never sees the admin-mode row', (tester) async {
      final ds = FakeCustodyDataSource(members: const [plain, admin], days: [])
        ..family = const Family(id: 7, name: 'Souza', plan: 'free')
        ..roles = const [roleMother, roleFather];
      await pumpFamily(tester, ds, onOpenAdminMode: () {});

      expect(adminRow, findsNothing);
    });

    testWidgets('a row without a destination is not offered', (tester) async {
      await pumpFamily(tester, source());

      expect(planRow, findsNothing);
      expect(adminRow, findsNothing);
      expect(deleteRow, findsNothing);
    });

    testWidgets('the F-37 gate CTA records the intent and opens the plan page — '
        'no price, no scroll', (tester) async {
      final funnel = FakeFunnel();
      var opened = false;
      await pumpFamily(
        tester,
        source(settings: {..._billingOn, 'freemium.free_caregivers': '2'}),
        analytics: funnel.service,
        onOpenPlan: () => opened = true,
      );

      await tester.tap(find.text(l[K.famSeePremium]));
      await tester.pumpAndSettle();

      expect(funnel.dataOf('premium-gate-click'), {'gate': 'extra-caregiver'});
      expect(opened, isTrue);
      // U-35: the roster is no longer a paywall view — that event is the plan
      // page's, and the F-48 funnel's denominator moved with it.
      expect(funnel.count('premium-paywall-view'), 0);
    });
  });

  testWidgets('the custom-roles link is offered from the invite form',
      (tester) async {
    var opened = false;
    await pumpFamily(tester, source(plan: 'premium'),
        onOpenCustomRoles: () => opened = true);

    await tester.tap(find.text(l[K.famCustomRolesLink]));
    await tester.pumpAndSettle();

    expect(opened, isTrue);
  });

  testWidgets('an English session renders the roster in English',
      (tester) async {
    await pumpFamily(tester, source(), language: AppLanguage.en);

    expect(find.text('Mother'), findsOne);
    expect(find.text('Father'), findsOne);
  });
}
