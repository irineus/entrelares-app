import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { secretKey } from "../_shared/keys.ts";
import { hasValidUserSession, isSecretKeyCaller } from "../_shared/auth.ts";
import { isTestRecipient } from "../_shared/mail.ts";
import { button, calendarBox, emailDocument, heading, list, paragraph, rawUrl, small, smallLink } from "../_shared/email_layout.ts";
import { escapeHtml, joinNames, type PreviewData, previewRange, previewStrips, stripLegend } from "../_shared/invite_preview.ts";
import { common, formatDateIn, type Lang, resolveLang, roleLabel, swap as swapText } from "../_shared/i18n.ts";

// F-15 — the invitation e-mail, the ONE message this function still sends.
//
// F-59 (owner, 02/10/2026): e-mail is kept only where nothing else can reach
// the reader. The person invited has no account and no app yet, so the
// invitation stays an e-mail. Every swap-workflow notice — request, answer,
// cancellation, revert, the F-24 reminder and auto-approval — is push + in-app
// only now: the `notifications` row is written by the app or the database, and
// the push follows from its trigger (F-09). The name stays for the invitation's
// sake and because Android builds already in Production call it by name.
//
// Those builds still dispatch the retired types from the client after every
// swap action. They are answered 200 with `skipped`, never 400: the app
// ignores the response by contract, and an error status would only fill the
// function's logs with noise for a call that did exactly what it should.
//
// The F-38 monthly quota went with them — it only ever counted these e-mails
// and the invitation, and a family is not rationed on invitations.
//
// F-113 (03/12/2026) — the SECOND message, and the only other one: ONE reminder
// to an invitee who has not opened a caregiver invitation, sent by the hourly
// cron (emailType `invitation_reminders`, secret key only). F-59's test holds
// for it the same way: the invitee has no account and no app, so e-mail is the
// only channel there is; a link invitation gets nothing (the founder is its
// channel, F-112). The database picks the rows within the day's cap
// (`invitee_reminders_due`), this function sends each and stamps it ONLY after
// Resend accepted (`invitee_reminder_sent`) — L-20's rule: state never advances
// for a message that did not leave. Both caregiver e-mails carry the decline
// line; the link opens the app's invitation page, whose button declines, so a
// mail scanner fetching every link changes nothing.

const RESEND_API_URL = "https://api.resend.com/emails";

// CORS headers required for every response from a browser-invoked Edge Function.
// The Supabase JS client always sends X-Client-Info; omitting it from the
// preflight Allow list causes the browser to block the actual POST.
const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

/** F-59: the swap-workflow types this function used to mail. Push + in-app only now. */
const RETIRED_SWAP_EMAIL_TYPES: readonly string[] = [
  "swap_requested",
  "approved",
  "rejected",
  "cancelled",
  "reverted",
  "revert_requested",
  "revert_approved",
  "revert_rejected",
  "revert_cancelled",
  "reminder",
  "auto_approved",
];

interface EmailPayload {
  invitationId?: number;    // required for emailType "invitation" (F-15)
  familyId?: number;        // F-113: scopes "invitation_reminders" to one family (the DB gate)
  emailType: string;
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }

  try {
    const resendKey = Deno.env.get("RESEND_API_KEY");
    if (!resendKey) throw new Error("RESEND_API_KEY secret is not configured.");

    const fromEmail = Deno.env.get("RESEND_FROM_EMAIL") ?? "noreply@entrelares.app";
    const fromName  = Deno.env.get("RESEND_FROM_NAME")  ?? "Entrelares";
    const appUrl    = (Deno.env.get("APP_URL") ?? "https://web.entrelares.app").replace(/\/$/, "");

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey  = secretKey();
    const supabase    = createClient(supabaseUrl, serviceKey);

    // S-16: with verify_jwt off (the new keys can't be verified by the gate),
    // this function authorizes its own callers — otherwise it would be an open
    // e-mail relay. The caller is the app, with the user's session.
    if (!isSecretKeyCaller(req, serviceKey) && !(await hasValidUserSession(req, supabase))) {
      console.warn("[send-swap-email] refused — neither secret key nor a valid session");
      return jsonResponse({ error: "Não autorizado." }, 401);
    }

    const { invitationId, familyId, emailType }: EmailPayload = await req.json();

    // F-113: the reminder batch is the cron's, never a member's — a session
    // could otherwise mail every due invitee on demand.
    if (emailType === "invitation_reminders") {
      if (!isSecretKeyCaller(req, serviceKey)) {
        console.warn("[send-swap-email] invitation_reminders refused — not the secret key");
        return jsonResponse({ error: "Não autorizado." }, 403);
      }
      return await handleInviteeReminders(supabase, familyId ?? null, resendKey, fromEmail, fromName, appUrl);
    }

    if (emailType === "invitation") {
      if (!invitationId) {
        return jsonResponse({ error: "invitationId is required for emailType invitation." }, 400);
      }
      return await handleInvitationEmail(supabase, invitationId, resendKey, fromEmail, fromName, appUrl);
    }

    if (RETIRED_SWAP_EMAIL_TYPES.includes(emailType)) {
      console.log(`[send-swap-email] ${emailType} — push and in-app only since F-59, nothing sent`);
      return jsonResponse({ sent: 0, suppressed: 0, failed: 0, skipped: "push_only" });
    }

    return jsonResponse({ error: "Payload inválido." }, 400);
  } catch (err) {
    console.error("[send-swap-email] unhandled error:", err);
    return jsonResponse({ error: String(err) }, 500);
  }
});

// ── F-15: invitation e-mail ───────────────────────────────────────────────────

const INVITATION_COLUMNS = "id, family_id, email, token, created_at, expires_at, accepted_at, revoked_at, profile_id, member_type, families(name), profiles!family_invitations_invited_by_fkey(full_name, language_effective), roles(role, label_pt)";

// deno-lint-ignore no-explicit-any
async function handleInvitationEmail(
  supabase: any,
  invitationId: number,
  resendKey: string,
  fromEmail: string,
  fromName: string,
  appUrl: string
): Promise<Response> {
  const { data, error } = await supabase
    .from("family_invitations")
    .select(INVITATION_COLUMNS)
    .eq("id", invitationId)
    .single();

  if (error || !data) {
    console.error(`[send-swap-email] invitation not found — ${error?.message ?? "no data"}`);
    return jsonResponse({ error: "Invitation not found." }, 404);
  }

  // Only send for live invitations (a stale/revoked id must not leak a link).
  if (data.accepted_at || data.revoked_at || new Date(data.expires_at) <= new Date()) {
    console.error(`[send-swap-email] invitation ${invitationId} is not pending — refusing to send`);
    return jsonResponse({ error: "Invitation is not pending." }, 409);
  }

  // F-108: a LINK invitation carries no address — the admin shares the link
  // by hand. Nothing is sent and nothing is stamped: `email_sent_at` stays NULL
  // by design, and the client never reads it as "E-mail não enviado" for a row
  // with no e-mail (F-101's sentence is about a message that failed to leave).
  if (!data.email) {
    console.log(`[send-swap-email] invitation ${invitationId} is a link — nothing to send`);
    return jsonResponse({ sent: 0, suppressed: 0, failed: 0, skipped: "link" });
  }

  // U-13: an invitee has NO profile yet, so there is no language of their own to
  // read. The INVITER's language is the best signal available — a family
  // operating the app in English is most likely inviting someone who reads it —
  // and it is at worst as wrong as the previous hardcoded Portuguese. Once they
  // sign up, everything else follows their own choice.
  const lang        = resolveLang(data.profiles?.language_effective);
  const t           = swapText(lang);
  // U-69: every name a family typed is escaped before it meets the catalogue's
  // markup — the layout inserts what it is given, and a family name carrying
  // HTML used to render as HTML in a message sent from our domain.
  const inviterRaw  = data.profiles?.full_name ?? t.fallbackOtherCaregiver;
  const inviterName = escapeHtml(inviterRaw);
  const familyName  = escapeHtml(data.families?.name ?? t.fallbackFamily);
  // F-27: the PT-BR label lives in the roles table (label_pt); U-13 adds the
  // English one from the RoleCatalog mirror in _shared/i18n.ts, keyed by the
  // canonical name. A CUSTOM role (F-41) is not in the mirror and passes through
  // exactly as the family typed it — user data is never translated.
  const roleName    = escapeHtml(roleLabel(lang, data.roles?.role, data.roles?.label_pt)
    || (data.roles?.role ?? ""));
  const inviteLink  = `${appUrl}/register?invite=${data.token}`;
  const expiresBr   = formatDateIn(lang, String(data.expires_at).slice(0, 10));
  // T-82: the days THIS invitation was issued for — `invitation.valid_days` at
  // creation, read back from the row so a later console edit never makes an old
  // invitation's e-mail promise a different window.
  const validDays   = Math.max(1, Math.round(
    (new Date(data.expires_at).getTime() - new Date(data.created_at).getTime()) / 86_400_000));

  // S-13: don't log the invitee's e-mail (PII) — the family is enough context.
  console.log(`[send-swap-email] invitation dispatch — family=${familyName}`);

  // U-69: a caregiver invitation for a pending member speaks with the app
  // preview's voice — names, the child, the next days. The data is the SAME
  // body the preview screen reads, keyed by id and WITHOUT F-112's opened_at
  // stamp (our own send is never "the invitee opened it"). Null for a viewer or
  // a legacy invitation, and on any failure: the e-mail then goes as before.
  let preview: PreviewData | null = null;
  if (data.member_type !== "viewer" && data.profile_id != null) {
    const { data: pv, error: pvError } = await supabase
      .rpc("invitation_preview_data", { p_invitation_id: invitationId });
    if (pvError) console.error(`[send-swap-email] preview data unavailable — ${pvError.message}`);
    else preview = (pv as PreviewData | null) ?? null;
  }

  const message = preview
    ? warmInvitation(lang, preview, roleName, familyName, inviteLink, expiresBr, inviterRaw, "invitation")
    : {
      subject: t.subjInvitation(inviterRaw),
      // F-56: an invitation FOR a pending member states what stays (the admin's
      // name/role, as family data) and what is purged (the e-mail).
      // F-50: a viewer is told, before signing up, that it will only follow the plan.
      html: templateInvitation(lang, inviterName, familyName, roleName, inviteLink, expiresBr, validDays, data.profile_id != null, data.member_type === "viewer"),
    };
  const delivered = await sendEmail(resendKey, fromEmail, fromName, { to: data.email, ...message });

  // F-101: the row remembers that the message LEFT — the Família card reads
  // this column to say "E-mail não enviado" instead of "Convite enviado" after
  // a failed send (a Resend refusal throws in sendEmail and never reaches this
  // line). A suppressed test recipient counts as sent: nothing failed. Best-
  // effort: a stamp that fails is logged, never a failed send.
  const { error: stampError } = await supabase
    .from("family_invitations")
    .update({ email_sent_at: new Date().toISOString() })
    .eq("id", invitationId);
  if (stampError) {
    console.error(`[send-swap-email] email_sent_at not stamped — ${stampError.message}`);
  }

  console.log(`[send-swap-email] invitation ${delivered ? "sent" : "suppressed (test recipient)"}`);
  return jsonResponse({
    sent: delivered ? 1 : 0,
    suppressed: delivered ? 0 : 1,
    failed: 0,
  });
}

// ── F-113: the one reminder to the invitee ───────────────────────────────────

// deno-lint-ignore no-explicit-any
async function handleInviteeReminders(
  supabase: any,
  familyId: number | null,
  resendKey: string,
  fromEmail: string,
  fromName: string,
  appUrl: string,
): Promise<Response> {
  const { data: due, error: dueError } = await supabase
    .rpc("invitee_reminders_due", { p_family_id: familyId });
  if (dueError) {
    console.error(`[send-swap-email] reminders: due list unavailable — ${dueError.message}`);
    return jsonResponse({ error: "Due list unavailable." }, 500);
  }

  const ids = ((due ?? []) as { invitation_id: number }[]).map((r) => r.invitation_id);
  let sent = 0, suppressed = 0, skipped = 0, failed = 0;

  for (const id of ids) {
    const { data, error } = await supabase
      .from("family_invitations")
      .select(INVITATION_COLUMNS)
      .eq("id", id)
      .single();
    // The row may have moved since the list was read (accepted, declined,
    // purged): it simply is not due any more.
    if (error || !data || !data.email || data.accepted_at || data.revoked_at
        || new Date(data.expires_at) <= new Date()) {
      skipped++;
      continue;
    }

    const { data: pv, error: pvError } = await supabase
      .rpc("invitation_preview_data", { p_invitation_id: id });
    if (pvError || !pv) {
      // Without the preview there is no reminder worth sending; the row stays
      // due and is tried again next hour.
      console.error(`[send-swap-email] reminders: preview unavailable for ${id} — ${pvError?.message ?? "no data"}`);
      skipped++;
      continue;
    }

    const lang       = resolveLang(data.profiles?.language_effective);
    const t          = swapText(lang);
    const inviterRaw = data.profiles?.full_name ?? t.fallbackOtherCaregiver;
    const familyName = escapeHtml(data.families?.name ?? t.fallbackFamily);
    const roleName   = escapeHtml(roleLabel(lang, data.roles?.role, data.roles?.label_pt)
      || (data.roles?.role ?? ""));
    const inviteLink = `${appUrl}/register?invite=${data.token}`;
    const expiresBr  = formatDateIn(lang, String(data.expires_at).slice(0, 10));
    const message    = warmInvitation(lang, pv as PreviewData, roleName, familyName, inviteLink,
      expiresBr, inviterRaw, "reminder");

    let delivered: boolean;
    try {
      delivered = await sendEmail(resendKey, fromEmail, fromName, { to: data.email, ...message });
    } catch (err) {
      // A refusal (the account's daily quota, most likely) would refuse the
      // rest too: stop, stamp nothing, and the next hour picks them up again.
      console.error(`[send-swap-email] reminders: Resend refused — ${String(err)}`);
      failed++;
      break;
    }

    const { error: stampError } = await supabase
      .rpc("invitee_reminder_sent", { p_invitation_id: id });
    if (stampError) {
      console.error(`[send-swap-email] reminders: ${id} sent but not stamped — ${stampError.message}`);
    }
    if (delivered) sent++; else suppressed++;
  }

  // S-13: counts only, never an address.
  console.log(`[send-swap-email] reminders — due=${ids.length} sent=${sent} suppressed=${suppressed} skipped=${skipped} failed=${failed}`);
  return jsonResponse({ sent, suppressed, skipped, failed });
}

interface EmailMessage {
  to: string;
  subject: string;
  html: string;
}

/**
 * U-69 — the caregiver invitation in the preview's voice. Subject and lead name
 * the child (owner, 01/12/2026: the child in the subject); the grid is the plan
 * as it stood when the message left, and says so. [preview] is the RPC's
 * answer, first names only; [roleName] and [familyName] arrive escaped; the
 * subject is plain text and takes the raw names, on one line.
 *
 * F-113: [mode] `reminder` is the one reminder — its own subject, a lead that
 * says the invitation is still open, and "the only reminder" at the end. Both
 * modes carry the decline line (owner, 03/12/2026: in both e-mails).
 */
function warmInvitation(lang: Lang, preview: PreviewData, roleName: string, familyName: string,
  inviteLink: string, expiresBr: string, inviterFullName: string,
  mode: "invitation" | "reminder"): { subject: string; html: string } {
  const t = swapText(lang);
  const reminder = mode === "reminder";
  const inviterRaw = (preview.inviter_name ?? "").trim() || t.fallbackOtherCaregiver;
  const childrenRaw = joinNames(preview.children.map((c) => c.first_name), t.and);
  const subject = (reminder
    ? (childrenRaw ? t.subjInvitationReminderChild(inviterRaw, childrenRaw) : t.subjInvitationReminderFamily(inviterRaw))
    : (childrenRaw
      ? t.subjInvitationChild(inviterRaw, childrenRaw)
      : t.subjInvitationFamily(inviterRaw, preview.family_name))).replace(/\s+/g, " ").trim();
  // F-113: GET only opens the page; its button is what declines.
  const declineLink = `${inviteLink}&decline=1`;

  const inviter = escapeHtml(inviterRaw);
  const children = childrenRaw == null ? null : escapeHtml(childrenRaw);
  const invitee = escapeHtml((preview.invitee_name ?? "").trim());
  const strips = previewStrips(preview);
  const span = previewRange(preview);
  const range = t.invitationRange(formatDateIn(lang, span.from), formatDateIn(lang, span.to));
  const grids = strips.map((s) => calendarBox({
    caption: s.childNames.length === 0
      ? t.invitationCalendarTitle
      : s.childNames.length === 1
      ? t.invitationStripChild(s.childNames[0])
      : t.invitationStripChildren(joinNames(s.childNames, t.and) ?? ""),
    range,
    weekdays: t.invitationWeekdays,
    rows: s.rows,
    legend: stripLegend(preview, s, t.invitationLegendYou),
  })).join("\n     ");

  const lead = reminder
    ? (children ? t.invitationReminderLeadChild(inviter, children, expiresBr) : t.invitationReminderLeadFamily(inviter, expiresBr))
    : (children ? t.invitationLeadChild(inviter, children) : t.invitationLeadFamily(inviter));

  const html = baseTemplate(lang, reminder ? t.invitationReminderTitle : t.invitationTitle,
    `${heading(invitee ? t.invitationHello(invitee) : t.invitationHelloAnon)}
     ${paragraph(lead)}
     ${roleName ? paragraph(t.invitationRoleIn(roleName, familyName)) : ""}
     ${grids}
     ${strips.length ? small(t.invitationCalendarAsOf(formatDateIn(lang, preview.today))) : ""}
     ${reminder ? "" : paragraph(t.invitationPointsLead, "after")}
     ${reminder ? "" : list(t.invitationPoints)}
     ${paragraph(t.invitationFree, "last")}
     ${button(inviteLink, t.invitationViewButton)}
     ${small(reminder
      ? `${smallLink(t.invitationLearnMoreUrl, t.invitationLearnMore)}.`
      : `${t.invitationOpenUntil(expiresBr)} ${smallLink(t.invitationLearnMoreUrl, t.invitationLearnMore)}.`)}
     ${small(`${t.invitationDeclineLead} ${smallLink(declineLink, t.invitationDeclineLink)}.`)}
     ${reminder ? small(t.invitationReminderOnlyOnce) : ""}
     ${small(`${t.invitationLinkFallback}<br/>${rawUrl(inviteLink)}`)}
     ${small(t.invitationSafety(escapeHtml(inviterFullName)), true)}
     ${small(`${t.invitationPrivacyPlaceholder} ${smallLink("https://entrelares.app/privacidade", t.invitationPrivacyLink)}.`, true)}`
  );
  return { subject, html };
}

/** Returns true when the message was handed to Resend, false when suppressed (T-49). */
async function sendEmail(
  apiKey: string,
  fromEmail: string,
  fromName: string,
  email: EmailMessage
): Promise<boolean> {
  // T-49: the test suite's recipients never reach Resend — see _shared/mail.ts.
  // S-13: log the subject, never the address.
  if (isTestRecipient(email.to)) {
    console.log(`[send-swap-email] test recipient — Resend call suppressed (subject="${email.subject}")`);
    return false;
  }

  const res = await fetch(RESEND_API_URL, {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from:    `${fromName} <${fromEmail}>`,
      to:      [email.to],
      subject: email.subject,
      html:    email.html,
    }),
  });

  if (!res.ok) {
    const body = await res.text();
    throw new Error(`Resend error ${res.status}: ${body}`);
  }
  return true;
}

// -- HTML template -----------------------------------------------------------
// The markup is written ONCE and shared by both languages; only the text comes
// from _shared/i18n.ts, keyed by the RECIPIENT's language.
//
// U-26: and no style lives here at all. Every element comes from
// _shared/email_layout.ts, the one layer all the senders share, so a dark-mode
// fix cannot land in one sender and miss the others.

function baseTemplate(lang: Lang, title: string, body: string): string {
  const c = common(lang);
  return emailDocument({ htmlLang: c.htmlLang, title, body, footer: [c.automaticNote] });
}

function templateInvitation(lang: Lang, inviterName: string, familyName: string, roleName: string, inviteLink: string, expiresBr: string, validDays: number, forPlaceholder = false, asViewer = false): string {
  const t = swapText(lang);
  const roleLine = roleName ? paragraph(t.invitationRole(roleName)) : "";
  const privacy = forPlaceholder ? t.invitationPrivacyPlaceholder : t.invitationPrivacy;
  return baseTemplate(lang, t.invitationTitle,
    `${heading(t.invitationHeading)}
     ${paragraph((asViewer ? t.invitationBodyViewer : t.invitationBody)(inviterName, familyName))}
     ${roleLine}
     ${paragraph(t.invitationExpiry(validDays, expiresBr), "last")}
     ${button(inviteLink, t.invitationButton)}
     ${small(`${t.invitationLinkFallback}<br/>${rawUrl(inviteLink)}`)}
     ${small(t.invitationSafety(inviterName), true)}
     ${small(`${privacy} ${smallLink("https://entrelares.app/privacidade", t.invitationPrivacyLink)}.`, true)}`
  );
}
