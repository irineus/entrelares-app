// T-120 — the weekly read that keeps the production Asaas API key alive, and
// tells the operator when it stopped working.
//
// WHY. Asaas disables a key nobody used for 3 months (it then answers 401) and
// expires it for good at 6 (docs.asaas.com/docs/api-keys, updated 09/10/2026).
// `billing-checkout` is the only other caller of `ASAAS_API_KEY`, and only when
// a family subscribes or cancels on the web — so on 06/12/2026, three months
// after the last checkout (07/09), the production key was disabled, and the
// operator learned it from Asaas' e-mail, not from us. While it is off, every
// web checkout fails and the web is the only door for an iPhone reader (T-40).
//
// WHAT. One authenticated GET of the account's REGISTRATION status — no money
// figure, nothing created or changed, no family data (owner, 12/12/2026). The
// answer's body is never read: the status code is the whole result.
//
// WHERE. `weekly-bulletin` calls it on every REAL run, before the kill switch
// `ops.weekly_bulletin.enabled` is read — switching the bulletin off must not
// bring the expiry back — and never on a dry run. With no key configured (the
// DB gate's local stack) nothing is called and the state says so.

/** Asaas' "Consultar situação cadastral da conta" — permission ACCOUNT_INFO:READ. */
export const ASAAS_KEY_PROBE_PATH = "/myAccount/status/";

/** Same default as `billing-checkout`: production must OPT IN via ASAAS_API_URL. */
export const ASAAS_SANDBOX_URL = "https://api-sandbox.asaas.com/v3";

const PROBE_TIMEOUT_MS = 10_000;

/**
 * · `ok` — the key authenticated (2xx);
 * · `refused` — 401/403: disabled, expired or revoked;
 * · `error` — any other status, a timeout or no answer: not confirmed;
 * · `not_configured` — no `ASAAS_API_KEY` in this environment, nothing called.
 */
export type AsaasKeyState = "ok" | "refused" | "error" | "not_configured";

export interface AsaasKeyCheck {
  state: AsaasKeyState;
  /** The HTTP status Asaas answered, when it answered. */
  status?: number;
}

export async function checkAsaasKey(
  env: (name: string) => string | undefined,
  fetchFn: typeof fetch = fetch,
): Promise<AsaasKeyCheck> {
  const key = env("ASAAS_API_KEY");
  if (!key) return { state: "not_configured" };
  const base = (env("ASAAS_API_URL") ?? ASAAS_SANDBOX_URL).replace(/\/$/, "");
  try {
    const res = await fetchFn(`${base}${ASAAS_KEY_PROBE_PATH}`, {
      method: "GET",
      headers: { "access_token": key },
      signal: AbortSignal.timeout(PROBE_TIMEOUT_MS),
    });
    // The body carries the account's statuses; we need none of it.
    await res.body?.cancel();
    if (res.ok) return { state: "ok", status: res.status };
    if (res.status === 401 || res.status === 403) return { state: "refused", status: res.status };
    return { state: "error", status: res.status };
  } catch {
    return { state: "error" };
  }
}

/** A refused or unconfirmed key reaches the operator even with the bulletin off. */
export function needsAlert(check: AsaasKeyCheck | undefined): boolean {
  return check?.state === "refused" || check?.state === "error";
}

const KEYS_SCREEN = "Asaas → Integrações → Chaves de API";
const REQUEST_LOG = "Asaas → Integrações → Logs de requisições";

/**
 * The bulletin's line (HTML, composed by the shared layout's `list`). `undefined`
 * is a dry run, which never calls Asaas.
 */
export function asaasKeyLine(check: AsaasKeyCheck | undefined): string {
  if (!check) return "Chave da API Asaas: não verificada nesta prévia (a prévia não chama a Asaas).";
  switch (check.state) {
    case "ok":
      return "Chave da API Asaas: <strong>ativa</strong>. A consulta semanal também evita que a Asaas" +
        " a desabilite por falta de uso.";
    case "refused":
      return `Chave da API Asaas: <strong>RECUSADA (HTTP ${check.status})</strong> — o checkout web e o` +
        ` cancelamento pelo app estão parados. Reabilitar em ${KEYS_SCREEN}. Se ela já tiver expirado` +
        " (6 meses sem uso), gerar uma chave nova e trocar o secret ASAAS_API_KEY do projeto.";
    case "error":
      return `Chave da API Asaas: <strong>não confirmada</strong> — a consulta ${
        check.status ? `respondeu HTTP ${check.status}` : "não teve resposta"
      }. Conferir em ${REQUEST_LOG}.`;
    case "not_configured":
      return "Chave da API Asaas: não verificada — ASAAS_API_KEY não está configurada neste ambiente.";
  }
}

/** The short alert's subject, sent only when the bulletin itself is switched off. */
export function alertSubjectOf(check: AsaasKeyCheck, envPrefix: string): string {
  return `${envPrefix}Alerta — chave da API Asaas ${check.state === "refused" ? "recusada" : "não confirmada"}`;
}
