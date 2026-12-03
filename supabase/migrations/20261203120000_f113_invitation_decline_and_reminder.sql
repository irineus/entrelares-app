-- =============================================================================
-- F-113 — a respectful "no", and at most one reminder to the invitee.
--
-- Closes the second-caregiver activation set (F-112 → U-69 + L-54 → U-70 +
-- U-71 → F-113). The owner, 30/11/2026: a reminder to whoever received the
-- invitation and did not join is possible, BUT without being invasive, and
-- respecting a second caregiver who simply does not want to join.
--
-- What this adds:
--   1. `decline_invitation(token)` — anonymous, the token is the capability
--      (U-69's preview already reads by it). Only a caregiver invitation for a
--      pending member (F-56/F-108), open, and never by a live member of the
--      inviting family. It stamps `declined_at` AND `revoked_at`: every path
--      that asks "is this invitation still open?" already reads `revoked_at`
--      (the four claim paths through `invitation_claimable_by`, F-88's offer,
--      `get_invite_info`, `invitation_preview`, F-101's expiry notice, F-112's
--      nudges, `register-invitee`, `send-swap-email`, the app's invitation
--      list on every build), so a declined row is closed everywhere at once,
--      and `declined_at` says it was the invitee who closed it. The owner,
--      03/12/2026: the card leaves the Família list (the pending member's ⋮
--      offers "Convidar" again), and a new invitation is a new row (F-101).
--      No reason is asked and nothing typed is stored.
--   2. The inviter hears it ONCE, gently: `invitation_nudge` kind `declined`
--      (no new push type — F-112's type, its dispatcher filter and its
--      Família landing). Push + in-app, no e-mail (F-59). The tap opens
--      Família (owner, 03/12/2026), where the invitation is already gone.
--   3. The audit trigger does NOT log a declined row as `invitation_revoked`:
--      nobody revoked it, and the family's account timeline (F-61, the PDF's
--      section 2) would have said so with no author.
--   4. `invite_token_status` answers `declined`, and
--      `invitation_declined_inviter(token)` the inviter's FIRST name, so the
--      link opened again shows a calm page ("peça um novo convite a Ana" —
--      owner, 03/12/2026) instead of "invalid". Builds before F-113 compare
--      the status with 'accepted' only, so a new value reads as before.
--   5. ONE reminder e-mail to the invitee per invitation row, only where a
--      channel exists: a caregiver invitation for a pending member, with an
--      address, whose first e-mail LEFT (`email_sent_at`), not opened
--      (`opened_at`), not declined, not accepted/revoked/expired, after
--      `invitation.invitee_reminder_hours` (default 72, 0 or 24–120; 0
--      switches it off). A link invitation gets nothing: the founder is its
--      channel (F-112). F-59's justification for a NEW e-mail type: the
--      invitation is already on the kept list, and an invitee with no account
--      has no other channel at all.
--      `invitee_reminders_due()` picks the rows within the day's cap
--      (`invitation.invitee_reminder_daily_cap`, default 20 — Resend's
--      100/day is per ACCOUNT, shared with both projects' sign-ups and a
--      second product; L-20's cap); `send-swap-email` (emailType
--      `invitation_reminders`, secret key only) sends each and only THEN calls
--      `invitee_reminder_sent()` — state never advances for a message that did
--      not leave (L-20), and a deferred row is simply picked up the next hour,
--      never twice.
--   6. Two ledgers with nothing about the person (family, invitation id,
--      when), like F-112's `invitation_opens`: the S-15 purge erases the
--      never-accepted row at 30 days (declined_at with it — no policy change
--      beyond disclosure, owner 03/12/2026), and the T-99 bulletin counts
--      declines and reminders per family's first 7 days.
--
-- The cron runs HOURLY 12:00–23:00 UTC = 09:00–20:00 in São Paulo, like
-- F-112's: the key is in hours, and the window keeps the inbox quiet at night.
-- =============================================================================

-- ── 1. Columns and ledgers ──────────────────────────────────────────────────

ALTER TABLE public.family_invitations
	ADD COLUMN IF NOT EXISTS declined_at         timestamptz,
	ADD COLUMN IF NOT EXISTS invitee_reminded_at timestamptz;

COMMENT ON COLUMN public.family_invitations.declined_at IS
	'F-113: the invitee declined the invitation (decline_invitation). Always stamped together with revoked_at, so every "is it open" filter closes it; this column says who closed it. Purged with the row (S-15).';
COMMENT ON COLUMN public.family_invitations.invitee_reminded_at IS
	'F-113: when the one reminder e-mail to the invitee left (invitee_reminder_sent, after Resend accepted). Once per row.';

-- A declined row is a closed row: never declined while open.
ALTER TABLE public.family_invitations
	DROP CONSTRAINT IF EXISTS family_invitations_declined_is_closed;
ALTER TABLE public.family_invitations
	ADD CONSTRAINT family_invitations_declined_is_closed
	CHECK (declined_at IS NULL OR revoked_at IS NOT NULL);

CREATE TABLE public.invitation_declines (
	invitation_id bigint PRIMARY KEY,
	family_id     bigint NOT NULL REFERENCES public.families (id) ON DELETE CASCADE,
	declined_at   timestamp with time zone NOT NULL DEFAULT timezone('utc', now())
);

COMMENT ON TABLE public.invitation_declines IS
	'F-113: one row per invitation declined by its invitee — the bulletin''s durable copy of family_invitations.declined_at, which the S-15 purge erases with the row. invitation_id has no FK on purpose (the row it names may be purged). Nothing about the person. Service role only.';

CREATE INDEX invitation_declines_family_idx ON public.invitation_declines (family_id, declined_at);

ALTER TABLE public.invitation_declines ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.invitation_declines FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.invitation_declines TO service_role;

CREATE TABLE public.invitee_reminder_sends (
	invitation_id bigint PRIMARY KEY,
	family_id     bigint NOT NULL REFERENCES public.families (id) ON DELETE CASCADE,
	sent_at       timestamp with time zone NOT NULL DEFAULT timezone('utc', now())
);

COMMENT ON TABLE public.invitee_reminder_sends IS
	'F-113: one row per reminder e-mail that left (after Resend accepted) — the daily cap''s counter and the bulletin''s durable count. invitation_id has no FK on purpose (the row it names may be purged). No address, nothing about the person. Service role only.';

CREATE INDEX invitee_reminder_sends_sent_idx ON public.invitee_reminder_sends (sent_at);
CREATE INDEX invitee_reminder_sends_family_idx ON public.invitee_reminder_sends (family_id, sent_at);

ALTER TABLE public.invitee_reminder_sends ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.invitee_reminder_sends FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.invitee_reminder_sends TO service_role;

-- ── 2. The parameters (T-80 metadata) ───────────────────────────────────────

INSERT INTO public.app_settings
	(key, value, value_type, category, description, is_public, unit, impact, min_value, max_value, help)
VALUES
	('invitation.invitee_reminder_hours', '72', 'int', 'product',
	 'F-113: horas após o e-mail de convite até o único lembrete à pessoa convidada (0 = desligado).',
	 false, 'hours', 'sensitive', 0, 120,
	 jsonb_build_object(
		'controls', 'Quanto tempo depois de o e-mail de convite sair a pessoa convidada recebe UM lembrete por e-mail — só convite de responsável com e-mail, que ainda não foi aberto nem recusado. O lembrete traz os nomes, os próximos dias e um "Não quero participar". Convite por link não recebe nada (quem convidou é o canal). 0 desliga.',
		'shown_at', jsonb_build_array('email'),
		'if_increased', 'O lembrete chega mais tarde, mais perto do fim da validade do convite — e não sai se passar dela.',
		'if_decreased', 'O lembrete chega mais cedo; menos de um dia depois do convite soa como cobrança, por isso o mínimo é 24 h.',
		'takes_effect', 'Servidor na próxima rodada de hora em hora (das 09:00 às 20:00 de Brasília).',
		'caveats', 'Precisa ser 0 (desligado) ou entre 24 e 120. Um lembrete por convite, para sempre; mudar o número não reenvia a quem já recebeu. Se passar da validade do convite (invitation.valid_days), o lembrete nunca sai. Gasta a cota diária do Resend (100 por dia na CONTA, dividida com os cadastros dos dois projetos e com outro produto).',
		'requires', 'invitation.invitee_reminder_daily_cap limita quantos saem por dia.')),
	('invitation.invitee_reminder_daily_cap', '20', 'int', 'product',
	 'F-113: no máximo quantos lembretes de convite saem por dia (dia de Brasília).',
	 false, 'count', 'sensitive', 1, 50,
	 jsonb_build_object(
		'controls', 'O teto diário de e-mails de lembrete à pessoa convidada. O que passa do teto não se perde: sai na próxima rodada com espaço, nunca duas vezes.',
		'shown_at', jsonb_build_array('email'),
		'if_increased', 'Mais lembretes no mesmo dia, gastando mais da cota diária do Resend — que é da conta inteira e também carrega os e-mails de cadastro e de senha.',
		'if_decreased', 'Mais lembretes adiados para o dia seguinte; nenhum é perdido.',
		'takes_effect', 'Servidor na próxima rodada de hora em hora.',
		'caveats', 'A cota do Resend (100 por dia) é da CONTA: os cadastros dos dois projetos e outro produto usam a mesma. O teto é nosso de propósito (L-20), para um dia de muitos lembretes nunca deixar um cadastro sem e-mail.'))
ON CONFLICT (key) DO NOTHING;

-- The rule the range cannot say: 0 (off) or at least a day.
CREATE OR REPLACE FUNCTION public.app_settings_cross_check()
RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	months_free      int := public.setting_int('calendar_months_free', 6);
	months_premium   int := public.setting_int('calendar_months_premium', 24);
	free_seats       int := public.setting_int('free_caregivers', 2);
	max_seats        int := public.setting_int('max_caregivers', 4);
	grace            int := public.setting_int('billing.grace_days', 7);
	grace_warning    int := public.setting_int('billing.grace_warning_days', 2);
	price_monthly    int := public.setting_int('billing.price_monthly_cents', 549);
	price_annual     int := public.setting_int('billing.price_annual_cents', 5490);
	override_free    int := public.setting_int('override_free_days', 7);
	override_premium int := public.setting_int('override_premium_months', 6);
	poll_degraded    int := public.setting_int('sync.poll_seconds_degraded', 25);
	poll_healthy     int := public.setting_int('sync.poll_seconds_healthy', 120);
	muted            jsonb;
	pushable         text;
	muted_type       text;
	anon_hourly      int := public.setting_int('support.anon_hourly', 3);
	anon_daily       int := public.setting_int('support.anon_daily', 10);
	member_hourly    int := public.setting_int('support.member_hourly', 5);
	member_daily     int := public.setting_int('support.member_daily', 20);
	agenda_notes     int := public.setting_int('agenda.free_notes_per_day', 1);
	agenda_max       int := public.setting_int('agenda.max_events_per_day', 20);
	viewers_free     int := public.setting_int('free_viewers', 1);
	viewers_max      int := public.setting_int('max_viewers', 4);
	children_free    int := public.setting_int('children.free_max', 1);
	children_max     int := public.setting_int('children.max_per_family', 6);
	invitee_reminder int := public.setting_int('invitation.invitee_reminder_hours', 72);
BEGIN
	IF months_free > months_premium THEN
		RAISE EXCEPTION 'calendar_months_free (%) precisa ser no máximo calendar_months_premium (%): o plano gratuito não planeja mais longe que o Premium.',
			months_free, months_premium
			USING ERRCODE = 'check_violation';
	END IF;

	IF free_seats > max_seats THEN
		RAISE EXCEPTION 'free_caregivers (%) precisa ser no máximo max_caregivers (%): o gratuito não inclui mais responsáveis que o teto.',
			free_seats, max_seats
			USING ERRCODE = 'check_violation';
	END IF;

	IF grace_warning >= grace THEN
		RAISE EXCEPTION 'billing.grace_warning_days (%) precisa ser menor que billing.grace_days (%): o aviso sai antes do rebaixamento, nunca no mesmo dia.',
			grace_warning, grace
			USING ERRCODE = 'check_violation';
	END IF;

	IF price_annual > 12 * price_monthly THEN
		RAISE EXCEPTION 'billing.price_annual_cents (%) precisa ser no máximo 12 × billing.price_monthly_cents (%): o anual não pode custar mais que doze meses.',
			public.app_settings_format(price_annual, 'cents_brl'),
			public.app_settings_format(12 * price_monthly, 'cents_brl')
			USING ERRCODE = 'check_violation';
	END IF;

	IF override_free > override_premium * 28 THEN
		RAISE EXCEPTION 'override_free_days (%) precisa ser no máximo override_premium_months × 28 (% dias): o gratuito não corrige mais para trás que o Premium.',
			override_free, override_premium * 28
			USING ERRCODE = 'check_violation';
	END IF;
	-- T-83: with the socket up the poll is a safety net, so it is either off
	-- (0) or never MORE frequent than the poll that stands in for a dead socket.
	IF poll_healthy <> 0 AND poll_healthy < poll_degraded THEN
		RAISE EXCEPTION 'sync.poll_seconds_healthy (%) precisa ser 0 (desligado) ou pelo menos sync.poll_seconds_degraded (%): com o socket de pé o poll nunca fica mais frequente que sem ele.',
			poll_healthy, poll_degraded
			USING ERRCODE = 'check_violation';
	END IF;

	-- T-83: `push.disabled_types` may only name a type the dispatcher pushes.
	-- The list is read from the dispatcher's OWN filter, so the twelve types
	-- keep one home (the push mirror tests pin it against push.ts).
	muted := public.setting_text('push.disabled_types', '[]')::jsonb;
	IF jsonb_typeof(muted) <> 'array' THEN
		RAISE EXCEPTION 'push.disabled_types precisa ser uma lista JSON de tipos, como ["swap_requested"].'
			USING ERRCODE = 'check_violation';
	END IF;
	pushable := substring(pg_get_functiondef('public.dispatch_push_notification()'::regprocedure)
	                      from 'NEW\.type NOT IN \(([^)]*)\)');
	FOR muted_type IN SELECT jsonb_array_elements_text(muted) LOOP
		IF pushable IS NULL OR position(quote_literal(muted_type) in pushable) = 0 THEN
			RAISE EXCEPTION 'push.disabled_types: "%" não é um tipo que gera push. Os tipos são os do filtro de dispatch_push_notification.', muted_type
				USING ERRCODE = 'check_violation';
		END IF;
	END LOOP;

	-- T-83: a support limit per hour never exceeds the one per day it lives in.
	IF anon_hourly > anon_daily THEN
		RAISE EXCEPTION 'support.anon_hourly (%) precisa ser no máximo support.anon_daily (%).', anon_hourly, anon_daily
			USING ERRCODE = 'check_violation';
	END IF;
	IF member_hourly > member_daily THEN
		RAISE EXCEPTION 'support.member_hourly (%) precisa ser no máximo support.member_daily (%).', member_hourly, member_daily
			USING ERRCODE = 'check_violation';
	END IF;

	-- F-55 (T-84 rule 2): a free family's notes per day never exceed what any
	-- day may hold at all.
	IF agenda_notes > agenda_max THEN
		RAISE EXCEPTION 'agenda.free_notes_per_day (%) precisa ser no máximo agenda.max_events_per_day (%).', agenda_notes, agenda_max
			USING ERRCODE = 'check_violation';
	END IF;

	IF viewers_free > viewers_max THEN
		RAISE EXCEPTION 'free_viewers (%) precisa ser no máximo max_viewers (%): o gratuito não inclui mais visualizadores que o teto.', viewers_free, viewers_max
			USING ERRCODE = 'check_violation';
	END IF;

	-- F-07: the free plan never registers more children than any family may.
	IF children_free > children_max THEN
		RAISE EXCEPTION 'children.free_max (%) precisa ser no máximo children.max_per_family (%): o gratuito não inclui mais crianças que o teto.', children_free, children_max
			USING ERRCODE = 'check_violation';
	END IF;

	-- F-113: the reminder to the invitee is off (0) or waits at least a day —
	-- sooner than that reads as pressure (owner, 30/11/2026: never invasive).
	IF invitee_reminder <> 0 AND invitee_reminder < 24 THEN
		RAISE EXCEPTION 'invitation.invitee_reminder_hours (%) precisa ser 0 (desligado) ou pelo menos 24: um lembrete antes de um dia soa como cobrança.', invitee_reminder
			USING ERRCODE = 'check_violation';
	END IF;
END;
$$;

-- ── 3. The audit trail never says "revoked" for a declined row ──────────────
-- Body VERBATIM from 20260909171109 (F-61), plus the `declined_at` guard on
-- the revoke branch.

CREATE OR REPLACE FUNCTION public.audit_invitation_changes()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	actor bigint;
BEGIN
	SELECT id INTO actor FROM public.profiles WHERE user_id = auth.uid();

	IF TG_OP = 'INSERT' THEN
		INSERT INTO public.account_logs (family_id, actor_profile_id, target_profile_id, action, new_value)
		VALUES (NEW.family_id, COALESCE(actor, NEW.invited_by), NEW.profile_id, 'invitation_created', NEW.email);
		RETURN NEW;
	END IF;

	-- F-113: a row closed by its INVITEE is not a revocation — nobody in the
	-- family revoked it, and the account timeline would say so with no author.
	IF NEW.revoked_at IS NOT NULL AND OLD.revoked_at IS NULL AND NEW.declined_at IS NULL THEN
		INSERT INTO public.account_logs (family_id, actor_profile_id, target_profile_id, action, new_value)
		VALUES (NEW.family_id, actor, NEW.profile_id, 'invitation_revoked', NEW.email);
	END IF;

	IF NEW.accepted_at IS NOT NULL AND OLD.accepted_at IS NULL THEN
		INSERT INTO public.account_logs (family_id, actor_profile_id, target_profile_id, action, new_value)
		VALUES (NEW.family_id, actor, NEW.profile_id, 'invitation_accepted', NEW.email);
	END IF;

	RETURN NEW;
END;
$$;

ALTER FUNCTION public.audit_invitation_changes() OWNER TO postgres;

-- ── 4. The decline ──────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.decline_invitation(p_token uuid)
RETURNS text
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	inv     public.family_invitations%ROWTYPE;
	v_name  text;
	v_first text;
BEGIN
	SELECT * INTO inv
	  FROM public.family_invitations i
	 WHERE i.token = p_token
	   AND i.member_type = 'full'
	   AND i.profile_id IS NOT NULL
	 FOR UPDATE;

	IF inv.id IS NULL THEN
		RETURN NULL;
	END IF;

	-- The inviter's first name: what the invitee's confirmation says.
	SELECT public.first_word(p.full_name) INTO v_first
	  FROM public.profiles p WHERE p.id = inv.invited_by;

	-- A retry (double tap, a second tab) answers as the first one did.
	IF inv.declined_at IS NOT NULL THEN
		RETURN coalesce(v_first, '');
	END IF;

	IF inv.accepted_at IS NOT NULL OR inv.revoked_at IS NOT NULL
	   OR inv.expires_at <= timezone('utc', now()) THEN
		RETURN NULL;
	END IF;

	-- The inviting family reading its own link does not decline for the other
	-- person (F-112's rule for the opened stamp, here as a refusal).
	IF auth.uid() IS NOT NULL AND EXISTS (
		SELECT 1 FROM public.profiles p
		 WHERE p.user_id = auth.uid()
		   AND p.family_id = inv.family_id
		   AND p.left_at IS NULL
	) THEN
		RAISE EXCEPTION 'Quem já está na família não recusa o convite pela outra pessoa.'
			USING ERRCODE = 'check_violation';
	END IF;

	UPDATE public.family_invitations
	   SET declined_at = timezone('utc', now()),
	       revoked_at  = timezone('utc', now())
	 WHERE id = inv.id;

	INSERT INTO public.invitation_declines (invitation_id, family_id)
	VALUES (inv.id, inv.family_id)
	ON CONFLICT (invitation_id) DO NOTHING;

	-- The inviter hears it once, if still a live caregiver with an account and
	-- the family is not being deleted. Nobody else: the invitation was theirs.
	IF inv.invited_by IS NOT NULL
	   AND EXISTS (
		SELECT 1 FROM public.profiles p
		 WHERE p.id = inv.invited_by
		   AND p.family_id = inv.family_id
		   AND p.left_at IS NULL
		   AND p.user_id IS NOT NULL
		   AND p.membership_type = 'full')
	   AND NOT EXISTS (
		SELECT 1 FROM public.family_deletion_requests d
		 WHERE d.family_id = inv.family_id AND d.status = 'pending') THEN

		-- F-56: the name the admin gave the seat; the address otherwise.
		SELECT NULLIF(btrim(p.full_name), '') INTO v_name
		  FROM public.profiles p WHERE p.id = inv.profile_id;
		v_name := coalesce(v_name, inv.email);

		IF v_name IS NOT NULL THEN
			-- PT-BR sentences byte-identical to the catalog (U-13); the reader's
			-- device rebuilds them from `params` in its own language.
			INSERT INTO public.notifications (recipient_profile_id, type, title, message, params)
			VALUES (inv.invited_by, 'invitation_nudge',
			        'Resposta ao convite',
			        '' || v_name || ' preferiu não entrar por agora. O calendário segue funcionando com você, e você pode convidar de novo quando fizer sentido.',
			        jsonb_build_object('kind', 'declined', 'name', v_name, 'invitation_id', inv.id));
		END IF;
	END IF;

	RETURN coalesce(v_first, '');
END;
$$;

ALTER FUNCTION public.decline_invitation(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.decline_invitation(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.decline_invitation(uuid) TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.decline_invitation(uuid) IS
	'F-113: the invitee declines a caregiver invitation for a pending member — anonymous, the token is the capability. Stamps declined_at and revoked_at (every open-invitation filter then closes it), records invitation_declines, and tells the inviter once (invitation_nudge kind declined, push + in-app). Returns the inviter''s first name ('''' when unknown), the same on a retry; NULL for an unknown, accepted, revoked, expired, viewer or legacy token. Refuses a live member of the inviting family.';

-- ── 5. The link opened again after a decline ────────────────────────────────
-- Body from 20261005110000 (F-88), plus `declined` ahead of `pending`.

CREATE OR REPLACE FUNCTION public.invite_token_status(p_token uuid)
RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
	SELECT CASE
		WHEN i.id IS NULL THEN 'unusable'
		WHEN i.accepted_at IS NOT NULL THEN 'accepted'
		WHEN i.declined_at IS NOT NULL THEN 'declined'
		WHEN i.revoked_at IS NULL AND i.expires_at > timezone('utc', now()) THEN 'pending'
		ELSE 'unusable'
	END
	FROM (SELECT 1) AS one
	LEFT JOIN public.family_invitations i ON i.token = p_token;
$$;

ALTER FUNCTION public.invite_token_status(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.invite_token_status(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.invite_token_status(uuid) TO anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.invitation_declined_inviter(p_token uuid)
RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
	SELECT coalesce(public.first_word(p.full_name), '')
	  FROM public.family_invitations i
	  LEFT JOIN public.profiles p ON p.id = i.invited_by
	 WHERE i.token = p_token
	   AND i.declined_at IS NOT NULL;
$$;

ALTER FUNCTION public.invitation_declined_inviter(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.invitation_declined_inviter(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.invitation_declined_inviter(uuid) TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.invitation_declined_inviter(uuid) IS
	'F-113: for a DECLINED token, the inviter''s first name ('''' when unknown) — the calm page a reopened link shows ("peça um novo convite a Ana"). NULL for any other token. Anonymous: the token is the capability, and a declined row names nothing the preview did not already show.';

-- ── 6. The one reminder to the invitee ──────────────────────────────────────

CREATE OR REPLACE FUNCTION public.invitee_reminders_due(p_family_id bigint DEFAULT NULL)
RETURNS TABLE (invitation_id bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	v_hours int := public.setting_int('invitation.invitee_reminder_hours', 72);
	v_cap   int := public.setting_int('invitation.invitee_reminder_daily_cap', 20);
	v_day   timestamp with time zone :=
		(timezone('America/Sao_Paulo', now())::date)::timestamp AT TIME ZONE 'America/Sao_Paulo';
	v_sent  int;
BEGIN
	IF v_hours <= 0 THEN
		RETURN;
	END IF;

	SELECT count(*) INTO v_sent FROM public.invitee_reminder_sends s WHERE s.sent_at >= v_day;
	IF v_sent >= v_cap THEN
		RETURN;
	END IF;

	RETURN QUERY
	SELECT i.id
	  FROM public.family_invitations i
	  JOIN public.profiles pm ON pm.id = i.profile_id
	 WHERE (p_family_id IS NULL OR i.family_id = p_family_id)
	   -- Only where a channel exists: a caregiver invitation for a pending
	   -- member, with an address whose first message LEFT.
	   AND i.member_type = 'full'
	   AND i.email IS NOT NULL
	   AND i.email_sent_at IS NOT NULL
	   AND i.email_sent_at <= timezone('utc', now()) - make_interval(hours => v_hours)
	   -- Opened is the founder's conversation (F-112); a no is a no.
	   AND i.opened_at IS NULL
	   AND i.declined_at IS NULL
	   AND i.invitee_reminded_at IS NULL
	   AND i.accepted_at IS NULL
	   AND i.revoked_at IS NULL
	   AND i.expires_at > timezone('utc', now())
	   -- The seat is still waiting for this person.
	   AND pm.user_id IS NULL
	   AND pm.left_at IS NULL
	   -- The inviter the e-mail names is still a live caregiver.
	   AND EXISTS (
		SELECT 1 FROM public.profiles p
		 WHERE p.id = i.invited_by
		   AND p.family_id = i.family_id
		   AND p.left_at IS NULL
		   AND p.user_id IS NOT NULL
		   AND p.membership_type = 'full')
	   AND NOT EXISTS (
		SELECT 1 FROM public.family_deletion_requests d
		 WHERE d.family_id = i.family_id AND d.status = 'pending')
	   -- The address already belongs to an account (somebody joined elsewhere).
	   AND NOT EXISTS (
		SELECT 1 FROM public.profiles p
		 WHERE lower(p.email) = lower(i.email)
		   AND p.user_id IS NOT NULL AND p.left_at IS NULL)
	 ORDER BY i.email_sent_at, i.id
	 LIMIT (v_cap - v_sent);
END;
$$;

ALTER FUNCTION public.invitee_reminders_due(bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.invitee_reminders_due(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.invitee_reminders_due(bigint) TO service_role;

COMMENT ON FUNCTION public.invitee_reminders_due(bigint) IS
	'F-113: the invitations whose ONE reminder e-mail is due now, within the day''s cap (invitation.invitee_reminder_daily_cap, São Paulo day): caregiver invitation for a pending member, with an address whose first e-mail left at least invitation.invitee_reminder_hours ago (0 = off), not opened, not declined, not reminded, not accepted/revoked/expired; the inviter still a live caregiver; no pending family deletion. Reads only — send-swap-email stamps through invitee_reminder_sent after Resend accepted. Service role only.';

CREATE OR REPLACE FUNCTION public.invitee_reminder_sent(p_invitation_id bigint)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	v_family bigint;
BEGIN
	UPDATE public.family_invitations
	   SET invitee_reminded_at = timezone('utc', now())
	 WHERE id = p_invitation_id AND invitee_reminded_at IS NULL
	RETURNING family_id INTO v_family;
	IF v_family IS NULL THEN
		RETURN false;
	END IF;

	INSERT INTO public.invitee_reminder_sends (invitation_id, family_id)
	VALUES (p_invitation_id, v_family)
	ON CONFLICT (invitation_id) DO NOTHING;
	RETURN true;
END;
$$;

ALTER FUNCTION public.invitee_reminder_sent(bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.invitee_reminder_sent(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.invitee_reminder_sent(bigint) TO service_role;

COMMENT ON FUNCTION public.invitee_reminder_sent(bigint) IS
	'F-113: stamps invitee_reminded_at and records invitee_reminder_sends — called by send-swap-email ONLY after the reminder left (Resend accepted, or a suppressed test recipient). Once per row; false when it was already stamped. Service role only.';

-- ── 7. The bulletin counts the two new steps ────────────────────────────────
-- Body from 20261130120000 (F-112), plus `invitations_declined_7d` and
-- `invitee_reminded_7d`: a family whose invitation was declined / whose
-- invitee got the reminder within the family's first 7 days. Read from the
-- ledgers, which the 30-day purge does not touch. The instruments start with
-- this migration: a family created before it reads 0 for that reason (L-25).

CREATE OR REPLACE FUNCTION public.admin_weekly_sales_bulletin_cohort(p_week_start date)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	start  date := public.acquisition_real_cohort_start();
	cut    timestamp with time zone := (start::timestamp AT TIME ZONE 'America/Sao_Paulo');
	lo     timestamp with time zone := (p_week_start::timestamp AT TIME ZONE 'America/Sao_Paulo');
	hi     timestamp with time zone := ((p_week_start + 7)::timestamp AT TIME ZONE 'America/Sao_Paulo');
	result jsonb;
BEGIN
	WITH
	fam AS (
		SELECT f.id,
		       f.created_at >= cut AS is_real,
		       coalesce(f.acquisition_source, 'unknown') AS source,
		       (f.created_at >= lo AND f.created_at < hi) AS in_week,
		       EXISTS (SELECT 1 FROM public.care_schedules cs
		                WHERE cs.family_id = f.id
		                  AND cs.created_at < f.created_at + interval '7 days') AS planned,
		       EXISTS (SELECT 1 FROM public.family_invitations i
		                WHERE i.family_id = f.id) AS invited,
		       EXISTS (SELECT 1 FROM public.family_invitations i
		                WHERE i.family_id = f.id AND i.accepted_at IS NOT NULL) AS joined,
		       EXISTS (SELECT 1 FROM public.account_logs l
		                WHERE l.family_id = f.id AND l.action = 'pending_member_added'
		                  AND l.created_at < f.created_at + interval '7 days') AS pending_7d,
		       EXISTS (SELECT 1 FROM public.account_logs l
		                WHERE l.family_id = f.id AND l.action = 'invitation_created'
		                  AND l.created_at < f.created_at + interval '7 days') AS invited_7d,
		       EXISTS (SELECT 1 FROM public.family_invitations i
		                WHERE i.family_id = f.id AND i.member_type = 'full'
		                  AND i.accepted_at < f.created_at + interval '7 days') AS joined_7d,
		       EXISTS (SELECT 1 FROM public.invitation_opens o
		                WHERE o.family_id = f.id
		                  AND o.opened_at < f.created_at + interval '7 days') AS opened_7d,
		       EXISTS (SELECT 1 FROM public.invitation_declines d
		                WHERE d.family_id = f.id
		                  AND d.declined_at < f.created_at + interval '7 days') AS declined_7d,
		       EXISTS (SELECT 1 FROM public.invitee_reminder_sends s
		                WHERE s.family_id = f.id
		                  AND s.sent_at < f.created_at + interval '7 days') AS reminded_7d,
		       EXISTS (SELECT 1 FROM public.billing_events e
		                WHERE e.family_id = f.id
		                  AND e.event_type IN ('PAYMENT_CONFIRMED', 'PAYMENT_RECEIVED',
		                                       'PLAY_PURCHASE_VERIFIED',
		                                       'PLAY_RTDN_1', 'PLAY_RTDN_2', 'PLAY_RTDN_4', 'PLAY_RTDN_7')) AS paid,
		       (SELECT count(*) FROM public.family_referrals r
		         WHERE r.referrer_family_id = f.id) AS referred
		  FROM public.families f
	),
	src(source) AS (
		VALUES ('google_app'), ('google_search'), ('meta'), ('referral'), ('organic'), ('unknown')
	)
	SELECT jsonb_build_object(
		'start', start,
		'by_source', (
			SELECT jsonb_object_agg(t.source, t.stats)
			  FROM (
				SELECT s.source, jsonb_build_object(
					'families',             count(f.id),
					'created_week',         count(f.id) FILTER (WHERE f.in_week),
					'planned_7d',           count(f.id) FILTER (WHERE f.planned),
					'invited',              count(f.id) FILTER (WHERE f.invited),
					'invitee_joined',       count(f.id) FILTER (WHERE f.joined),
					'pending_no_invite_7d', count(f.id) FILTER (WHERE f.pending_7d AND NOT f.invited_7d),
					'invited_7d',           count(f.id) FILTER (WHERE f.invited_7d),
					'invitations_opened_7d', count(f.id) FILTER (WHERE f.opened_7d),
					'invitee_reminded_7d',  count(f.id) FILTER (WHERE f.reminded_7d),
					'invitations_declined_7d', count(f.id) FILTER (WHERE f.declined_7d),
					'invitee_joined_7d',    count(f.id) FILTER (WHERE f.joined_7d),
					'paid',                 count(f.id) FILTER (WHERE f.paid),
					'referred_others',      coalesce(sum(f.referred), 0)) AS stats
				  FROM src s
				  LEFT JOIN fam f ON f.source = s.source AND f.is_real
				 GROUP BY s.source) t),
		'test_cohort', (
			SELECT jsonb_build_object(
				'families',             count(*),
				'planned_7d',           count(*) FILTER (WHERE planned),
				'invited',              count(*) FILTER (WHERE invited),
				'invitee_joined',       count(*) FILTER (WHERE joined),
				'pending_no_invite_7d', count(*) FILTER (WHERE pending_7d AND NOT invited_7d),
				'invited_7d',           count(*) FILTER (WHERE invited_7d),
				'invitations_opened_7d', count(*) FILTER (WHERE opened_7d),
				'invitee_reminded_7d',  count(*) FILTER (WHERE reminded_7d),
				'invitations_declined_7d', count(*) FILTER (WHERE declined_7d),
				'invitee_joined_7d',    count(*) FILTER (WHERE joined_7d),
				'paid',                 count(*) FILTER (WHERE paid),
				'referred_others',      coalesce(sum(referred), 0))
			  FROM fam WHERE NOT is_real)
	) INTO result;

	RETURN result;
END;
$$;

COMMENT ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) IS
	'T-101: the bulletin''s real-cohort block — per acquisition source, cumulative since acquisition.real_cohort_start (São Paulo), plus the test cohort apart. F-108: pending_no_invite_7d / invited_7d / invitee_joined_7d read the family''s first 7 days. F-112: invitations_opened_7d — an invitation of the family opened by its invitee in those 7 days (invitation_opens; counts only from 30/11/2026, when the instrument started). F-113: invitee_reminded_7d / invitations_declined_7d — the one reminder e-mail left / an invitation was declined in those 7 days (invitee_reminder_sends / invitation_declines; from 03/12/2026). Counts only, no campaign token. Service role only.';

ALTER FUNCTION public.admin_weekly_sales_bulletin_cohort(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) TO service_role;

-- ── 8. Hourly, 09:00–20:00 in São Paulo ─────────────────────────────────────
-- The e-mail is rendered and sent by send-swap-email (the invitation's home),
-- with the Vault secrets the F-70 crons already use.
SELECT cron.schedule(
	'invitee-reminders-hourly',
	'0 12-23 * * *',
	$cron$
	SELECT net.http_post(
		url     := (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'functions_base_url')
		           || '/send-swap-email',
		headers := jsonb_build_object(
			'Content-Type', 'application/json',
			'apikey', (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'secret_key')),
		body    := '{"emailType": "invitation_reminders"}'::jsonb,
		timeout_milliseconds := 30000);
	$cron$
);
