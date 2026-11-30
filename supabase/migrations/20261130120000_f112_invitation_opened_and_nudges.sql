-- =============================================================================
-- F-112 — know whether the invitation was opened, and nudge the FOUNDER gently
-- while it still matters.
--
-- The funnel had `invitation_created` and `invitation_accepted` and nothing in
-- between: an invitation never opened and one opened and abandoned looked the
-- same. The only thing the founder heard was F-101's expiry, on day 7, while
-- the people who DO join do it in a median of 47 minutes (real cohort
-- 05/10–30/11/2026: 24 families → 12 added the other carer → 7 invited → 3
-- joined; 5 of the 12 never invited at all).
--
-- What this adds:
--   1. `family_invitations.opened_at` — the FIRST time the token was read by
--      the invitee's first screen (`get_invite_info`, and F-108's
--      `invitation_offer_for_token` for a signed-in reader). Measured on the
--      server: no client event is the source of truth, so an ad-blocker or a
--      closed tab cannot erase it, and a link preview (WhatsApp fetches the
--      HTML, never runs the app) cannot fake it. A reader who is a live member
--      of the INVITING family never stamps — the founder checking their own
--      link is not the other parent opening it. The token is the capability;
--      nothing else is learned about the reader. Both reads become VOLATILE:
--      PostgREST runs a STABLE function in a read-only transaction.
--   2. `invitation_opens` — the same fact, kept for the T-99 bulletin. Never-
--      accepted invitation rows are purged at 30 days (S-15), so a count read
--      from `opened_at` would decay; this ledger holds (family, invitation id,
--      when) and nothing about anybody. Service role only, never shown to the
--      family (the owner, 30/11/2026: no "visto em" on the invitation card).
--   3. ONE gentle nudge to the inviter per invitation row
--      (`founder_nudged_at`), `invitation.founder_nudge_hours` after it was
--      created (default 24, 6–72), only while it is open (not accepted, not
--      revoked, not expired; F-113 adds "not declined"). Two wordings by
--      state — kind `not_opened` / `opened` — and both say the same thing
--      first (owner, 30/11/2026): the other person may not have understood
--      what the invitation is for, a calm conversation helps, and there are
--      ready-made messages to send on WhatsApp. The tap opens them (the app's
--      "help them understand the invitation" sheet, InviteHelpRules), led by
--      "what it is for" or, once opened, by "how to join"; the push carries
--      `invitation` so the sheet is the right invitation's. Never a second
--      one: the next
--      thing the inviter may hear about this row is F-101's expiry.
--   4. ONE nudge per pending member never invited (`pending_invite_nudges`),
--      `onboarding.pending_invite_nudge_hours` after the placeholder was
--      created (default 48, 24–168), to the family's live admins — only an
--      admin can invite. Kind `no_invite`. "Never invited" reads the
--      invitation rows AND `account_logs` (F-61's target), because the purge
--      erases the rows of an old invitation and the nudge would lie.
--   5. The bulletin counts `invitations_opened_7d` beside F-108's counters.
--
-- Shared by 3 and 4: push + in-app, no e-mail (F-59); a pending family
-- deletion silences everything; a viewer never receives; no reader, no stamp
-- (whoever comes back is still told). ONE new push type, `invitation_nudge`,
-- with three kinds; every kind lands on Família, where the invitation card
-- already carries "Compartilhar" (owner, 30/11/2026 — U-71 moves `opened` to
-- its tips when it ships).
--
-- The crons run HOURLY between 12:00 and 23:00 UTC = 09:00–20:00 in São Paulo
-- (fixed UTC−3 since 2019, FamilyTime's premise): the keys are in hours, and a
-- daily run would turn "24 h" into "next morning, 9h" — while the window keeps
-- the phone quiet at night (owner, 30/11/2026). The first run is the backfill,
-- by construction, as in F-78: open invitations past the delay and old pending
-- members are told once.
-- =============================================================================

-- ── 1. Columns and ledgers ──────────────────────────────────────────────────

ALTER TABLE public.family_invitations
	ADD COLUMN IF NOT EXISTS opened_at         timestamptz,
	ADD COLUMN IF NOT EXISTS founder_nudged_at timestamptz;

COMMENT ON COLUMN public.family_invitations.opened_at IS
	'F-112: first read of the token by the invitee''s first screen (get_invite_info / invitation_offer_for_token), never by a member of the inviting family. Once; purged with the row.';
COMMENT ON COLUMN public.family_invitations.founder_nudged_at IS
	'F-112: when the inviter got the one gentle nudge for this row (invitation_founder_nudges_due). Once per row.';

CREATE TABLE public.invitation_opens (
	invitation_id bigint PRIMARY KEY,
	family_id     bigint NOT NULL REFERENCES public.families (id) ON DELETE CASCADE,
	opened_at     timestamp with time zone NOT NULL DEFAULT timezone('utc', now())
);

COMMENT ON TABLE public.invitation_opens IS
	'F-112: one row per invitation opened by its invitee — the bulletin''s durable copy of family_invitations.opened_at, which the S-15 purge erases with never-accepted rows. invitation_id has no FK on purpose (the row it names may be purged). Service role only.';

CREATE INDEX invitation_opens_family_idx ON public.invitation_opens (family_id, opened_at);

ALTER TABLE public.invitation_opens ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.invitation_opens FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.invitation_opens TO service_role;

CREATE TABLE public.pending_invite_nudges (
	profile_id bigint PRIMARY KEY REFERENCES public.profiles (id) ON DELETE CASCADE,
	sent_at    timestamp with time zone NOT NULL DEFAULT timezone('utc', now())
);

COMMENT ON TABLE public.pending_invite_nudges IS
	'F-112: one row per pending member (F-56 placeholder) whose admins were already told it was never invited. Service role only.';

ALTER TABLE public.pending_invite_nudges ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pending_invite_nudges FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.pending_invite_nudges TO service_role;

-- ── 2. The parameters (T-80 metadata) ───────────────────────────────────────

INSERT INTO public.app_settings
	(key, value, value_type, category, description, is_public, unit, impact, min_value, max_value, help)
VALUES
	('invitation.founder_nudge_hours', '24', 'int', 'product',
	 'F-112: horas depois de criado o convite até o lembrete gentil a quem convidou, se ainda não houve resposta.',
	 false, 'hours', 'normal', 6, 72,
	 jsonb_build_object(
		'controls', 'Quanto tempo depois de criar um convite quem convidou recebe UM lembrete gentil, enquanto o convite segue aberto: "ainda não abriu o convite" ou "abriu o convite, mas ainda não entrou", com mensagens prontas para mandar pelo WhatsApp (push e no app, uma vez por convite).',
		'shown_at', jsonb_build_array('push', 'app'),
		'if_increased', 'O lembrete chega mais tarde — mais perto do fim da validade do convite, quando o momento de quem foi convidado já passou (a mediana de quem entra é menos de uma hora).',
		'if_decreased', 'O lembrete chega mais cedo; poucas horas depois do convite pode soar como cobrança.',
		'takes_effect', 'Servidor na próxima rodada de hora em hora (das 09:00 às 20:00 de Brasília).',
		'caveats', 'Um lembrete por convite; mudar o número não reenvia a quem já recebeu. Fora das 09:00–20:00 de Brasília o lembrete espera a manhã seguinte. Se o número passar da validade do convite (invitation.valid_days), o lembrete nunca sai — só o aviso de expiração.')),
	('onboarding.pending_invite_nudge_hours', '48', 'int', 'product',
	 'F-112: horas depois de incluído um responsável pendente, sem convite, até o lembrete aos administradores.',
	 false, 'hours', 'normal', 24, 168,
	 jsonb_build_object(
		'controls', 'Quanto tempo depois de incluir um responsável que ainda não tem conta (e para quem nenhum convite foi criado) os administradores da família recebem UM lembrete gentil de mandar o convite (push e no app).',
		'shown_at', jsonb_build_array('push', 'app'),
		'if_increased', 'O lembrete chega mais tarde: mais tempo para a família convidar sozinha, e mais famílias esfriam antes de ouvir algo.',
		'if_decreased', 'O lembrete chega mais cedo; logo depois de incluir alguém pode soar como cobrança.',
		'takes_effect', 'Servidor na próxima rodada de hora em hora (das 09:00 às 20:00 de Brasília).',
		'caveats', 'Um lembrete por responsável pendente, para sempre; mudar o número não reenvia a quem já recebeu.'))
ON CONFLICT (key) DO NOTHING;

-- ── 3. "Opened", stamped by the token-keyed reads ───────────────────────────

CREATE OR REPLACE FUNCTION public.note_invitation_opened(p_token uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	inv_id     bigint;
	inv_family bigint;
BEGIN
	SELECT i.id, i.family_id INTO inv_id, inv_family
	  FROM public.family_invitations i
	 WHERE i.token = p_token
	   AND i.opened_at IS NULL
	   AND i.accepted_at IS NULL
	   AND i.revoked_at IS NULL
	   AND i.expires_at > timezone('utc', now());
	IF inv_id IS NULL THEN
		RETURN;
	END IF;

	-- The inviting family reading its own link is not the invitee opening it.
	IF auth.uid() IS NOT NULL AND EXISTS (
		SELECT 1 FROM public.profiles p
		 WHERE p.user_id = auth.uid()
		   AND p.family_id = inv_family
		   AND p.left_at IS NULL
	) THEN
		RETURN;
	END IF;

	UPDATE public.family_invitations
	   SET opened_at = timezone('utc', now())
	 WHERE id = inv_id AND opened_at IS NULL;
	IF FOUND THEN
		INSERT INTO public.invitation_opens (invitation_id, family_id)
		VALUES (inv_id, inv_family)
		ON CONFLICT (invitation_id) DO NOTHING;
	END IF;
EXCEPTION WHEN OTHERS THEN
	-- A measurement is never worth refusing the invitee their first screen.
	RAISE WARNING 'note_invitation_opened failed: %', SQLERRM;
END;
$$;

ALTER FUNCTION public.note_invitation_opened(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.note_invitation_opened(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.note_invitation_opened(uuid) TO service_role;

COMMENT ON FUNCTION public.note_invitation_opened(uuid) IS
	'F-112: stamps family_invitations.opened_at (and invitation_opens) on the first read of a live token by anyone who is not a live member of the inviting family. Called by get_invite_info and invitation_offer_for_token; never raises.';

-- Body from 20260924140000 (F-50), now plpgsql VOLATILE with the stamp first.
CREATE OR REPLACE FUNCTION public.get_invite_info(p_token uuid)
RETURNS TABLE (family_name text, inviter_name text, invited_email text, role_name text,
               invitee_name text, member_type text)
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
	PERFORM public.note_invitation_opened(p_token);

	RETURN QUERY
	SELECT f.name, p.full_name, i.email, r.role, pm.full_name, i.member_type
	FROM public.family_invitations i
	JOIN public.families f ON f.id = i.family_id
	JOIN public.profiles p ON p.id = i.invited_by
	JOIN public.roles    r ON r.id = i.role_id
	LEFT JOIN public.profiles pm ON pm.id = i.profile_id
	WHERE i.token = p_token
	  AND i.accepted_at IS NULL
	  AND i.revoked_at  IS NULL
	  AND i.expires_at  > timezone('utc', now());
END;
$$;

COMMENT ON FUNCTION public.get_invite_info(uuid) IS
	'Anonymous read of a PENDING invitation (unknown, accepted, revoked and expired tokens are indistinguishable). F-56: invitee_name prefills the sign-up form. F-50: member_type says whether the person is invited as a caregiver or a viewer — nobody discovers the limitation after signing up. F-112: the first read stamps opened_at (note_invitation_opened), so the function is VOLATILE.';

-- Body from 20261119120000 (F-108), VOLATILE, with the stamp before the answer.
CREATE OR REPLACE FUNCTION public.invitation_offer_for_token(p_token uuid)
RETURNS TABLE (token uuid, family_name text, inviter_name text, member_type text)
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me        public.profiles%ROWTYPE;
	the_email text;
	confirmed timestamptz;
BEGIN
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid() AND left_at IS NULL;
	IF me.id IS NULL THEN
		RETURN;
	END IF;
	SELECT u.email, u.email_confirmed_at INTO the_email, confirmed
	FROM auth.users u WHERE u.id = auth.uid();
	IF the_email IS NULL OR confirmed IS NULL THEN
		RETURN;
	END IF;
	IF NOT public.family_is_empty_for_join(me.family_id, me.id) THEN
		RETURN;
	END IF;

	-- F-112: a signed-in reader of ANOTHER family is offered the way in here
	-- and never reaches get_invite_info — this is their first screen.
	PERFORM public.note_invitation_opened(p_token);

	RETURN QUERY
	SELECT i.token, f.name, p.full_name, i.member_type
	FROM public.family_invitations i
	JOIN public.families f ON f.id = i.family_id
	JOIN public.profiles p ON p.id = i.invited_by
	WHERE i.token = p_token
	  AND public.invitation_claimable_by(i.member_type, i.profile_id, i.email, the_email)
	  AND i.family_id <> me.family_id
	  AND i.accepted_at IS NULL
	  AND i.revoked_at  IS NULL
	  AND i.expires_at  > timezone('utc', now());
END;
$$;

-- ── 4. The founder's nudge, once per invitation row ─────────────────────────

CREATE OR REPLACE FUNCTION public.invitation_founder_nudges_due(p_family_id bigint DEFAULT NULL)
RETURNS TABLE (invitation_id bigint, profile_id bigint, kind text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	v_hours int := public.setting_int('invitation.founder_nudge_hours', 24);
	r        record;
	v_name   text;
	v_kind   text;
	v_family text;
BEGIN
	FOR r IN
		SELECT i.id, i.family_id, i.email, i.invited_by, i.profile_id, i.opened_at
		  FROM public.family_invitations i
		 WHERE (p_family_id IS NULL OR i.family_id = p_family_id)
		   -- The second caregiver is the activation step; a viewer (F-50) is not.
		   AND i.member_type = 'full'
		   AND i.accepted_at IS NULL
		   AND i.revoked_at IS NULL
		   AND i.expires_at > timezone('utc', now())
		   AND i.founder_nudged_at IS NULL
		   AND i.created_at <= timezone('utc', now()) - make_interval(hours => v_hours)
		 ORDER BY i.id
	LOOP
		-- The inviter, still a live member with an account. Nobody else: the
		-- invitation is their reach-out.
		IF r.invited_by IS NULL OR NOT EXISTS (
			SELECT 1 FROM public.profiles p
			 WHERE p.id = r.invited_by
			   AND p.family_id = r.family_id
			   AND p.left_at IS NULL
			   AND p.user_id IS NOT NULL
			   AND p.membership_type = 'full'
		) THEN
			CONTINUE;
		END IF;

		IF EXISTS (
			SELECT 1 FROM public.family_deletion_requests d
			 WHERE d.family_id = r.family_id AND d.status = 'pending'
		) THEN
			CONTINUE;
		END IF;

		-- F-56: the placeholder's name when there is one; the address otherwise.
		SELECT NULLIF(btrim(p.full_name), '') INTO v_name
		  FROM public.profiles p WHERE p.id = r.profile_id;
		v_name := coalesce(v_name, r.email);
		IF v_name IS NULL THEN
			CONTINUE;
		END IF;

		-- The family the invitation joins — both wordings name it (owner,
		-- 30/11/2026: "se juntar a você na família X").
		SELECT NULLIF(btrim(f.name), '') INTO v_family
		  FROM public.families f WHERE f.id = r.family_id;
		IF v_family IS NULL THEN
			CONTINUE;
		END IF;

		v_kind := CASE WHEN r.opened_at IS NULL THEN 'not_opened' ELSE 'opened' END;

		UPDATE public.family_invitations
		   SET founder_nudged_at = timezone('utc', now())
		 WHERE id = r.id;

		-- PT-BR sentences byte-identical to the catalog (U-13); the reader's
		-- device rebuilds them from `params` in its own language.
		INSERT INTO public.notifications (recipient_profile_id, type, title, message, params)
		VALUES (r.invited_by, 'invitation_nudge',
		        CASE v_kind WHEN 'not_opened' THEN 'Que tal falar sobre o convite?'
		                    ELSE 'O convite foi visto' END,
		        CASE v_kind
		          WHEN 'not_opened' THEN
		            '' || v_name || ' ainda não abriu o convite para se juntar à família ' || v_family || '. Para ajudar a entender o objetivo de se juntar a você no Entrelares, preparamos mensagens prontas para você mandar pelo WhatsApp.'
		          ELSE
		            '' || v_name || ' abriu o convite, mas ainda não se juntou a você na família ' || v_family || '. Para ajudar a outra pessoa a entender a ideia do Entrelares, no que ele pode ajudar e como entrar, preparamos mensagens prontas, com o passo a passo, para você mandar pelo WhatsApp.'
		        END,
		        jsonb_build_object('kind', v_kind, 'name', v_name, 'family', v_family,
		                           'invitation_id', r.id));

		invitation_id := r.id;
		profile_id    := r.invited_by;
		kind          := v_kind;
		RETURN NEXT;
	END LOOP;
END;
$$;

ALTER FUNCTION public.invitation_founder_nudges_due(bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.invitation_founder_nudges_due(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.invitation_founder_nudges_due(bigint) TO service_role;

COMMENT ON FUNCTION public.invitation_founder_nudges_due(bigint) IS
	'F-112: one gentle nudge to the inviter per open caregiver invitation, invitation.founder_nudge_hours after it was created — kind not_opened or opened (opened_at). Push + in-app, no e-mail. Skips accepted/revoked/expired rows, viewer invitations, inviters who left and families with a pending deletion.';

-- ── 5. A pending member nobody invited, once per placeholder ────────────────

CREATE OR REPLACE FUNCTION public.pending_invite_nudges_due(p_family_id bigint DEFAULT NULL)
RETURNS TABLE (member_profile_id bigint, profile_id bigint)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	v_hours int := public.setting_int('onboarding.pending_invite_nudge_hours', 48);
	r       record;
	a       record;
	v_name  text;
	told    boolean;
BEGIN
	FOR r IN
		SELECT pm.id, pm.family_id, NULLIF(btrim(pm.full_name), '') AS name
		  FROM public.profiles pm
		 WHERE (p_family_id IS NULL OR pm.family_id = p_family_id)
		   -- F-56: PENDING = no account and not departed.
		   AND pm.user_id IS NULL
		   AND pm.left_at IS NULL
		   AND pm.membership_type = 'full'
		   AND pm.created_at <= timezone('utc', now()) - make_interval(hours => v_hours)
		   AND NOT EXISTS (SELECT 1 FROM public.pending_invite_nudges n WHERE n.profile_id = pm.id)
		   -- Never invited: the rows, and the log the S-15 purge does not touch.
		   AND NOT EXISTS (SELECT 1 FROM public.family_invitations i WHERE i.profile_id = pm.id)
		   AND NOT EXISTS (
		       SELECT 1 FROM public.account_logs l
		        WHERE l.target_profile_id = pm.id AND l.action = 'invitation_created')
		   AND NOT EXISTS (
		       SELECT 1 FROM public.family_deletion_requests d
		        WHERE d.family_id = pm.family_id AND d.status = 'pending')
		 ORDER BY pm.id
	LOOP
		v_name := r.name;
		IF v_name IS NULL THEN
			CONTINUE;
		END IF;

		told := false;
		-- Only an admin can invite; every live admin with an account hears it.
		FOR a IN
			SELECT p.id FROM public.profiles p
			 WHERE p.family_id = r.family_id
			   AND p.is_admin
			   AND p.user_id IS NOT NULL
			   AND p.left_at IS NULL
			   AND p.membership_type = 'full'
			 ORDER BY p.id
		LOOP
			INSERT INTO public.notifications (recipient_profile_id, type, title, message, params)
			VALUES (a.id, 'invitation_nudge',
			        'O convite ainda não foi enviado',
			        '' || v_name || ' já está na família, mas ainda não recebeu o convite. Quando se sentir à vontade, mande o convite — o calendário fica pronto para quando ' || v_name || ' chegar.',
			        jsonb_build_object('kind', 'no_invite', 'name', v_name, 'profile_id', r.id));
			member_profile_id := r.id;
			profile_id        := a.id;
			told := true;
			RETURN NEXT;
		END LOOP;

		-- No reader, no stamp: an admin who arrives later is still told.
		IF told THEN
			INSERT INTO public.pending_invite_nudges (profile_id) VALUES (r.id)
			ON CONFLICT ON CONSTRAINT pending_invite_nudges_pkey DO NOTHING;
		END IF;
	END LOOP;
END;
$$;

ALTER FUNCTION public.pending_invite_nudges_due(bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.pending_invite_nudges_due(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pending_invite_nudges_due(bigint) TO service_role;

COMMENT ON FUNCTION public.pending_invite_nudges_due(bigint) IS
	'F-112: tells the family''s live admins, once per pending member (pending_invite_nudges), that a placeholder created onboarding.pending_invite_nudge_hours ago was never invited (no invitation row, no invitation_created log). Push + in-app, no e-mail. A pending deletion silences it.';


-- ── 6. Push: `invitation_nudge` ─────────────────────────────────────────────
-- Body copied VERBATIM from 20261008150000 (F-103) with the type added.

CREATE OR REPLACE FUNCTION public.dispatch_push_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault'
AS $$
DECLARE
	base_url text;
	api_key  text;
BEGIN
	-- The cheap filter. Most inserts (receipts, family fan-out, billing) stop
	-- on this line and never touch pg_net.
	IF NEW.type NOT IN (
		'auto_reminder', 'auto_approved',
		'swap_requested', 'swap_approved', 'swap_rejected', 'swap_cancelled',
		'revert_requested', 'revert_approved', 'revert_rejected', 'revert_cancelled',
		'day_notice',
		'plan_ending',
		'agenda_notice', 'agenda_reminder',
		'expense_changed', 'settlement_requested', 'settlement_answered',
		'settlement_reminder',
		'chat_message',
		'member_joined', 'member_returned', 'account_deletion', 'family_deletion',
		'premium_trial',
		'referral_reward',
		'day_admin_change',
		'invitation_expired',
		'premium_request',
		'admin_changed',
		'invitation_nudge'
	) THEN
		RETURN NULL;
	END IF;

	-- A row written before U-13 (or by a writer that forgot `params`) carries no
	-- render data, and the function would only drop it. Save the round trip.
	IF NEW.params IS NULL THEN
		RETURN NULL;
	END IF;

	-- F-59: the membership types carry several wordings under one type, and
	-- only the ones about SOMEONE ELSE ring a phone — "push only what the
	-- recipient did not just do". The leaver's own confirmation, the
	-- requester's own receipt and the answers that go to the requester stay
	-- in-app (the first two also have an e-mail).
	IF NEW.type = 'account_deletion'
	   AND (NEW.params ->> 'kind') IS DISTINCT FROM 'other_left' THEN
		RETURN NULL;
	END IF;
	IF NEW.type = 'family_deletion' THEN
		IF (NEW.params ->> 'kind') IS NULL
		   OR (NEW.params ->> 'kind') NOT IN ('requested_other', 'refused', 'withdrawn', 'reminder') THEN
			RETURN NULL;
		END IF;
		-- A refusal and a withdrawal are written to EVERY member, the one who
		-- acted included. The request row was resolved in this same
		-- transaction, so the newest one resolved with this outcome names the
		-- actor; their own copy stays in-app.
		IF (NEW.params ->> 'kind') IN ('refused', 'withdrawn') AND EXISTS (
			SELECT 1
			FROM (
				SELECT r.resolved_by
				FROM public.family_deletion_requests r
				JOIN public.profiles p ON p.family_id = r.family_id
				WHERE p.id = NEW.recipient_profile_id
				  AND r.status = NEW.params ->> 'kind'
				ORDER BY r.resolved_at DESC NULLS LAST, r.id DESC
				LIMIT 1
			) latest
			WHERE latest.resolved_by = NEW.recipient_profile_id
		) THEN
			RETURN NULL;
		END IF;
	END IF;

	-- F-55: the agenda's creator chose "no push" for this item — the row is
	-- the in-app notice alone.
	IF NEW.params ->> 'push' = 'false' THEN
		RETURN NULL;
	END IF;

	-- T-83: the per-type kill switch. A muted type keeps its in-app row and
	-- its badge — only the phone stays quiet.
	IF public.setting_text('push.disabled_types', '[]')::jsonb ? NEW.type THEN
		RETURN NULL;
	END IF;

	SELECT decrypted_secret INTO base_url
	FROM vault.decrypted_secrets WHERE name = 'functions_base_url';

	SELECT decrypted_secret INTO api_key
	FROM vault.decrypted_secrets WHERE name = 'secret_key';

	-- Unarmed project: no Vault secrets, no push, no noise. This is the state of
	-- every environment until the runbook's § 11 is done.
	IF base_url IS NULL OR api_key IS NULL THEN
		RETURN NULL;
	END IF;

	-- S-16: the key goes on `apikey`, NEVER on Authorization — the new-model
	-- secret keys are not JWTs and the platform rejects them there.
	PERFORM net.http_post(
		url     := base_url || '/send-push-notification',
		headers := jsonb_build_object(
			'Content-Type', 'application/json',
			'apikey', api_key),
		body    := jsonb_build_object('notification_id', NEW.id),
		-- 30s, per the runbook's own cron rule: a cold isolate has taken over
		-- five seconds to boot (the send-auth-email incident), and a timeout
		-- here ABORTS the request — it would drop the push and log a failure
		-- for a function that was about to work. Nothing waits on this call.
		timeout_milliseconds := 30000
	);

	RETURN NULL;
EXCEPTION WHEN OTHERS THEN
	-- A push is never worth failing the write that earned it. The notification
	-- row and the badge stand; only the interruption is lost.
	RAISE WARNING 'dispatch_push_notification failed for notification %: %', NEW.id, SQLERRM;
	RETURN NULL;
END;
$$;


-- ── 7. The bulletin counts the new step ─────────────────────────────────────
-- Body from 20261119120000 (F-108), plus `invitations_opened_7d`: a family
-- whose invitation was opened by the invitee within the family's first 7 days.
-- Read from `invitation_opens`, which the 30-day purge does not touch. The
-- instrument starts with this migration: a family created before it reads 0
-- for a reason that is not "nobody opened" (L-25 — date a zero).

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
				'invitee_joined_7d',    count(*) FILTER (WHERE joined_7d),
				'paid',                 count(*) FILTER (WHERE paid),
				'referred_others',      coalesce(sum(referred), 0))
			  FROM fam WHERE NOT is_real)
	) INTO result;

	RETURN result;
END;
$$;

COMMENT ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) IS
	'T-101: the bulletin''s real-cohort block — per acquisition source, cumulative since acquisition.real_cohort_start (São Paulo), plus the test cohort apart. F-108: pending_no_invite_7d / invited_7d / invitee_joined_7d read the family''s first 7 days. F-112: invitations_opened_7d — an invitation of the family opened by its invitee in those 7 days (invitation_opens; counts only from 30/11/2026, when the instrument started). Counts only, no campaign token. Service role only.';

ALTER FUNCTION public.admin_weekly_sales_bulletin_cohort(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) TO service_role;


-- ── 8. Hourly, 09:00–20:00 in São Paulo, in plain SQL (the F-78 shape) ──────
SELECT cron.schedule(
	'invitation-founder-nudges-hourly',
	'0 12-23 * * *',
	$cron$ SELECT public.invitation_founder_nudges_due(); $cron$
);

SELECT cron.schedule(
	'pending-invite-nudges-hourly',
	'0 12-23 * * *',
	$cron$ SELECT public.pending_invite_nudges_due(); $cron$
);
