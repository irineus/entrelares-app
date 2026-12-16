-- =============================================================================
-- F-122 — the handoff reminder: one push before the day the child changes home
--
-- Owner, 16/12/2026: free, OFF by default, offered once the phone can ring, and
-- ONE moment per person — the eve at 19:00, the morning at 08:00, or 1, 2 or 3
-- hours before. The plan rarely has a time (7 of 59 handoffs on the day this
-- was decided), so whoever picked hours-before gets 08:00 on a day without one.
--
--   · `notification_prefs.handoff_moment` is the preference AND the switch:
--     NULL is off. F-134 adds its columns to this same table.
--   · A handoff is a planned day whose carer differs from the carer of the day
--     BEFORE it, in the same lane (F-07). No plan on the eve = not a handoff:
--     nobody can say who the child leaves.
--   · The two ends are told, never anybody else: whoever receives and whoever
--     hands over, each at their own moment, each with their own sentence.
--   · Once per person, day and lane (`handoff_reminders`). A reminder is only
--     ever sent in the 30 minutes after its instant: whoever turns it on after
--     that, or whose day changed after that, gets none for that handoff.
--
-- Pure SQL on pg_cron, the F-70/F-77/F-94 mould: a function + a ledger. Push
-- and in-app, never e-mail (F-59). The kill switch is T-83's
-- `push.disabled_types`.
-- =============================================================================


-- ── 1. The preference ────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.notification_prefs (
	profile_id     bigint PRIMARY KEY REFERENCES public.profiles (id) ON DELETE CASCADE,
	handoff_moment text CHECK (handoff_moment IN ('eve', 'morning', 'h1', 'h2', 'h3')),
	updated_at     timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.notification_prefs IS
	'One member''s notification choices. F-122: handoff_moment, NULL = no handoff reminder. Written only by RPC.';

ALTER TABLE public.notification_prefs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notification_prefs FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.notification_prefs TO authenticated;
GRANT ALL ON public.notification_prefs TO service_role;

DROP POLICY IF EXISTS notification_prefs_own_read ON public.notification_prefs;
CREATE POLICY notification_prefs_own_read ON public.notification_prefs
	FOR SELECT TO authenticated
	USING (profile_id IN (SELECT id FROM public.profiles WHERE user_id = auth.uid()));

CREATE OR REPLACE FUNCTION public.set_handoff_reminder(p_moment text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me public.profiles%ROWTYPE;
BEGIN
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid();
	-- A viewer is never one of the two ends of a handoff (F-50).
	IF me.id IS NULL OR me.left_at IS NOT NULL OR me.membership_type = 'viewer' THEN
		RAISE EXCEPTION 'O lembrete de entrega é de quem cuida nesta família.'
			USING ERRCODE = 'insufficient_privilege';
	END IF;
	IF p_moment IS NOT NULL AND p_moment NOT IN ('eve', 'morning', 'h1', 'h2', 'h3') THEN
		RAISE EXCEPTION 'Momento do lembrete inválido.' USING ERRCODE = 'check_violation';
	END IF;

	INSERT INTO public.notification_prefs (profile_id, handoff_moment, updated_at)
	VALUES (me.id, p_moment, now())
	ON CONFLICT (profile_id) DO UPDATE
	SET handoff_moment = EXCLUDED.handoff_moment, updated_at = now();
END;
$$;

ALTER FUNCTION public.set_handoff_reminder(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.set_handoff_reminder(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_handoff_reminder(text) TO authenticated, service_role;


-- ── 2. The ledger ────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.handoff_reminders (
	profile_id    bigint NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
	schedule_date date   NOT NULL,
	child_id      bigint REFERENCES public.children (id) ON DELETE CASCADE,
	sent_at       timestamptz NOT NULL DEFAULT now(),
	CONSTRAINT handoff_reminders_once
		UNIQUE NULLS NOT DISTINCT (profile_id, schedule_date, child_id)
);

COMMENT ON TABLE public.handoff_reminders IS
	'F-122: one row per person, handoff day and lane already reminded. Service role only; rows a week old are purged by the job itself.';

ALTER TABLE public.handoff_reminders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.handoff_reminders FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.handoff_reminders TO service_role;


-- ── 3. When one reminder is due ──────────────────────────────────────────────
-- Mirrored by `HandoffReminderRules.dueAt` (core), which the app uses to say
-- what the choice means; `handoff_reminder_mirror_test` pins the two. The São
-- Paulo wall clock, as a timestamp without zone:
--   · the eve, 19:00;
--   · the morning, 08:00 — unless the handoff is before 09:00, when an 08:00
--     reminder would arrive with the child at the door: then the eve;
--   · N hours before — 08:00 when the day has no time, and the eve when the
--     instant would fall before 07:00.

CREATE OR REPLACE FUNCTION public.handoff_reminder_due_at(p_moment text, p_day date, p_time time)
RETURNS timestamp
LANGUAGE sql IMMUTABLE
SET search_path TO 'public'
AS $$
	SELECT CASE
		WHEN p_moment = 'eve' THEN (p_day - 1) + time '19:00'
		WHEN p_moment = 'morning' THEN
			CASE WHEN p_time < time '09:00'
			     THEN (p_day - 1) + time '19:00'
			     ELSE p_day + time '08:00' END
		WHEN p_moment IN ('h1', 'h2', 'h3') THEN
			CASE WHEN p_time IS NULL THEN p_day + time '08:00'
			     WHEN (p_day + p_time) - make_interval(hours => right(p_moment, 1)::int)
			          < p_day + time '07:00'
			     THEN (p_day - 1) + time '19:00'
			     ELSE (p_day + p_time) - make_interval(hours => right(p_moment, 1)::int) END
	END;
$$;

ALTER FUNCTION public.handoff_reminder_due_at(text, date, time) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.handoff_reminder_due_at(text, date, time) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.handoff_reminder_due_at(text, date, time) TO service_role;


-- ── 4. The selection ─────────────────────────────────────────────────────────
-- `p_now` defaults to now() (what the cron sends); the DB gate passes the
-- instant it wants judged.

CREATE OR REPLACE FUNCTION public.handoff_reminders_due(p_now timestamptz DEFAULT now())
RETURNS TABLE (profile_id bigint, schedule_date date, child_id bigint)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
#variable_conflict use_column
DECLARE
	wall   timestamp := p_now AT TIME ZONE 'America/Sao_Paulo';
	today  date := wall::date;
	rec    record;
	who    text;
	kid    text;
	d_pt   text;
	lead   text;
	body   text;
BEGIN
	DELETE FROM public.handoff_reminders h WHERE h.schedule_date < today - 7;

	FOR rec IN
		SELECT h.fam_id, h.day, h.lane, h.at_time, h.receiver, h.giver, h.mode,
		       p.id AS me, (p.id = h.receiver) AS receives
		  FROM (
			SELECT d.family_id AS fam_id,
			       d.schedule_date AS day,
			       d.child_id AS lane,
			       d.handoff_time AS at_time,
			       f.schedule_mode AS mode,
			       coalesce(d.actual_parent_id, d.scheduled_parent_id) AS receiver,
			       coalesce(b.actual_parent_id, b.scheduled_parent_id) AS giver
			  FROM public.care_schedules d
			  JOIN public.families f ON f.id = d.family_id
			  JOIN public.care_schedules b
			    ON b.family_id = d.family_id
			   AND b.schedule_date = d.schedule_date - 1
			   AND b.child_id IS NOT DISTINCT FROM d.child_id
			 WHERE d.schedule_date IN (today, today + 1)
			   AND (d.child_id IS NULL) = (f.schedule_mode = 'single')
			   AND NOT EXISTS (SELECT 1 FROM public.family_deletion_requests x
			                    WHERE x.family_id = d.family_id AND x.status = 'pending')
		  ) h
		  JOIN public.profiles p ON p.id IN (h.receiver, h.giver)
		  JOIN public.notification_prefs n ON n.profile_id = p.id
		 WHERE h.receiver <> h.giver
		   AND n.handoff_moment IS NOT NULL
		   AND p.user_id IS NOT NULL
		   AND p.left_at IS NULL
		   AND p.membership_type <> 'viewer'
		   AND wall >= public.handoff_reminder_due_at(n.handoff_moment, h.day, h.at_time)
		   AND wall <  public.handoff_reminder_due_at(n.handoff_moment, h.day, h.at_time)
		               + interval '30 minutes'
		   AND NOT EXISTS (SELECT 1 FROM public.handoff_reminders s
		                    WHERE s.profile_id = p.id
		                      AND s.schedule_date = h.day
		                      AND s.child_id IS NOT DISTINCT FROM h.lane)
		 ORDER BY h.fam_id, h.day, h.lane, p.id
	LOOP
		INSERT INTO public.handoff_reminders (profile_id, schedule_date, child_id)
		VALUES (rec.me, rec.day, rec.lane);

		-- The other end of the handoff.
		SELECT nullif(btrim(full_name), '') INTO who FROM public.profiles
		 WHERE id = CASE WHEN rec.receives THEN rec.giver ELSE rec.receiver END;
		who := coalesce(who, 'Outro responsável');

		-- The child: the lane's own, or the family's only one. A family with
		-- two children on one plan reads a sentence that names none of them.
		kid := NULL;
		IF rec.lane IS NOT NULL THEN
			SELECT nullif(btrim(c.first_name), '') INTO kid
			  FROM public.children c WHERE c.id = rec.lane;
		ELSIF (SELECT count(*) FROM public.children c WHERE c.family_id = rec.fam_id) = 1 THEN
			SELECT nullif(btrim(c.first_name), '') INTO kid
			  FROM public.children c WHERE c.family_id = rec.fam_id;
		END IF;

		-- PT-BR byte-identical to the catalog (U-13); the reader's device
		-- rebuilds it from `params` in their own language.
		d_pt := to_char(rec.day, 'DD/MM/YYYY');
		lead := CASE WHEN rec.day = today THEN 'Hoje' ELSE 'Amanhã' END
		        || coalesce(' às ' || to_char(rec.at_time, 'HH24:MI'), '');
		body := CASE
			WHEN rec.receives AND kid IS NOT NULL THEN lead || ', ' || kid || ' fica com você.'
			WHEN rec.receives                     THEN lead || ', você recebe de ' || who || '.'
			WHEN kid IS NOT NULL                  THEN lead || ', ' || kid || ' vai para ' || who || '.'
			ELSE                                       lead || ', você entrega para ' || who || '.'
		END;

		INSERT INTO public.notifications
			(recipient_profile_id, type, title, message, params, is_read, created_at)
		VALUES (
			rec.me,
			'handoff_reminder',
			'Entrega de ' || d_pt,
			body,
			-- `child_name`, never `child`: that key is the suffix every other
			-- heading appends (F-07), and here the sentence already says it.
			jsonb_strip_nulls(jsonb_build_object(
				'kind', CASE WHEN rec.receives THEN 'receive' ELSE 'give' END,
				'when', CASE WHEN rec.day = today THEN 'today' ELSE 'tomorrow' END,
				'date', to_char(rec.day, 'YYYY-MM-DD'),
				'time', to_char(rec.at_time, 'HH24:MI'),
				'name', who,
				'child_name', kid)),
			false, now()
		);

		profile_id    := rec.me;
		schedule_date := rec.day;
		child_id      := rec.lane;
		RETURN NEXT;
	END LOOP;
END;
$$;

ALTER FUNCTION public.handoff_reminders_due(timestamptz) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.handoff_reminders_due(timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.handoff_reminders_due(timestamptz) TO service_role;


-- ── 5. Schedule ──────────────────────────────────────────────────────────────
-- Every five minutes: a handoff has any minute of the day, and "1 hour before"
-- five minutes late is still before.

SELECT cron.schedule(
	'handoff-reminders-5min',
	'*/5 * * * *',
	$cron$ SELECT public.handoff_reminders_due(); $cron$
);


-- ── 6. Push: `handoff_reminder` ──────────────────────────────────────────────
-- Body copied VERBATIM from 20261130120000 (F-112) with the type added; the
-- filter keeps its literal list shape, which T-83's `app_settings_cross_check`
-- and the push mirror read.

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
