// T-99 — the weekly sales bulletin, e-mailed to the OPERATOR.
//
// WHY. The acquisition chain of October (F-77, F-78, F-80) needs a number to
// move, and every reading so far was hand-written SQL in production. Once a
// week this function reads ONE aggregate (`admin_weekly_sales_bulletin`, the
// week that just ended vs the one before, a 4-week trend and a snapshot) and
// e-mails it to the operator's address. It is about the business, never sent
// to a user — outside F-59's scope.
//
// WHAT LEAVES. Counts, dates and closed enums only (F-69's rule, owner
// 02/10/2026): no family or member name, no e-mail, no note, no family id. The
// aggregate is held to that by the DB gate (closed key list + a free-text
// marker), and this file only formats numbers into the shared layout (U-26) —
// there is no user data to escape. The footer names the three readings no API
// gives us (Play acquisition, Search Console, Umami), with their direct URLs.
//
// WHEN. pg_cron `weekly-bulletin`, Monday 12:00 UTC = 09:00 in Brasília, with
// the Vault secret key on `apikey` — so verify_jwt is off and the key is checked
// here (S-16), the F-70 shape. Body (all optional):
//   · `week_start` "YYYY-MM-DD" — another week (normalised to its Monday);
//   · `dry_run` true — build and RETURN the subject and HTML, send nothing and
//     stamp nothing. The DB gate uses it: the gate's dummy Resend key and the
//     real operator inbox must never meet.
//
// ONCE PER WEEK. The week is claimed in `weekly_bulletin_sends` before the
// send and released if Resend refuses, so a re-run of the same week sends
// nothing. The kill switch `ops.weekly_bulletin.enabled` (operator console)
// makes a real run exit quietly; a dry run ignores it.
//
// THE ASAAS KEY (T-120, 12/12/2026). Every REAL run first reads the account's
// registration status with `ASAAS_API_KEY` (`asaas_key.ts`): the read keeps the
// key from being disabled for lack of use, and its answer is a line of the
// bulletin. It runs BEFORE the kill switch, so a bulletin switched off cannot
// bring the expiry back — and then a refused key still reaches the operator in
// a short alert of its own. A dry run never calls Asaas.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { secretKey } from "../_shared/keys.ts";
import { isSecretKeyCaller } from "../_shared/auth.ts";
import { isTestRecipient } from "../_shared/mail.ts";
import { banner, emailDocument, heading, list, paragraph, small, smallLink } from "../_shared/email_layout.ts";
import { alertSubjectOf, type AsaasKeyCheck, asaasKeyLine, checkAsaasKey, needsAlert } from "./asaas_key.ts";

const RESEND_API_URL = "https://api.resend.com/emails";
const OPERATOR_INBOX = "contato@entrelares.app";
const SWITCH_KEY = "ops.weekly_bulletin.enabled";

/** The three readings only a person can take — copied from CLAUDE.md's console table. */
const MANUAL_READINGS: Array<{ label: string; url: string; what: string }> = [
  {
    label: "Play Console — ficha da loja e aquisição",
    url: "https://play.google.com/console/u/0/developers/5188946194088545235/app/4976020657794164634/store-listings?metric=METRIC_ACQUISITION",
    what: "visitas à ficha e instalações da semana",
  },
  {
    label: "Google Search Console — desempenho",
    url: "https://search.google.com/search-console/performance/search-analytics?resource_id=sc-domain%3Aentrelares.app",
    what: "cliques e impressões da busca",
  },
  {
    label: "Umami — app (web.entrelares.app)",
    url: "https://cloud.umami.is/analytics/us/websites/6fdd6c5a-4bce-449f-8188-3b7399a859d8",
    what: "visitantes e eventos do app na web",
  },
];

// ── The aggregate's shape (supabase/migrations/20261002190000_t99_weekly_bulletin.sql)

interface Week {
  week_start: string;
  families_created: number;
  first_channel: { android: number; web: number; web_installed: number; none: number };
  planned_within_7d: number;
  invitations_sent: number;
  invitations_accepted: number;
  active_families: number;
  conversions: {
    total: number;
    during_trial: number;
    by_rail: { asaas: number; play: number };
    by_cycle: { monthly: number; annual: number; single: number; unknown: number };
  };
  cancellations: number;
  overdue_started: number;
  trial_reminders: { d7: number; d1: number; ended: number };
  unplanned_nudges: number;
}

interface TrendPoint {
  week_start: string;
  families_created: number;
  active_families: number;
  invitations_sent: number;
  conversions_total: number;
}

interface Bulletin {
  report_version: number;
  generated_at: string;
  week_start: string;
  week_end: string;
  this_week: Week;
  previous_week: Week;
  trend: TrendPoint[];
  snapshot: {
    families_total: number;
    paying_families: number;
    trials_ending_7d: number;
    dunning: number;
  };
  // F-80: families attributed to a referral in the week; null while
  // `feature.referral` is off (the module is dark until policy 2.1).
  referrals: number | null;
  // T-101: the real cohort per acquisition source, cumulative since its
  // start, and the testers apart. Absent only on a stack older than T-101.
  real_cohort?: RealCohort;
}

interface CohortStats {
  families: number;
  planned_7d: number;
  invited: number;
  invitee_joined: number;
  // F-108: the invite step in the family's first 7 days. Absent on a stack
  // older than F-108 — the line then omits them.
  pending_no_invite_7d?: number;
  invited_7d?: number;
  invitee_joined_7d?: number;
  // F-112: an invitation of the family opened by its invitee in those 7 days.
  // Counted from 30/11/2026 (the instrument's start); absent on an older stack.
  invitations_opened_7d?: number;
  // F-113: the one reminder e-mail left / an invitation was declined, in those
  // 7 days. Counted from 03/12/2026; absent on an older stack.
  invitee_reminded_7d?: number;
  invitations_declined_7d?: number;
  paid: number;
  referred_others: number;
  // T-119: activation. Absent on a stack older than T-119 — the activation
  // line is then omitted. Windows come in pairs: the families whose window is
  // OVER and, among them, those that did the step (F-111 reads the 7-day one).
  founder_email?: number;
  founder_email_confirmed?: number;
  families_7d_done?: number;
  invitee_joined_7d_done?: number;
  two_caregivers?: number;
  push_both?: number;
  caregivers?: number;
  caregivers_with_push?: number;
  swap_asked?: number;
  first_swap_by_hand?: number;
  first_swap_auto?: number;
  first_swap_cancelled?: number;
  first_swap_open?: number;
  families_14d_done?: number;
  active_week2?: number;
  families_28d_done?: number;
  active_week4?: number;
}

interface RealCohort {
  start: string;
  by_source: Record<string, CohortStats & { created_week: number }>;
  test_cohort: CohortStats;
}

/** The closed vocabulary of `families.acquisition_source`, in reading order. */
const SOURCES: Array<{ key: string; label: string }> = [
  { key: "google_app", label: "Google — campanha de app" },
  { key: "google_search", label: "Google — busca" },
  { key: "meta", label: "Meta (Instagram)" },
  { key: "referral", label: "Indicação" },
  { key: "organic", label: "Orgânico (sem anúncio)" },
  { key: "unknown", label: "Origem não reconhecida" },
];

/** "N famílias · planejaram em 7 dias X · …" — every rate with its sample. */
function cohortLine(c: CohortStats): string {
  return `<strong>${c.families}</strong> famílias · planejaram em 7 dias ${c.planned_7d}` +
    ` · convidaram ${c.invited} · convidado entrou ${c.invitee_joined}` +
    (c.invited_7d === undefined ? "" :
      ` · em 7 dias: pendente sem convite ${c.pending_no_invite_7d ?? 0}` +
      `, convite criado ${c.invited_7d}` +
      (c.invitations_opened_7d === undefined ? "" : `, convite aberto ${c.invitations_opened_7d}`) +
      (c.invitee_reminded_7d === undefined ? "" : `, lembrete ao convidado ${c.invitee_reminded_7d}`) +
      (c.invitations_declined_7d === undefined ? "" : `, convite recusado ${c.invitations_declined_7d}`) +
      `, convidado entrou ${c.invitee_joined_7d ?? 0}`) +
    ` · pagaram ${c.paid} · indicaram ${c.referred_others}`;
}

/** "X de N (P%)" — a rate never leaves without its sample. */
export function ofN(x: number, n: number): string {
  return n > 0 ? `${x} de ${n} (${Math.round((100 * x) / n)}%)` : `${x} de ${n}`;
}

/**
 * T-119: the activation funnel of a cohort, in the order a family walks it.
 * Empty when the aggregate predates T-119.
 */
export function activationLine(c: CohortStats): string {
  if (c.families_7d_done === undefined) return "";
  const n = (v: number | undefined) => v ?? 0;
  return `Ativação: e-mail confirmado ${ofN(n(c.founder_email_confirmed), n(c.founder_email))} fundadores por e-mail` +
    ` · convidado entrou em 7 dias ${ofN(n(c.invitee_joined_7d_done), n(c.families_7d_done))} famílias com 7 dias completos` +
    ` · push nas duas pontas ${ofN(n(c.push_both), n(c.two_caregivers))} famílias com 2+ responsáveis` +
    ` · responsáveis com push ${ofN(n(c.caregivers_with_push), n(c.caregivers))}` +
    ` · pediram troca ${n(c.swap_asked)} (1º pedido: respondido à mão ${n(c.first_swap_by_hand)}` +
    `, aprovado no prazo ${n(c.first_swap_auto)}, cancelado ${n(c.first_swap_cancelled)}` +
    `, em aberto ${n(c.first_swap_open)})` +
    ` · ativa na 2ª semana ${ofN(n(c.active_week2), n(c.families_14d_done))}` +
    ` · ativa na 4ª semana ${ofN(n(c.active_week4), n(c.families_28d_done))}`;
}

/** The sources partition the cohort, so every count adds up into a total. */
export function sumCohort(parts: CohortStats[]): CohortStats {
  const total: Record<string, number> = {};
  for (const part of parts) {
    for (const [k, v] of Object.entries(part)) {
      if (typeof v === "number") total[k] = (total[k] ?? 0) + v;
    }
  }
  return total as unknown as CohortStats;
}

/** One cohort: its counts, then (T-119) its activation funnel below them. */
function cohortItem(head: string, c: CohortStats): string {
  const activation = activationLine(c);
  return activation === "" ? head : `${head}<br>${activation}`;
}

export function cohortHtml(r: RealCohort | undefined): string {
  if (!r) return "";
  const present = SOURCES.map(({ key }) => r.by_source?.[key])
    .filter((c): c is CohortStats & { created_week: number } => c !== undefined);
  const total = sumCohort(present);
  const lines = SOURCES.map(({ key, label }) => {
    const c = r.by_source?.[key];
    if (!c) return `${label}: sem dados`;
    return cohortItem(`${label}: ${cohortLine(c)} (criadas nesta semana: ${c.created_week})`, c);
  });
  return `${paragraph(`<strong>Turma real, por origem</strong> (famílias criadas desde ${ddmmyyyy(r.start)}, acumulado até agora)`)}
      ${list([cohortItem(`<strong>Total</strong>: ${cohortLine(total)}`, total), ...lines])}
      ${paragraph("<strong>Turma de teste</strong> (criadas antes dessa data — testadores internos)")}
      ${list([cohortItem(cohortLine(r.test_cohort), r.test_cohort)])}`;
}

/** One message to the operator through Resend; false (and a log line) when it did not leave. */
async function sendToOperator(to: string, subject: string, html: string): Promise<boolean> {
  if (isTestRecipient(to)) return true;
  try {
    const resendKey = Deno.env.get("RESEND_API_KEY");
    if (!resendKey) throw new Error("RESEND_API_KEY secret is not configured.");
    const fromEmail = Deno.env.get("RESEND_FROM_EMAIL") ?? "noreply@entrelares.app";
    const fromName = Deno.env.get("RESEND_FROM_NAME") ?? "Entrelares";
    const res = await fetch(RESEND_API_URL, {
      method: "POST",
      headers: { "Authorization": `Bearer ${resendKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({ from: `${fromName} <${fromEmail}>`, to: [to], subject, html }),
    });
    if (!res.ok) throw new Error(`Resend error ${res.status}: ${await res.text()}`);
    return true;
  } catch (err) {
    console.error(`[weekly-bulletin] send failed — ${err instanceof Error ? err.message : err}`);
    return false;
  }
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/** "2026-09-28" → "28/09". */
function ddmm(iso: string): string {
  const [, m, d] = iso.split("-");
  return `${d}/${m}`;
}

/** "2026-09-28" → "28/09/2026". */
function ddmmyyyy(iso: string): string {
  const [y, m, d] = iso.split("-");
  return `${d}/${m}/${y}`;
}

/** "<strong>N</strong> (semana anterior: M)". */
function vs(now: number, before: number): string {
  return `<strong>${now}</strong> (semana anterior: ${before})`;
}

export function subjectOf(b: Bulletin, envPrefix: string, asaas?: AsaasKeyCheck): string {
  const alert = needsAlert(asaas) ? " · atenção: chave da API Asaas" : "";
  return `${envPrefix}Boletim semanal — semana de ${ddmm(b.week_start)} a ${ddmm(b.week_end)}${alert}`;
}

/** T-120: the alert sent INSTEAD of the bulletin when the bulletin is switched off. */
export function alertHtmlOf(asaas: AsaasKeyCheck): string {
  return emailDocument({
    htmlLang: "pt-BR",
    title: "Alerta — chave da API Asaas",
    body: `${heading("Chave da API Asaas", "danger")}
      ${paragraph(asaasKeyLine(asaas))}
      ${small("Este alerta sai mesmo com o boletim semanal desligado: a consulta semanal à Asaas é o que" +
        " mantém a chave em uso, e uma chave parada deixa a família sem conseguir assinar pela web.", true)}`,
    footer: [
      "Enviado às segundas-feiras ao operador do Entrelares, só quando a chave não responde.",
      `O boletim está desligado pela chave ${SWITCH_KEY} no console de operação.`,
    ],
  });
}

export function htmlOf(b: Bulletin, asaas?: AsaasKeyCheck): string {
  const w = b.this_week;
  const p = b.previous_week;
  const s = b.snapshot;

  const acquisition = list([
    `Famílias criadas: ${vs(w.families_created, p.families_created)}`,
    `Primeiro canal dessas famílias: Android ${w.first_channel.android} · web ${w.first_channel.web}` +
      ` · web instalado ${w.first_channel.web_installed} · sem uso registrado ${w.first_channel.none}`,
    `Planejaram nos primeiros 7 dias: <strong>${w.planned_within_7d}</strong> de ${w.families_created}` +
      ` (até agora; semana anterior: ${p.planned_within_7d} de ${p.families_created})`,
    `Convites enviados: ${vs(w.invitations_sent, p.invitations_sent)}`,
    `Convites aceitos: ${vs(w.invitations_accepted, p.invitations_accepted)}`,
  ]);

  const usage = list([
    `Famílias ativas (algum membro usou o app na semana): ${vs(w.active_families, p.active_families)}`,
    `Famílias no total: <strong>${s.families_total}</strong> · pagantes agora: <strong>${s.paying_families}</strong>`,
  ]);

  const sales = list([
    `Avaliações Premium que terminam nos próximos 7 dias: <strong>${s.trials_ending_7d}</strong>`,
    `Primeiro pagamento (avaliação → pago): ${vs(w.conversions.total, p.conversions.total)}` +
      `; ainda durante a avaliação: ${w.conversions.during_trial}`,
    `Por trilho: web (Asaas) ${w.conversions.by_rail.asaas} · Play ${w.conversions.by_rail.play}`,
    `Por ciclo: mensal ${w.conversions.by_cycle.monthly} · anual ${w.conversions.by_cycle.annual}` +
      ` · Pix avulso ${w.conversions.by_cycle.single} · sem ciclo ${w.conversions.by_cycle.unknown}`,
    `Cancelamentos: ${vs(w.cancellations, p.cancellations)}`,
    `Entraram em atraso: ${vs(w.overdue_started, p.overdue_started)} · em atraso agora: <strong>${s.dunning}</strong>`,
    // T-120: the weekly read that keeps the key alive, and its answer.
    asaasKeyLine(asaas),
  ]);

  const nudges = list([
    `Fim da avaliação (F-77): 7 dias antes ${w.trial_reminders.d7} · 1 dia antes ${w.trial_reminders.d1}` +
      ` · depois do fim ${w.trial_reminders.ended} (semana anterior: ${
        p.trial_reminders.d7 + p.trial_reminders.d1 + p.trial_reminders.ended
      } no total)`,
    `"Falta planejar o primeiro mês" (F-78): ${vs(w.unplanned_nudges, p.unplanned_nudges)}`,
    // F-80: null while `feature.referral` is off — the line says so instead
    // of a zero that would read as a result.
    b.referrals === null
      ? "Indicações (F-80): não medidas — o módulo de indicação está desligado."
      : `Famílias que chegaram por indicação (F-80): <strong>${Number(b.referrals)}</strong>`,
  ]);

  const trend = list(b.trend.map((t) =>
    `Semana de ${ddmm(t.week_start)}: criadas ${t.families_created} · ativas ${t.active_families}` +
    ` · convites ${t.invitations_sent} · primeiros pagamentos ${t.conversions_total}`
  ));

  const readings = list(MANUAL_READINGS.map((r) => `${smallLink(r.url, r.label)} — ${r.what}`));

  return emailDocument({
    htmlLang: "pt-BR",
    title: "Boletim semanal",
    body: `${heading("Boletim semanal")}
      ${needsAlert(asaas) ? banner(asaasKeyLine(asaas), "danger") : ""}
      ${paragraph(
        `Semana de segunda ${ddmmyyyy(b.week_start)} a domingo ${ddmmyyyy(b.week_end)}, no horário de Brasília,` +
          " comparada à semana anterior. Só contagens: nenhum nome, e-mail ou identificador de família.",
      )}
      ${cohortHtml(b.real_cohort)}
      ${paragraph("<strong>Aquisição</strong>")}
      ${acquisition}
      ${paragraph("<strong>Uso</strong>")}
      ${usage}
      ${paragraph("<strong>Vendas</strong>")}
      ${sales}
      ${paragraph("<strong>Avisos automáticos enviados</strong>")}
      ${nudges}
      ${paragraph("<strong>Últimas 4 semanas</strong>")}
      ${trend}
      ${paragraph("<strong>Leituras manuais</strong> (sem API; abrir e anotar)")}
      ${readings}
      ${small("As famílias ativas contam quem abriu o app em qualquer canal. O primeiro pagamento é o primeiro" +
        " registro pago da família no histórico de cobrança, em qualquer trilho. A origem de cada família é" +
        " registrada uma vez, na criação, pelo link ou pela instalação que a trouxe (sem pixel).", true)}`,
    footer: [
      "Enviado toda segunda-feira às 09:00 ao operador do Entrelares.",
      `Para parar: chave ${SWITCH_KEY} no console de operação.`,
    ],
  });
}

serve(async (req: Request) => {
  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = secretKey();
    if (!isSecretKeyCaller(req, serviceKey)) {
      console.warn("[weekly-bulletin] refused — caller did not present the secret key");
      return json({ error: "Não autorizado." }, 401);
    }
    const admin = createClient(supabaseUrl, serviceKey);

    let body: { dry_run?: unknown; week_start?: unknown } = {};
    try {
      body = (await req.json()) ?? {};
    } catch {
      body = {};
    }
    const dryRun = body.dry_run === true;
    const weekStart = typeof body.week_start === "string" && /^\d{4}-\d{2}-\d{2}$/.test(body.week_start)
      ? body.week_start
      : null;

    // T-120: before the kill switch, never on a dry run. The key never leaves
    // this call; the log carries the state and the status code only.
    const asaas = dryRun ? undefined : await checkAsaasKey((name) => Deno.env.get(name));
    if (asaas) {
      console.log(`[weekly-bulletin] asaas key: ${asaas.state}${asaas.status ? ` (${asaas.status})` : ""}`);
    }
    const envName = Deno.env.get("APP_ENVIRONMENT") ?? "Production";
    const envPrefix = envName.toLowerCase() === "production" ? "" : "[Dev] ";
    const to = Deno.env.get("OPERATOR_INBOX") ?? OPERATOR_INBOX;

    if (!dryRun) {
      const { data: enabled, error } = await admin.rpc("setting_bool", {
        p_key: SWITCH_KEY,
        p_default: true,
      });
      if (error) throw new Error(`setting_bool failed: ${error.message}`);
      if (enabled === false) {
        if (asaas && needsAlert(asaas)) {
          // The bulletin is off, the key is not: the alert goes on its own.
          const alerted = await sendToOperator(to, alertSubjectOf(asaas, envPrefix), alertHtmlOf(asaas));
          console.log(`[weekly-bulletin] switched off — asaas key alert ${alerted ? "sent" : "NOT sent"}`);
          return json({ skipped: "disabled", asaas_key: asaas.state, alert_sent: alerted });
        }
        console.log("[weekly-bulletin] switched off — nothing sent");
        return json({ skipped: "disabled", asaas_key: asaas?.state });
      }
    }

    const { data, error } = await admin.rpc("admin_weekly_sales_bulletin", { p_week_start: weekStart });
    if (error) {
      console.error(`[weekly-bulletin] aggregate failed — ${error.message}`);
      return json({ error: error.message }, 500);
    }
    const bulletin = data as Bulletin;

    const subject = subjectOf(bulletin, envPrefix, asaas);
    const html = htmlOf(bulletin, asaas);

    if (dryRun) return json({ dry_run: true, week_start: bulletin.week_start, subject, html });

    // ── Once per week: claim, send, release on failure.
    const { error: claimError } = await admin
      .from("weekly_bulletin_sends")
      .insert({ week_start: bulletin.week_start });
    if (claimError) {
      if (claimError.code === "23505") {
        console.log(`[weekly-bulletin] week ${bulletin.week_start} already sent`);
        return json({ skipped: "already_sent", week_start: bulletin.week_start, asaas_key: asaas?.state });
      }
      throw new Error(`claim failed: ${claimError.message}`);
    }

    if (isTestRecipient(to)) {
      console.log(`[weekly-bulletin] week ${bulletin.week_start} test recipient — Resend call suppressed`);
      return json({ sent: true, week_start: bulletin.week_start, asaas_key: asaas?.state });
    }

    if (!(await sendToOperator(to, subject, html))) {
      await admin.from("weekly_bulletin_sends").delete().eq("week_start", bulletin.week_start);
      return json({ error: "send_failed" }, 502);
    }

    // S-13: the week and a count, never an address.
    console.log(
      `[weekly-bulletin] week ${bulletin.week_start} sent (families_created=${bulletin.this_week.families_created})`,
    );
    return json({ sent: true, week_start: bulletin.week_start, asaas_key: asaas?.state });
  } catch (err) {
    console.error("[weekly-bulletin] unhandled error:", err);
    return json({ error: String(err) }, 500);
  }
});
