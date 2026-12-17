-- =============================================================================
-- F-134 — what rings the phone: categories, and quiet hours
--
-- Owner, 17/12/2026: quiet hours are ON for everybody, 22:00–07:00 (São Paulo);
-- each person changes the hours or turns them off. Inside them only what is
-- about TODAY OR TOMORROW and waits for the reader rings; the rest is held and
-- told once, when the window ends. Swaps may be muted too — the screen says
-- that an unanswered request is approved on its own.
--
--   · The choices extend F-122's `notification_prefs`: `muted_categories`,
--     `quiet_on`, `quiet_from`, `quiet_to`. A member with no row, or with NULL
--     hours, follows the two operator keys below.
--   · Two categories keep the switch they already had: the Conversa
--     (`chat_prefs.push_muted`, F-35) and the handoff (`handoff_moment`, F-122).
--   · `push_category` gives every pushable type its category. A family deletion
--     has none: it cannot be muted, because it waits for the reader's answer.
--   · `push_decision` is the one place the rules meet — 'send', 'mute' or
--     'hold' — and the dispatcher only obeys it.
--   · `held_pushes` is the queue. `release_held_pushes()` runs every five
--     minutes: whoever is out of their window gets ONE push, the notification
--     itself when it is the only one, or a count. What was read in the app
--     meanwhile is not told again.
--
-- The notification rows are never touched: the list in the app and its badge
-- hold everything, muted and held alike.
-- =============================================================================


-- ── 1. The operator's defaults (T-80/T-84) ───────────────────────────────────
-- The two ranges cannot meet, so the window can never be empty.

INSERT INTO public.app_settings
	(key, value, value_type, category, description, is_public, unit, impact, min_value, max_value, help)
VALUES
	('push.quiet_from_hour', '22', 'int', 'push',
	 'F-134: hora em que o silêncio do celular começa, para quem não escolheu a sua.',
	 false, 'count', 'sensitive', 18, 23,
	 jsonb_build_object(
		'controls', 'A hora (0 a 23, de Brasília) em que o horário de silêncio começa para quem nunca mudou o seu. Nesse horário só toca o que é para hoje ou amanhã e espera a pessoa; o resto chega no fim.',
		'shown_at', jsonb_build_array('push', 'app'),
		'if_increased', 'O silêncio começa mais tarde: mais notificações tocam à noite.',
		'if_decreased', 'O silêncio começa mais cedo: mais notificações esperam até a manhã.',
		'takes_effect', 'Na próxima notificação gravada.',
		'caveats', 'Não muda nada para quem escolheu o próprio horário ou desligou o silêncio.')),
	('push.quiet_to_hour', '7', 'int', 'push',
	 'F-134: hora em que o silêncio do celular termina, para quem não escolheu a sua.',
	 false, 'count', 'sensitive', 5, 10,
	 jsonb_build_object(
		'controls', 'A hora (0 a 23, de Brasília) em que o horário de silêncio termina para quem nunca mudou o seu. O que foi guardado chega nos cinco minutos seguintes, numa notificação só.',
		'shown_at', jsonb_build_array('push', 'app'),
		'if_increased', 'O que foi guardado à noite chega mais tarde.',
		'if_decreased', 'O que foi guardado à noite chega mais cedo.',
		'takes_effect', 'Na próxima notificação gravada e na próxima rodada de cinco minutos.',
		'caveats', 'Não muda nada para quem escolheu o próprio horário ou desligou o silêncio.'))
ON CONFLICT (key) DO NOTHING;


-- ── 2. The choices ───────────────────────────────────────────────────────────

ALTER TABLE public.notification_prefs
	ADD COLUMN IF NOT EXISTS muted_categories text[] NOT NULL DEFAULT '{}'
		CONSTRAINT notification_prefs_muted_known
		CHECK (muted_categories <@ ARRAY['swaps', 'notices', 'agenda', 'expenses', 'family']),
	ADD COLUMN IF NOT EXISTS quiet_on   boolean NOT NULL DEFAULT true,
	ADD COLUMN IF NOT EXISTS quiet_from time,
	ADD COLUMN IF NOT EXISTS quiet_to   time,
	ADD CONSTRAINT notification_prefs_quiet_pair
		CHECK ((quiet_from IS NULL) = (quiet_to IS NULL) AND (quiet_from <> quiet_to) IS NOT FALSE);

COMMENT ON TABLE public.notification_prefs IS
	'One member''s notification choices, written only by RPC. F-122: handoff_moment, NULL = no handoff reminder. F-134: muted_categories (push only) and the quiet hours, NULL hours = the operator''s defaults.';

-- The caller, when they may choose: any member who has not left, a viewer too.
CREATE OR REPLACE FUNCTION public.push_prefs_owner()
RETURNS bigint
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me public.profiles%ROWTYPE;
BEGIN
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid();
	IF me.id IS NULL OR me.left_at IS NOT NULL THEN
		RAISE EXCEPTION 'As preferências de notificação são de quem faz parte da família.'
			USING ERRCODE = 'insufficient_privilege';
	END IF;
	RETURN me.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_push_category(p_category text, p_on boolean)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me bigint := public.push_prefs_owner();
BEGIN
	IF p_on IS NULL OR p_category IS NULL
	   OR p_category NOT IN ('swaps', 'notices', 'agenda', 'expenses', 'family') THEN
		RAISE EXCEPTION 'Categoria de notificação inválida.' USING ERRCODE = 'check_violation';
	END IF;

	INSERT INTO public.notification_prefs (profile_id, muted_categories, updated_at)
	VALUES (me, CASE WHEN p_on THEN '{}'::text[] ELSE ARRAY[p_category] END, now())
	ON CONFLICT (profile_id) DO UPDATE
	SET muted_categories = CASE WHEN p_on
	        THEN array_remove(notification_prefs.muted_categories, p_category)
	        ELSE array_append(array_remove(notification_prefs.muted_categories, p_category), p_category) END,
	    updated_at = now();
END;
$$;

-- NULL hours go back to the defaults.
CREATE OR REPLACE FUNCTION public.set_quiet_hours(p_on boolean, p_from time, p_to time)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me bigint := public.push_prefs_owner();
BEGIN
	IF p_on IS NULL OR (p_from IS NULL) <> (p_to IS NULL) OR p_from = p_to THEN
		RAISE EXCEPTION 'O horário de silêncio precisa de um início e um fim diferentes.'
			USING ERRCODE = 'check_violation';
	END IF;

	INSERT INTO public.notification_prefs (profile_id, quiet_on, quiet_from, quiet_to, updated_at)
	VALUES (me, p_on, p_from, p_to, now())
	ON CONFLICT (profile_id) DO UPDATE
	SET quiet_on = EXCLUDED.quiet_on, quiet_from = EXCLUDED.quiet_from,
	    quiet_to = EXCLUDED.quiet_to, updated_at = now();
END;
$$;

-- Everything the screen shows, in one read, with the defaults resolved.
CREATE OR REPLACE FUNCTION public.my_push_prefs()
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me bigint := public.push_prefs_owner();
BEGIN
	RETURN (
		SELECT jsonb_build_object(
			'muted',          to_jsonb(coalesce(n.muted_categories, '{}')),
			'chat_muted',     coalesce(c.push_muted, false),
			'handoff_moment', n.handoff_moment,
			'quiet_on',       coalesce(n.quiet_on, true),
			'quiet_from',     to_char(coalesce(n.quiet_from, make_time(public.setting_int('push.quiet_from_hour', 22), 0, 0)), 'HH24:MI'),
			'quiet_to',       to_char(coalesce(n.quiet_to, make_time(public.setting_int('push.quiet_to_hour', 7), 0, 0)), 'HH24:MI'))
		  FROM (SELECT me AS id) m
		  LEFT JOIN public.notification_prefs n ON n.profile_id = m.id
		  LEFT JOIN public.chat_prefs c ON c.profile_id = m.id
	);
END;
$$;

ALTER FUNCTION public.push_prefs_owner() OWNER TO postgres;
ALTER FUNCTION public.set_push_category(text, boolean) OWNER TO postgres;
ALTER FUNCTION public.set_quiet_hours(boolean, time, time) OWNER TO postgres;
ALTER FUNCTION public.my_push_prefs() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.push_prefs_owner() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_push_category(text, boolean) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_quiet_hours(boolean, time, time) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_push_prefs() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_push_category(text, boolean) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.set_quiet_hours(boolean, time, time) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.my_push_prefs() TO authenticated, service_role;


-- ── 3. The rules ─────────────────────────────────────────────────────────────
-- `push_category_mirror_test` (core) holds this list to the dispatcher's: a new
-- pushable type has to say here which switch turns it off.

CREATE OR REPLACE FUNCTION public.push_category(p_type text)
RETURNS text
LANGUAGE sql IMMUTABLE
SET search_path TO 'public'
AS $$
	SELECT CASE
		WHEN p_type IN (
			'auto_reminder', 'auto_approved',
			'swap_requested', 'swap_approved', 'swap_rejected', 'swap_cancelled',
			'revert_requested', 'revert_approved', 'revert_rejected', 'revert_cancelled',
			'day_admin_change') THEN 'swaps'
		WHEN p_type IN ('day_notice') THEN 'notices'
		WHEN p_type IN ('handoff_reminder') THEN 'handoff'
		WHEN p_type IN ('agenda_notice', 'agenda_reminder') THEN 'agenda'
		WHEN p_type IN (
			'expense_changed', 'settlement_requested', 'settlement_answered',
			'settlement_reminder') THEN 'expenses'
		WHEN p_type IN ('chat_message') THEN 'chat'
		WHEN p_type IN (
			'plan_ending', 'premium_trial', 'premium_request', 'referral_reward',
			'member_joined', 'member_returned', 'account_deletion', 'admin_changed',
			'invitation_expired', 'invitation_nudge') THEN 'family'
		-- 'family_deletion': NULL on purpose, it cannot be muted.
	END;
$$;

-- What may ring at night: it waits for the reader, and its day — or the day its
-- deadline falls on — is today or tomorrow. Compared as text, so a row with an
-- odd date is held instead of raising.
CREATE OR REPLACE FUNCTION public.push_cannot_wait(p_type text, p_params jsonb, p_today date)
RETURNS boolean
LANGUAGE sql IMMUTABLE
SET search_path TO 'public'
AS $$
	SELECT p_type IN ('swap_requested', 'revert_requested', 'auto_reminder',
	                  'day_notice', 'agenda_reminder', 'handoff_reminder')
	   AND EXISTS (
		SELECT 1
		  FROM unnest(ARRAY[p_params ->> 'date', p_params ->> 'deadline']) AS d(day)
		 WHERE left(d.day, 10) IN (to_char(p_today, 'YYYY-MM-DD'),
		                           to_char(p_today + 1, 'YYYY-MM-DD')));
$$;

CREATE OR REPLACE FUNCTION public.push_is_quiet(p_profile bigint, p_now timestamptz)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
	SELECT coalesce(n.quiet_on, true)
	   AND CASE WHEN w.a < w.b THEN w.t >= w.a AND w.t < w.b
	            ELSE w.t >= w.a OR w.t < w.b END
	  FROM (SELECT p_profile AS id) m
	  LEFT JOIN public.notification_prefs n ON n.profile_id = m.id
	 CROSS JOIN LATERAL (
		SELECT coalesce(n.quiet_from, make_time(public.setting_int('push.quiet_from_hour', 22), 0, 0)) AS a,
		       coalesce(n.quiet_to,   make_time(public.setting_int('push.quiet_to_hour', 7), 0, 0))    AS b,
		       (p_now AT TIME ZONE 'America/Sao_Paulo')::time AS t) w;
$$;

CREATE OR REPLACE FUNCTION public.push_decision(p_profile bigint, p_type text, p_params jsonb, p_now timestamptz)
RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
	SELECT CASE
		WHEN EXISTS (SELECT 1 FROM public.notification_prefs n
		              WHERE n.profile_id = p_profile
		                AND public.push_category(p_type) = ANY (n.muted_categories)) THEN 'mute'
		WHEN public.push_is_quiet(p_profile, p_now)
		     AND NOT public.push_cannot_wait(p_type, p_params, (p_now AT TIME ZONE 'America/Sao_Paulo')::date)
		     THEN 'hold'
		ELSE 'send'
	END;
$$;

ALTER FUNCTION public.push_category(text) OWNER TO postgres;
ALTER FUNCTION public.push_cannot_wait(text, jsonb, date) OWNER TO postgres;
ALTER FUNCTION public.push_is_quiet(bigint, timestamptz) OWNER TO postgres;
ALTER FUNCTION public.push_decision(bigint, text, jsonb, timestamptz) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.push_category(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.push_cannot_wait(text, jsonb, date) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.push_is_quiet(bigint, timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.push_decision(bigint, text, jsonb, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.push_category(text) TO service_role;
GRANT EXECUTE ON FUNCTION public.push_cannot_wait(text, jsonb, date) TO service_role;
GRANT EXECUTE ON FUNCTION public.push_is_quiet(bigint, timestamptz) TO service_role;
GRANT EXECUTE ON FUNCTION public.push_decision(bigint, text, jsonb, timestamptz) TO service_role;


-- ── 4. The queue ─────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.held_pushes (
	notification_id bigint PRIMARY KEY REFERENCES public.notifications (id) ON DELETE CASCADE,
	profile_id      bigint NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
	held_at         timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS held_pushes_profile ON public.held_pushes (profile_id);

COMMENT ON TABLE public.held_pushes IS
	'F-134: pushes waiting for their reader''s quiet hours to end. Service role only; emptied by release_held_pushes().';

ALTER TABLE public.held_pushes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.held_pushes FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.held_pushes TO service_role;


-- ── 5. The one HTTP call ─────────────────────────────────────────────────────
-- The dispatcher's own, moved here because the release makes it too.

CREATE OR REPLACE FUNCTION public.post_push(p_body jsonb)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault'
AS $$
DECLARE
	base_url text;
	api_key  text;
BEGIN
	SELECT decrypted_secret INTO base_url
	FROM vault.decrypted_secrets WHERE name = 'functions_base_url';

	SELECT decrypted_secret INTO api_key
	FROM vault.decrypted_secrets WHERE name = 'secret_key';

	-- Unarmed project: no Vault secrets, no push, no noise. This is the state of
	-- every environment until the runbook's § 11 is done.
	IF base_url IS NULL OR api_key IS NULL THEN
		RETURN;
	END IF;

	-- S-16: the key goes on `apikey`, NEVER on Authorization — the new-model
	-- secret keys are not JWTs and the platform rejects them there.
	PERFORM net.http_post(
		url     := base_url || '/send-push-notification',
		headers := jsonb_build_object(
			'Content-Type', 'application/json',
			'apikey', api_key),
		body    := p_body,
		-- 30s, per the runbook's own cron rule: a cold isolate has taken over
		-- five seconds to boot (the send-auth-email incident), and a timeout
		-- here ABORTS the request — it would drop the push and log a failure
		-- for a function that was about to work. Nothing waits on this call.
		timeout_milliseconds := 30000
	);
END;
$$;

ALTER FUNCTION public.post_push(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.post_push(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.post_push(jsonb) TO service_role;


-- ── 6. The dispatcher obeys the reader ───────────────────────────────────────
-- Body from 20261216190000 (F-122) with `push_decision` after the kill switch
-- and the HTTP call moved to `post_push`.

CREATE OR REPLACE FUNCTION public.dispatch_push_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'vault'
AS $$
DECLARE
	decision text;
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
		'invitation_nudge',
		'handoff_reminder'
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

	-- F-134: the reader's own choices. A muted category never rings; in the
	-- quiet hours only what is about today or tomorrow and waits for the reader
	-- does — the rest is kept and told once when the window ends.
	decision := public.push_decision(NEW.recipient_profile_id, NEW.type, NEW.params, now());
	IF decision = 'mute' THEN
		RETURN NULL;
	END IF;
	IF decision = 'hold' THEN
		INSERT INTO public.held_pushes (notification_id, profile_id)
		VALUES (NEW.id, NEW.recipient_profile_id);
		RETURN NULL;
	END IF;

	PERFORM public.post_push(jsonb_build_object('notification_id', NEW.id));

	RETURN NULL;
EXCEPTION WHEN OTHERS THEN
	-- A push is never worth failing the write that earned it. The notification
	-- row and the badge stand; only the interruption is lost.
	RAISE WARNING 'dispatch_push_notification failed for notification %: %', NEW.id, SQLERRM;
	RETURN NULL;
END;
$$;


-- ── 7. The release ───────────────────────────────────────────────────────────
-- Judged by the window the member has NOW, not the one that held the push: who
-- turns the quiet hours off in the middle of the night gets what was waiting.
-- A day is the ceiling, for a window that leaves the job no five minutes out.

CREATE OR REPLACE FUNCTION public.release_held_pushes(p_now timestamptz DEFAULT now())
RETURNS TABLE (profile_id bigint, notification_id bigint, held integer)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
#variable_conflict use_column
DECLARE
	rec record;
BEGIN
	FOR rec IN
		WITH due AS (
			DELETE FROM public.held_pushes h
			 WHERE h.held_at < p_now - interval '24 hours'
			    OR NOT public.push_is_quiet(h.profile_id, p_now)
			RETURNING h.notification_id, h.profile_id
		)
		SELECT d.profile_id AS who, max(n.id) AS newest, count(*)::int AS total
		  FROM due d
		  JOIN public.notifications n ON n.id = d.notification_id
		  JOIN public.profiles p ON p.id = d.profile_id
		 WHERE NOT n.is_read
		   AND p.left_at IS NULL
		   AND EXISTS (SELECT 1 FROM public.push_subscriptions s WHERE s.profile_id = d.profile_id)
		   AND NOT public.setting_text('push.disabled_types', '[]')::jsonb ? n.type
		   AND NOT EXISTS (SELECT 1 FROM public.notification_prefs f
		                    WHERE f.profile_id = d.profile_id
		                      AND public.push_category(n.type) = ANY (f.muted_categories))
		   AND NOT (n.type = 'chat_message' AND EXISTS (SELECT 1 FROM public.chat_prefs c
		             WHERE c.profile_id = d.profile_id AND c.push_muted))
		 GROUP BY d.profile_id
		 ORDER BY d.profile_id
	LOOP
		-- One is told as itself; more than one, as a count.
		PERFORM public.post_push(
			CASE WHEN rec.total = 1
			     THEN jsonb_build_object('notification_id', rec.newest)
			     ELSE jsonb_build_object('notification_id', rec.newest, 'held', rec.total) END);
		profile_id      := rec.who;
		notification_id := rec.newest;
		held            := rec.total;
		RETURN NEXT;
	END LOOP;
END;
$$;

ALTER FUNCTION public.release_held_pushes(timestamptz) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.release_held_pushes(timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.release_held_pushes(timestamptz) TO service_role;

SELECT cron.schedule(
	'held-pushes-5min',
	'*/5 * * * *',
	$cron$ SELECT public.release_held_pushes(); $cron$
);
