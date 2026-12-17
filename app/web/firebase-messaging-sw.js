// T-62 — the web channel's push worker.
//
// **This is the THIRD service worker on this origin, and the only one that is
// new.** The other two are `service-worker.js`, the tombstone of the Blazor
// PWA's worker (scope `/`, clears the old caches, unregisters ITSELF, reloads
// the windows — it must keep doing exactly that for as long as any device may
// carry the old install, and it never touches another registration), and
// Flutter's own `flutter_service_worker.js`, the app shell, also at scope `/`.
// This file is registered by the Firebase JS SDK at ITS scope,
// `/firebase-cloud-messaging-push-scope`, which is why `push_messaging_web.dart`
// deliberately does not pass `serviceWorkerScriptPath`: the FlutterFire layer
// would register it with no `{scope}`, take scope `/`, and REPLACE the app
// shell's registration. Three workers, three scopes, no contention.
//
// **Why compat and not the ES modules.** `importScripts` is a classic-script
// loader; the SDK is registered without `{type: 'module'}`, so the worker
// cannot `import`. The compat bundles are the same SDK with a global-object
// façade. Both are VENDORED (`tool/vendor_firebase_js.py`) and served from
// this origin: the CSP allows executable code from `'self'` only, and the
// gstatic copies the plugin would otherwise reach for are blocked.
//
// **This file is copied verbatim into the build** (everything under `web/` is),
// so it carries the PRODUCTION config below — a worker starts with no page to
// ask, and the web channel only ever publishes production. It is compared,
// string by string, against `Env.prod.webPush` by `web_channel_test`; arming
// one side without the other is a red gate, not a silent half-push.

// Registered BEFORE `importScripts` on purpose, and the order is load bearing:
// the SDK installs its own `notificationclick` listener, and that listener calls
// `stopImmediatePropagation()`. Second in line, this handler would never run —
// the tap would close the notification and go nowhere, because the SDK only
// opens something when the payload carries `fcm_options.link`, and ours
// deliberately does not (the destination is a product rule, and it belongs next
// to the rule it mirrors).
//
// It sits ABOVE the imports rather than merely above `firebase.messaging()`
// because `addEventListener` needs nothing from the SDK, and being first is then
// true by construction instead of true by a reading of the SDK's instantiation
// mode — which is a detail an upgrade is free to change under us.
self.addEventListener('notificationclick', (event) => {
  const data = event.notification ? event.notification.data : null;
  const payload = data ? data['FCM_MSG'] : null;
  // One line per tap, on purpose and permanently — the Dart side logs the same
  // way (`[push] …` in `push_service.dart`). A tap that goes nowhere is
  // invisible from every other vantage point: nothing throws, the notification
  // closes either way, and the server has long since reported success. This log
  // is the only place the difference between "the handler never ran", "the
  // payload was not what we expect" and "the browser refused the window" is
  // legible at all.
  console.log('[push] notificationclick', {
    hasData: !!data,
    keys: data ? Object.keys(data) : [],
    type: payload && payload.data ? payload.data.type : null,
  });
  // Not one of ours — leave it to whoever put it there.
  if (!payload) return;
  // An action BUTTON, not the notification body. This product ships none, and
  // guessing that a future one means "open the list" would be wrong.
  if (event.action) return;

  event.stopImmediatePropagation();
  event.notification.close();

  // `openWindow` is called SYNCHRONOUSLY, and that is the whole shape of this
  // block. Two things were wrong with the first version (found on the first
  // real click, 08/09/2026, when the notification arrived correctly and the tap
  // went nowhere):
  //
  //   1. It `await`ed `clients.matchAll()` first. A service worker may only
  //      open a window while it still holds the transient activation the click
  //      granted, and awaiting anything first is how that gets spent. The call
  //      has to be the first thing the handler does with it.
  //   2. It tried to REUSE an open tab with `focus()`. This worker's scope is
  //      `/firebase-cloud-messaging-push-scope`, so it controls no page at all
  //      and `client.navigate()` would throw — `focus()` was the only thing
  //      left, and it brings a tab forward WITHOUT moving it to the notice that
  //      was tapped. That is precisely the "nothing happened" the person sees.
  //      Its match was `client.url === target` too, which a fresh `n=<id>` makes
  //      almost never true — so the branch was dead except when it was wrong.
  //
  // Always opening is therefore both simpler and correct. The cost is a second
  // tab when one was already open, and FCM only shows a notification when no
  // client is visible, so that is the uncommon case and the lesser evil.
  event.waitUntil(
    self.clients
        .openWindow(landingUrl(payload.data || {}))
        // Without this the failure is invisible: a rejected promise inside
        // `waitUntil` is swallowed, which is exactly how the first version hid.
        .catch((error) => console.error('[push] openWindow failed', error)),
  );
});

importScripts('/firebasejs/13.3.0/firebase-app-compat.js');
importScripts('/firebasejs/13.3.0/firebase-messaging-compat.js');

// The PUBLIC Firebase Web config — the mirror of `Env.prod.webPush` (minus the
// VAPID key, which only the page needs). Armed 08/09/2026 together with
// `env.dart`, which is the go-live of `supabase/README.md` §11-bis;
// `web_channel_test` compares the two objects string by string, so neither side
// can be armed — or later moved — on its own. Nothing here is a secret: every
// one of these values is served to any browser that opens the app.
const FIREBASE_CONFIG = {
  apiKey: 'AIzaSyCqZbahPltUMUuH_IjWJCPhrH45ob6H6tM',
  appId: '1:575356979434:web:b193af65d8185c02e72f93',
  messagingSenderId: '575356979434',
  projectId: 'entrelares-prod',
};

// The MIRROR of `PushRouting` (packages/entrelares_core) — the types that leave
// the recipient with something to DO, and therefore land on "Para você" instead
// of "Todas". It is duplicated here for the same reason `_shared/push.ts`
// duplicates the copy catalog: a click on a notification is handled by a
// service worker, which cannot call Dart. `push_routing_worker_mirror_test`
// reads THIS file and compares it against `PushRouting.landingFor` for every
// pushable type, so the two cannot drift.
const ACTIONABLE_TYPES = ['swap_requested', 'revert_requested', 'auto_reminder'];
// F-52: one type, four wordings. Only the two that ASK for something leave
// the reader with anything to do; the rest are news and belong in "Todas".
const ACTIONABLE_KINDS = ['pickup', 'keep'];
// F-35: a chat notice opens the Conversa itself, where the text is.
const CHAT_TYPES = ['chat_message'];
// F-77: a notice about the Premium trial's end opens the plan page, where the
// subscribe button is.
// F-80 PR 3: so does the referral reward — the new end shows there.
// F-102: a member's ask for Premium lands there too.
const PLAN_TYPES = ['premium_trial', 'referral_reward', 'premium_request'];
// F-101: the invitation the reader sent expired — the Família page is where
// "Compartilhar de novo" makes a new link.
const FAMILY_TYPES = ['invitation_expired', 'invitation_nudge'];
// F-112: the gentle nudge about an open invitation opens Família WITH the
// "help them understand the invitation" sheet of that invitation
// (`/family?help=<id>&kind=<kind>`, read by the app's `/family` route) — the same rule as
// InviteHelpRules.helpInvitationId. `no_invite` has no invitation yet.
const INVITE_HELP_TYPE = 'invitation_nudge';
const INVITE_HELP_KINDS = ['not_opened', 'opened'];
// F-78: a `plan_ending` that says the plan never started opens the calendar
// with the wizard on today (`/?plan=first`, read by the app's `/` route).
const PLAN_FIRST_KINDS = ['unplanned'];
// F-81: an admin's direct change of the reader's days. One day opens the
// calendar with that day's sheet (`/?day=YYYY-MM-DD`, read once by the app's
// `/` route); several open Relatórios → Histórico (`/reports?tab=history`).
const ADMIN_CHANGE_TYPES = ['day_admin_change'];
const ADMIN_CHANGE_DAY_KINDS = ['single'];
const ADMIN_CHANGE_TRAIL_KINDS = ['batch'];
// U-65: a settle-up to confirm, a reminder of one, or an expense the reader
// takes part in opens Despesas (`/expenses`), where the answer is.
const EXPENSE_TYPES = ['expense_changed', 'settlement_requested', 'settlement_reminder'];
// U-65: the agenda's notice and reminder open the calendar on the item's day
// (`/?day=YYYY-MM-DD`); without a real day they fall to "Todas".
const AGENDA_TYPES = ['agenda_notice', 'agenda_reminder'];
// U-74: a swap or revert outcome opens the day it was about (`/?day=`); F-118's
// batch approval names no day and falls to "Todas", as on Android.
const OUTCOME_DAY_TYPES = ['swap_approved', 'swap_rejected', 'swap_cancelled', 'auto_approved', 'revert_approved', 'revert_rejected', 'revert_cancelled'];
// F-122: the handoff reminder opens the day the child changes home.
const HANDOFF_TYPES = ['handoff_reminder'];
// U-74: someone joined or came back — their profile (`/family/profile/<id>`,
// the id from `profile`); a payload without one opens Família.
const MEMBER_TYPES = ['member_joined', 'member_returned'];
// U-74: the reader's own admin bit changed — their own profile.
const OWN_PROFILE_TYPES = ['admin_changed'];

/// Where a tapped notification lands — the same URL `main.dart` builds for the
/// Android tap, which is what makes the two channels agree: the Notificações
/// screen reads `tab` and `n` from the query string either way.
function landingUrl(data) {
  if (PLAN_TYPES.includes(data.type)) {
    return new URL('/family/plan', self.location.origin).href;
  }
  if (FAMILY_TYPES.includes(data.type)) {
    if (data.type === INVITE_HELP_TYPE &&
        INVITE_HELP_KINDS.includes(data.kind) &&
        /^[1-9]\d*$/.test(data.invitation || '')) {
      return new URL(`/family?help=${data.invitation}&kind=${data.kind}`, self.location.origin).href;
    }
    return new URL('/family', self.location.origin).href;
  }
  if (EXPENSE_TYPES.includes(data.type)) {
    return new URL('/expenses', self.location.origin).href;
  }
  if ((AGENDA_TYPES.includes(data.type) || OUTCOME_DAY_TYPES.includes(data.type) ||
       HANDOFF_TYPES.includes(data.type)) &&
      /^\d{4}-\d{2}-\d{2}$/.test(data.date || '')) {
    return new URL(`/?day=${data.date}`, self.location.origin).href;
  }
  if (MEMBER_TYPES.includes(data.type)) {
    const member = /^[1-9]\d*$/.test(data.profile || '') ? `/profile/${data.profile}` : '';
    return new URL(`/family${member}`, self.location.origin).href;
  }
  if (OWN_PROFILE_TYPES.includes(data.type)) {
    return new URL('/family/profile', self.location.origin).href;
  }
  if (data.type === 'plan_ending' && PLAN_FIRST_KINDS.includes(data.kind)) {
    return new URL('/?plan=first', self.location.origin).href;
  }
  const id = data.notificationId || '';
  if (ADMIN_CHANGE_TYPES.includes(data.type)) {
    // A day that is not a real `YYYY-MM-DD` falls to "Todas", as on Android.
    if (ADMIN_CHANGE_DAY_KINDS.includes(data.kind) &&
        /^\d{4}-\d{2}-\d{2}$/.test(data.date || '')) {
      return new URL(`/?day=${data.date}`, self.location.origin).href;
    }
    if (ADMIN_CHANGE_TRAIL_KINDS.includes(data.kind)) {
      const n = id ? `&n=${encodeURIComponent(id)}` : '';
      return new URL(`/reports?tab=history${n}`, self.location.origin).href;
    }
  }
  const actionable = ACTIONABLE_TYPES.includes(data.type) ||
    (data.type === 'day_notice' && ACTIONABLE_KINDS.includes(data.kind));
  const tab = CHAT_TYPES.includes(data.type)
    ? 'chat'
    : actionable ? 'incoming' : 'history';
  const query = id ? `?tab=${tab}&n=${encodeURIComponent(id)}` : `?tab=${tab}`;
  return new URL(`/notifications${query}`, self.location.origin).href;
}

// Fails CLOSED. On an unarmed build the config above is empty, and
// `initializeApp` would throw on every push event — a worker that logs an
// exception nobody reads. It cannot receive anything either way (no VAPID key
// means the page never subscribes), so staying inert is the honest state.
if (FIREBASE_CONFIG.apiKey) {
  firebase.initializeApp(FIREBASE_CONFIG);
  // Installs the SDK's push handler: a message carrying a `notification` block
  // is displayed by the SDK itself, with the title and body the server already
  // rendered per recipient and the icon the `webpush` block names. There is no
  // `onBackgroundMessage` here on purpose — it fires for DATA-ONLY messages,
  // and this product sends a `notification` block precisely so the OS renders
  // it with the app closed.
  firebase.messaging();
}
