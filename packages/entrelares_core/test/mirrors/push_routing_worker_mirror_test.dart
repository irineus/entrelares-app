/// T-62 — where a tapped push LANDS, on a channel where the tap never reaches
/// Dart.
///
/// **Why this duplication exists.** On Android the payload arrives in the app,
/// `main.dart` asks [PushRouting] which tab the notice belongs on, and routes.
/// On the web there is no app to arrive at: a notification shown by a service
/// worker is clicked against the WORKER, and FlutterFire has no web
/// implementation of `onMessageOpenedApp` at all (nor of `getInitialMessage`,
/// which is hard-coded to null). So `web/firebase-messaging-sw.js` re-states
/// the landing rule in JavaScript and opens the URL itself — the same
/// `/notifications?tab=…&n=…` the Dart side builds, which is what makes the two
/// channels agree on the destination.
///
/// **Why it needs a gate.** The failure is silent and one-directional. Move a
/// type from "Todas" to "Para você" in Dart and the web keeps opening the
/// old tab: a real screen, with real rows, that simply is not the one the
/// notice was about — the exact complaint that produced [PushRouting] in the
/// first place (owner, on the first device round of F-09). Nothing throws,
/// nothing logs, and the person just finds "nada pendente para você" under a
/// notice that said something needed them.
///
/// The sixth crossing of a language boundary this product mirrors on purpose,
/// and the first that is not Dart↔Deno: the other five read `_shared/*.ts` and
/// the migrations, this one reads a service worker.
library;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

import 'repo_files.dart';

const _worker = 'app/web/firebase-messaging-sw.js';
const _sender = 'supabase/functions/_shared/push.ts';

/// The quoted strings of an array literal, found by the declaration that opens
/// it.
///
/// Deliberately a narrow parser over a shape both files are written to keep,
/// rather than anything that could quietly match a comment: a mirror whose
/// reader is lenient stops being a mirror the first time it reads the wrong
/// thing and passes anyway.
List<String> _stringList(String source, RegExp declaration, String where) {
  final match = declaration.firstMatch(source);
  if (match == null) {
    throw StateError('$where no longer declares ${declaration.pattern}.');
  }
  final values = RegExp('''["']([^"']+)["']''')
      .allMatches(match.group(1)!)
      .map((m) => m.group(1)!)
      .toList();
  if (values.isEmpty) throw StateError('$where: the list read as empty.');
  return values;
}

void main() {
  late String worker;
  late List<String> actionableInJs;

  late List<String> actionableKindsInJs;
  late List<String> chatInJs;
  late List<String> planInJs;
  late List<String> familyInJs;
  late List<String> planFirstKindsInJs;
  late List<String> adminChangeTypesInJs;
  late List<String> adminChangeDayKindsInJs;
  late List<String> adminChangeTrailKindsInJs;
  late List<String> expenseInJs;
  late List<String> agendaInJs;
  late List<String> outcomeDayInJs;
  late List<String> handoffInJs;
  late List<String> memberInJs;
  late List<String> ownProfileInJs;

  setUp(() {
    worker = repoFile(_worker);
    actionableInJs = _stringList(
      worker,
      RegExp(r'const ACTIONABLE_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    // F-52: the second dimension. One type carries four wordings, and only two
    // of them leave the reader with something to do.
    actionableKindsInJs = _stringList(
      worker,
      RegExp(r'const ACTIONABLE_KINDS = \[([^\]]*)\]'),
      _worker,
    );
    chatInJs = _stringList(
      worker,
      RegExp(r'const CHAT_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    // F-77: the third destination — not a tab, the plan page.
    planInJs = _stringList(
      worker,
      RegExp(r'const PLAN_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    planFirstKindsInJs = _stringList(
      worker,
      RegExp(r'const PLAN_FIRST_KINDS = \[([^\]]*)\]'),
      _worker,
    );
    // F-101: the fourth destination — the Família page.
    familyInJs = _stringList(
      worker,
      RegExp(r'const FAMILY_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    // F-81: an admin's direct change — one day opens it, several open the
    // Histórico.
    adminChangeTypesInJs = _stringList(
      worker,
      RegExp(r'const ADMIN_CHANGE_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    adminChangeDayKindsInJs = _stringList(
      worker,
      RegExp(r'const ADMIN_CHANGE_DAY_KINDS = \[([^\]]*)\]'),
      _worker,
    );
    adminChangeTrailKindsInJs = _stringList(
      worker,
      RegExp(r'const ADMIN_CHANGE_TRAIL_KINDS = \[([^\]]*)\]'),
      _worker,
    );
    // U-65: Despesas, and the agenda's day.
    expenseInJs = _stringList(
      worker,
      RegExp(r'const EXPENSE_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    agendaInJs = _stringList(
      worker,
      RegExp(r'const AGENDA_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    // U-74: a swap or revert outcome opens its day; a member notice the
    // member's profile; the reader's own admin bit their own profile.
    outcomeDayInJs = _stringList(
      worker,
      RegExp(r'const OUTCOME_DAY_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    // F-122: the handoff reminder opens the day the child changes home.
    handoffInJs = _stringList(
      worker,
      RegExp(r'const HANDOFF_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    memberInJs = _stringList(
      worker,
      RegExp(r'const MEMBER_TYPES = \[([^\]]*)\]'),
      _worker,
    );
    ownProfileInJs = _stringList(
      worker,
      RegExp(r'const OWN_PROFILE_TYPES = \[([^\]]*)\]'),
      _worker,
    );
  });

  /// What the JS would decide for a payload, read from the worker's own lists.
  NotificationLanding jsLanding(String type, String? kind) =>
      chatInJs.contains(type)
          ? NotificationLanding.chat
          : expenseInJs.contains(type)
          ? NotificationLanding.expenses
          : agendaInJs.contains(type) ||
                  outcomeDayInJs.contains(type) ||
                  handoffInJs.contains(type)
          ? NotificationLanding.day
          : memberInJs.contains(type)
          ? NotificationLanding.member
          : ownProfileInJs.contains(type)
          ? NotificationLanding.ownProfile
          : planInJs.contains(type)
          ? NotificationLanding.plan
          : familyInJs.contains(type)
          ? NotificationLanding.family
          : type == 'plan_ending' && planFirstKindsInJs.contains(kind)
          ? NotificationLanding.planFirst
          : adminChangeTypesInJs.contains(type) &&
              adminChangeDayKindsInJs.contains(kind)
          ? NotificationLanding.day
          : adminChangeTypesInJs.contains(type) &&
              adminChangeTrailKindsInJs.contains(kind)
          ? NotificationLanding.auditTrail
          : actionableInJs.contains(type) ||
              (type == 'day_notice' && actionableKindsInJs.contains(kind))
          ? NotificationLanding.incoming
          : NotificationLanding.history;

  test('the worker sends every pushable type to the tab Dart would', () {
    // The authority on WHICH types can arrive at all. Reading it here rather
    // than hard-coding a list is what makes a new pushable type fail this
    // suite instead of silently defaulting to Todas on one channel only.
    final pushTypes = _stringList(
      repoFile(_sender),
      RegExp(r'PUSH_TYPES: readonly string\[\] = \[([^\]]*)\]'),
      _sender,
    );

    // Every kind either channel could meet: the two that are actionable, the
    // F-52 wordings that are not, and ABSENT — the shape every pre-F-52 type
    // sends. Comparing the PAIR is the point: routing by type alone is what
    // forced the first version to choose one tab for four different notices,
    // and it chose by not pushing three of them.
    final kinds = <String?>[
      null,
      ...actionableKindsInJs,
      'info',
      'cancelled',
      'helping',
      'keeping',
      ...planFirstKindsInJs,
      ...adminChangeDayKindsInJs,
      ...adminChangeTrailKindsInJs,
    ];

    for (final type in pushTypes) {
      for (final kind in kinds) {
        final dart = PushRouting.landingFor(type, kind: kind);
        final js = jsLanding(type, kind);
        expect(js, dart,
            reason: 'the web worker lands `$type`/`${kind ?? '(sem kind)'}` on '
                '$js and the app lands it on $dart — one of the two channels '
                'opens the wrong tab, and neither of them errors while doing '
                'it');
      }
    }
  });

  test('an unknown type or kind falls to Todas on both sides', () {
    // The rule that makes a future writer's notice harmless: the wrong guess
    // in this direction shows a full list instead of an empty one.
    const unknown = 'some_type_no_release_has_shipped_yet';
    expect(PushRouting.landingFor(unknown), NotificationLanding.history);
    expect(actionableInJs, isNot(contains(unknown)));

    // A future `kind` on a type that HAS kinds is the same case, and the one
    // that would otherwise route on a guess.
    expect(PushRouting.landingFor('day_notice', kind: 'some_future_kind'),
        NotificationLanding.history);
    expect(actionableKindsInJs, isNot(contains('some_future_kind')));
  });

  // The half that is easy to lose in a refactor: a courtesy aviso must NOT
  // land on "Para você", because it is not listed there — and a request MUST,
  // because that is where it is answered.
  test('F-52 · a courtesy aviso and a request land on different tabs', () {
    expect(PushRouting.landingFor('day_notice', kind: 'info'),
        NotificationLanding.history);
    expect(PushRouting.landingFor('day_notice', kind: 'cancelled'),
        NotificationLanding.history);
    expect(PushRouting.landingFor('day_notice', kind: 'pickup'),
        NotificationLanding.incoming);
    expect(PushRouting.landingFor('day_notice', kind: 'keep'),
        NotificationLanding.incoming);
  });

  // The payload has to actually CARRY the kind, or both sides read null and
  // every aviso quietly becomes a receipt.
  test('the sender puts the kind in the payload', () {
    expect(repoFile('supabase/functions/send-push-notification/index.ts'),
        contains('kind:'),
        reason: 'the FCM data payload no longer carries `kind`, so both '
            'channels would route every aviso as a receipt — silently');
  });

  test('the worker builds the URL the Notificações route actually reads', () {
    // `main.dart` routes to `/notifications?tab=…&n=…` and the route reads both
    // parameters off the URI. The worker opens a URL instead of routing, so
    // the query string IS the contract between them.
    expect(worker, contains('/notifications'));
    expect(worker, contains('tab='));
    expect(worker, contains('n='));
  });

  // F-81: the two addresses the worker opens instead of a Notificações tab
  // are the ones the app's routes READ — `/?day=` on `/` (main.dart, consumed
  // once) and `tab=history` on `/reports`.
  test('F-81 · the worker opens the day and the Histórico the app reads', () {
    expect(worker, contains('/?day=\${data.date}'));
    expect(worker, contains('/reports?tab=history'));
    // F-101: the Família page, for an expired invitation.
    expect(worker, contains("'/family'"));
    // F-112: the help sheet of the nudged invitation — the kinds, the type
    // and the query the app's `/family` route reads.
    expect(
        _stringList(worker, RegExp(r'const INVITE_HELP_KINDS = \[([^\]]*)\]'),
                _worker)
            .toSet(),
        InviteHelpRules.helpKinds);
    expect(worker,
        contains("const INVITE_HELP_TYPE = '${InviteHelpRules.nudgeType}'"));
    expect(worker,
        contains('/family?${InviteHelpRules.routeParam}=\${data.invitation}'));
    expect(repoFile('app/lib/main.dart'),
        contains('queryParameters[InviteHelpRules.routeParam]'));
    expect(repoFile('supabase/functions/send-push-notification/index.ts'),
        contains('invitation: '));
    // U-65: Despesas, the route main.dart declares.
    expect(worker, contains("'/expenses'"));
    expect(repoFile('app/lib/main.dart'), contains("path: '/expenses'"));
    expect(PushRouting.expenseTypes.toSet(), expenseInJs.toSet());
    expect(PushRouting.agendaTypes.toSet(), agendaInJs.toSet());
    final main = repoFile('app/lib/main.dart');
    expect(main, contains("queryParameters['day']"));
    expect(main, contains("'/reports'"));
    expect(main, contains("queryParameters['tab'] == 'history'"));
    expect(PushRouting.adminChangeDayKinds.toSet(),
        adminChangeDayKindsInJs.toSet());
    expect(PushRouting.adminChangeTrailKinds.toSet(),
        adminChangeTrailKindsInJs.toSet());
  });

  // U-74: the addresses the worker opens for an outcome and a member notice
  // are the ones the app's routes declare, and the payload carries what the
  // member address needs.
  test('U-74 · outcomes open the day, member notices the profile', () {
    expect(PushRouting.outcomeDayTypes.toSet(), outcomeDayInJs.toSet());
    expect(PushRouting.handoffTypes.toSet(), handoffInJs.toSet());
    expect(PushRouting.memberTypes.toSet(), memberInJs.toSet());
    expect(PushRouting.ownProfileTypes.toSet(), ownProfileInJs.toSet());
    // The outcome shares the agenda's guarded `/?day=` branch, so F-118's
    // batch approval (no `date`) falls to "Todas" on the web too.
    expect(worker,
        contains('(AGENDA_TYPES.includes(data.type) || '
            'OUTCOME_DAY_TYPES.includes(data.type) ||\n'
            '       HANDOFF_TYPES.includes(data.type))'));
    expect(worker, contains(r'`/profile/${data.profile}`'));
    expect(worker, contains("'/family/profile'"));
    final main = repoFile('app/lib/main.dart');
    expect(main, contains("path: 'profile'"));
    expect(main, contains("path: ':id'"));
    expect(PushRouting.memberLocation(5), '/family/profile/5');
    expect(repoFile('supabase/functions/send-push-notification/index.ts'),
        contains('profile: '),
        reason: 'without the member id in the payload every member notice '
            'opens Família on both channels, and nothing says so');
  });

  test('the click handler is installed before the SDK takes the event', () {
    // Order is load bearing and invisible: the Firebase SDK installs its own
    // `notificationclick` listener when `firebase.messaging()` runs, and that
    // listener calls `stopImmediatePropagation()`. Registered after it, the
    // handler above would never run — the notification would close and the tap
    // would go nowhere, on every browser, with nothing logged.
    //
    // Read from the CODE, never from the prose: the worker's own comments name
    // both of these in order to EXPLAIN the ordering, and a reader that counts
    // those would have reported this rule broken while it held (it did, on the
    // first run of this suite).
    final code = worker
        .split('\n')
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');
    final ourListener = code.indexOf("addEventListener('notificationclick'");
    final firstImport = code.indexOf('importScripts(');
    expect(ourListener, greaterThan(-1),
        reason: '$_worker must handle the tap itself: without a link in the '
            'payload the SDK\'s own handler opens nothing');
    expect(firstImport, greaterThan(-1));
    // Before the IMPORTS, not merely before `firebase.messaging()`. The SDK
    // registers its listener when its component is instantiated, and which call
    // does that is an internal detail an upgrade may move. `addEventListener`
    // needs nothing from the SDK, so putting it above the imports makes "ours is
    // first" true by construction rather than by a reading of somebody else's
    // instantiation mode.
    expect(ourListener, lessThan(firstImport),
        reason: 'the SDK stops propagation, so our listener has to be first — '
            'and the only order that cannot be invalidated by an SDK upgrade '
            'is being above the imports');
  });
}
