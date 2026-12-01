// U-69 — the invitation e-mail's half of the warm preview.
//
// `invitation_preview_data(id)` (SQL) answers what the app's preview reads; this
// module turns that answer into what the e-mail paints: one Sunday-first grid
// per lane of the current mode (F-07) — the family lane, or one per child —
// and the legend of names behind the initials. It is the Deno side of the
// core's `InvitePreviewRules.strips` (packages/entrelares_core), written again
// on purpose because Deno does not call Dart; the strip rules are short and
// both sides read the SAME RPC body, so the e-mail and the screen agree.
//
// Everything a family typed (names, family, role) is HTML-escaped here, before
// it meets the catalogue's markup: the layout inserts what it is given.

import type { CalendarCell } from "./email_layout.ts";

export interface PreviewData {
  family_name: string;
  inviter_name: string | null;
  invitee_id: number;
  invitee_name: string | null;
  role_name: string | null;
  expires_at: string;
  schedule_mode: string;
  today: string; // YYYY-MM-DD, the family's day (São Paulo)
  horizon_days: number;
  children: { id: number; first_name: string }[];
  members: { id: number; first_name: string | null; color_slot: number | null }[];
  days: { date: string; child_id: number | null; profile_id: number }[];
}

export interface PreviewStrip {
  /** The children this grid is for, escaped — several when their plans are identical; empty in a single plan. */
  childNames: string[];
  /** The carer of each day from `today`, null where nobody is planned. */
  carers: (number | null)[];
  /** Sunday-first weeks, seven cells each; null = no day there. */
  rows: (CalendarCell | null)[][];
}

/** `&`, `<`, `>`, `"` and `'` — enough for text inside an element or a quoted attribute. */
export function escapeHtml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

/** "Lia", "Lia e Theo", "Lia, Theo e Nina" — the core's `ChildRules.joinNames`. Empty in, null out. */
export function joinNames(names: string[], and: string): string | null {
  const clean = names.map((n) => n.trim()).filter((n) => n.length > 0);
  if (clean.length === 0) return null;
  if (clean.length === 1) return clean[0];
  return `${clean.slice(0, -1).join(", ")} ${and} ${clean[clean.length - 1]}`;
}

/** The app's `displayInitials` first tier: the first letter, upper case; "?" for nobody. */
function initialOf(name: string | null | undefined): string {
  const first = (name ?? "").trim().charAt(0);
  return first ? first.toLocaleUpperCase("pt-BR") : "?";
}

function addDays(iso: string, n: number): Date {
  const d = new Date(`${iso}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d;
}

/** The grids to paint, or none when nothing is planned in the window (no empty calendar). */
export function previewStrips(p: PreviewData): PreviewStrip[] {
  const memberById = new Map(p.members.map((m) => [m.id, m]));
  const start = addDays(p.today, 0);
  const lane = (childId: number | null): (number | null)[] => {
    const byIndex = new Map<number, number>();
    for (const d of p.days) {
      if ((d.child_id ?? null) !== childId) continue;
      const index = Math.round((addDays(d.date, 0).getTime() - start.getTime()) / 86_400_000);
      if (index >= 0 && index < p.horizon_days) byIndex.set(index, d.profile_id);
    }
    return Array.from({ length: p.horizon_days }, (_, i) => byIndex.get(i) ?? null);
  };
  const toRows = (carers: (number | null)[]): (CalendarCell | null)[][] => {
    const blanks = start.getUTCDay(); // Sunday = 0, the grid's first column
    const cells: (CalendarCell | null)[] = Array(blanks).fill(null);
    carers.forEach((id, i) => {
      const m = id == null ? undefined : memberById.get(id);
      cells.push({
        initial: escapeHtml(id == null ? "?" : initialOf(m?.first_name)),
        slot: id == null ? 0 : (m?.color_slot ?? 0),
        mine: id != null && id === p.invitee_id,
        day: addDays(p.today, i).getUTCDate(),
      });
    });
    while (cells.length % 7 !== 0) cells.push(null);
    const rows: (CalendarCell | null)[][] = [];
    for (let i = 0; i < cells.length; i += 7) rows.push(cells.slice(i, i + 7));
    return rows;
  };
  const planned = (c: (number | null)[]) => c.some((x) => x != null);

  if (p.schedule_mode === "per_child") {
    // Children whose next days are identical share one grid ("Com quem Lia e
    // Theo ficam"): four copies of the same weeks read as noise, not care.
    const groups: { names: string[]; carers: (number | null)[] }[] = [];
    for (const c of p.children) {
      const carers = lane(c.id);
      if (!planned(carers)) continue;
      const key = JSON.stringify(carers);
      const same = groups.find((g) => JSON.stringify(g.carers) === key);
      if (same) same.names.push(escapeHtml(c.first_name));
      else groups.push({ names: [escapeHtml(c.first_name)], carers });
    }
    return groups.map((g) => ({ childNames: g.names, carers: g.carers, rows: toRows(g.carers) }));
  }
  const carers = lane(null);
  return planned(carers) ? [{ childNames: [], carers, rows: toRows(carers) }] : [];
}

/** Who each colour of [strip] is, in the order they first appear; the reader marked by [you]. */
export function stripLegend(p: PreviewData, strip: PreviewStrip, you: (name: string) => string):
  { cell: CalendarCell; label: string }[] {
  const memberById = new Map(p.members.map((m) => [m.id, m]));
  const order: number[] = [];
  for (const id of strip.carers) {
    if (id != null && memberById.has(id) && !order.includes(id)) order.push(id);
  }
  return order.map((id) => {
    const m = memberById.get(id)!;
    const name = escapeHtml((m.first_name ?? "").trim() || "?");
    const mine = id === p.invitee_id;
    return {
      cell: { initial: escapeHtml(initialOf(m.first_name)), slot: m.color_slot ?? 0, mine },
      label: mine ? you(name) : name,
    };
  });
}

/** The window's first and last day, as YYYY-MM-DD. */
export function previewRange(p: PreviewData): { from: string; to: string } {
  const iso = (d: Date) => d.toISOString().slice(0, 10);
  return { from: iso(addDays(p.today, 0)), to: iso(addDays(p.today, p.horizon_days - 1)) };
}
