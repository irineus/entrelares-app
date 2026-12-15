-- U-74 — a member notice says WHICH member, so its tap opens their profile.
--
-- WHY. `member_joined` and `member_returned` stored the name alone
-- (`params.name`, U-13). The row and the push could only land on "Todas" — a
-- dead end after "Ana juntou-se à família" — and the owner chose the member's
-- profile as the destination (15/12/2026). The client cannot find the member
-- by name (two members may share one, and a name changes), so the writer has
-- to say who.
--
-- WHAT. Both writers gain `profile_id` (the member who joined / came back) in
-- `params`. Nothing else in either body changes: the stored title and message,
-- the recipients and every rule of `cancel_account_deletion` are copied from
-- their latest definitions (20260806180000_u13_notification_params_rest.sql;
-- the F-56 triggers of 20260909120000 call the function unchanged).
-- `send-push-notification` passes the id on as `profile`; the app and the web
-- worker open `/family/profile/<id>`. A row written before this migration has
-- no id, and both channels open Família — no backfill (the history is a list
-- of notices, not of members).

-- ── notify_member_joined ─────────────────────────────────────────────────────
-- From 20260806180000_u13_notification_params_rest.sql.

CREATE OR REPLACE FUNCTION public.notify_member_joined()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
	INSERT INTO public.notifications (recipient_profile_id, type, title, message, params)
	SELECT p.id, 'member_joined',
	       'Novo responsável na família',
	       NEW.full_name || ' juntou-se à família. Confira o calendário para incluí-lo no planejamento.',
	       jsonb_build_object('name', NEW.full_name, 'profile_id', NEW.id)
	FROM public.profiles p
	WHERE p.family_id = NEW.family_id
	  AND p.id <> NEW.id
	  AND p.left_at IS NULL
	  AND p.user_id IS NOT NULL;

	RETURN NEW;
END;
$$;

ALTER FUNCTION public.notify_member_joined() OWNER TO postgres;

-- ── cancel_account_deletion ──────────────────────────────────────────────────
-- From 20260806180000_u13_notification_params_rest.sql — only the
-- `member_returned` params change.

CREATE OR REPLACE FUNCTION public.cancel_account_deletion()
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me public.profiles%ROWTYPE;
BEGIN
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid();
	IF me.id IS NULL OR me.left_at IS NULL THEN
		RAISE EXCEPTION 'Não há saída pendente para cancelar.' USING ERRCODE = 'check_violation';
	END IF;

	IF NOT public.is_elevated() THEN
		RAISE EXCEPTION 'ELEVATION_REQUIRED: Confirme sua senha para cancelar a saída.'
			USING ERRCODE = 'insufficient_privilege';
	END IF;

	-- Return only if a seat is still free (the leaver does not count while
	-- left_at is set, so a full family means the seat was refilled).
	IF public.active_member_count(me.family_id) >= 4 THEN
		RAISE EXCEPTION 'A família já preencheu a vaga; não é possível cancelar a saída.'
			USING ERRCODE = 'check_violation';
	END IF;

	UPDATE public.profiles
	SET left_at = NULL,
	    deletion_scheduled_for = NULL,
	    color_slot = CASE
	        WHEN me.color_slot IS NOT NULL AND NOT EXISTS (
	            SELECT 1 FROM public.profiles a
	            WHERE a.family_id = me.family_id AND a.left_at IS NULL
	              AND a.user_id IS NOT NULL AND a.id <> me.id
	              AND a.color_slot = me.color_slot)
	        THEN me.color_slot                                   -- old color still free
	        ELSE public.next_free_color_slot(me.family_id) END   -- take the freed one
	WHERE id = me.id;

	INSERT INTO public.account_logs (family_id, actor_profile_id, target_profile_id, action)
	VALUES (me.family_id, me.id, me.id, 'account_deletion_cancelled');

	-- Heads-up to the other active members that the person is back.
	INSERT INTO public.notifications (recipient_profile_id, type, title, message, params)
	SELECT p.id, 'member_returned',
	       'Responsável voltou à família',
	       me.full_name || ' cancelou a saída e voltou à família.',
	       jsonb_build_object('name', me.full_name, 'profile_id', me.id)
	FROM public.profiles p
	WHERE p.family_id = me.family_id AND p.left_at IS NULL AND p.user_id IS NOT NULL AND p.id <> me.id;
END;
$$;

ALTER FUNCTION public.cancel_account_deletion() OWNER TO postgres;
