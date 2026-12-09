-- =============================================================================
-- F-124 + F-125 (09/12/2026) — what started under Premium finishes after it,
-- and the way back to free is said.
--
-- Origin: the T-118 flow review (06/12/2026), pattern 2: Premium → free was
-- treated as "writes are refused", without looking at what was half-way.
-- Decided by the owner on 09/12/2026, one delivery for both cards:
--
-- F-124 · Shared expenses. A settle-up records money that ALREADY changed
--   hands; confirming it is correcting the record, not a feature. On the free
--   plan the receiver still confirms or refuses, the payer still takes it
--   back, and the debtor may still RECORD a payment — `settlement_room`
--   already bounds it by the open balance, so it settles a debt and never
--   creates one. A new expense, its edit/delete and the "Lembrar" nudge stay
--   Premium (`expense_writer_guard`, unchanged).
--
-- F-124 · Agenda reminders. A reminder already set keeps ringing after the
--   downgrade, until the event happens — routines included. The filter F-55
--   wrote in `agenda_reminders_due` ("Downgrade: the reminders of Premium
--   items stop") goes. Because a Premium item is read-only on the free plan,
--   a reminder nobody can turn off would follow; so on the free plan the
--   family may TAKE AWAY — never add: turn the reminder off
--   (`clear_child_event_reminder`, new), delete the item
--   (`delete_child_event`), stop the routine (`stop_child_routine`). Editing
--   and creating a Premium item stay refused.
--
-- F-125 · The end of a paid subscription told nobody: the grace cron and both
--   billing webhooks flip `families.plan` and write only `billing_events`.
--   One AFTER UPDATE trigger on that column (the single writer, F-09's shape)
--   tells the family's admins ONCE per downgrade: `premium_trial`, kind
--   `subscription_ended`, push + in-app, no e-mail (F-59), no new push type.
--   The tap opens /family/plan, which now says what changes on the free plan.
--   The trial's own end keeps F-77's `ended` — the trial never moves `plan`.
--
-- Not a policy change: the Terms already promise "nenhum dado é apagado".
-- Every body below is copied VERBATIM from its latest definition (named in
-- each section) with only the marked change.
-- =============================================================================


-- ── 1. The settle-up guard: the expense guard without the Premium gate ───────
-- Same caller rules as `expense_writer_guard` (20260924160000): the module's
-- flag (the kill switch still stops everything), an active full caregiver.

CREATE OR REPLACE FUNCTION public.expense_settle_guard()
RETURNS public.profiles
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me public.profiles%ROWTYPE;
BEGIN
	IF NOT public.setting_bool('feature.expenses', false) THEN
		RAISE EXCEPTION 'As despesas ainda não estão disponíveis.'
			USING ERRCODE = 'feature_not_supported';
	END IF;
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid();
	IF me.id IS NULL OR me.left_at IS NOT NULL OR me.membership_type <> 'full' THEN
		RAISE EXCEPTION 'Sua conta não pode lançar despesas.'
			USING ERRCODE = 'insufficient_privilege';
	END IF;
	-- F-124: no Premium check. A settle-up only settles what already exists.
	RETURN me;
END;
$$;

ALTER FUNCTION public.expense_settle_guard() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.expense_settle_guard() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expense_settle_guard() TO service_role;


-- ── 2. "I paid X to Y" ───────────────────────────────────────────────────────
-- Body from 20261005200000_f93_settlement_note_reference.sql; only the guard.

CREATE OR REPLACE FUNCTION public.request_settlement(
	p_child_id  bigint,
	p_to        bigint,
	p_amount    bigint,
	p_reference text DEFAULT NULL)
RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me      public.profiles%ROWTYPE := public.expense_settle_guard();
	max_amt bigint := public.setting_int('expenses.max_amount_cents', 10000000);
	v_ref   text;
	room    bigint;
	new_id  bigint;
BEGIN
	IF p_to IS NULL OR p_to = me.id OR NOT public.expense_member_ok(me.family_id, p_to) THEN
		RAISE EXCEPTION 'Escolha o responsável que recebeu o pagamento.' USING ERRCODE = 'check_violation';
	END IF;
	IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_to AND user_id IS NOT NULL) THEN
		RAISE EXCEPTION 'Quem recebeu ainda não tem conta para confirmar o acerto.' USING ERRCODE = 'check_violation';
	END IF;
	IF p_amount IS NULL OR p_amount <= 0 THEN
		RAISE EXCEPTION 'Informe o valor do acerto.' USING ERRCODE = 'check_violation';
	END IF;
	IF p_amount > max_amt THEN
		RAISE EXCEPTION 'O valor passa do limite de % por acerto.', public.brl_text(max_amt)
			USING ERRCODE = 'check_violation';
	END IF;
	IF p_child_id IS NOT NULL AND NOT EXISTS (
		SELECT 1 FROM public.children WHERE id = p_child_id AND family_id = me.family_id) THEN
		RAISE EXCEPTION 'Criança não encontrada na sua família.' USING ERRCODE = 'check_violation';
	END IF;
	v_ref := public.settlement_text(p_reference, 'A referência');

	-- The owner's validation: a payment settles a debt, it never creates one.
	-- Serialised per family, so two taps cannot both fit the same room.
	-- F-124: this bound is also what lets a FREE family record a payment.
	PERFORM pg_advisory_xact_lock(hashtext('settlement:' || me.family_id::text));
	room := public.settlement_room(me.family_id, p_child_id, me.id, p_to);
	IF room <= 0 THEN
		RAISE EXCEPTION 'Você não tem saldo a pagar a essa pessoa.' USING ERRCODE = 'check_violation';
	END IF;
	IF p_amount > room THEN
		RAISE EXCEPTION 'O valor passa do que você deve a essa pessoa (%).', public.brl_text(room)
			USING ERRCODE = 'check_violation';
	END IF;

	INSERT INTO public.expense_settlements
		(family_id, child_id, from_profile, to_profile, amount_cents, created_by, reference)
	VALUES (me.family_id, p_child_id, me.id, p_to, p_amount, me.id, v_ref)
	RETURNING id INTO new_id;
	PERFORM public.settlement_notify(new_id);
	RETURN new_id;
END;
$$;


-- ── 3. Only the one who RECEIVED answers ────────────────────────────────────
-- Body from 20261005200000_f93_settlement_note_reference.sql; only the guard.

CREATE OR REPLACE FUNCTION public.answer_settlement(
	p_id       bigint,
	p_received boolean,
	p_note     text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me     public.profiles%ROWTYPE := public.expense_settle_guard();
	st     public.expense_settlements%ROWTYPE;
	v_note text;
BEGIN
	SELECT * INTO st FROM public.expense_settlements
	WHERE id = p_id AND family_id = me.family_id
	FOR UPDATE;
	IF st.id IS NULL OR st.to_profile <> me.id THEN
		RAISE EXCEPTION 'Só quem recebeu confirma o acerto.' USING ERRCODE = 'insufficient_privilege';
	END IF;
	IF st.status <> 'pending' THEN
		RAISE EXCEPTION 'Este acerto já foi respondido.' USING ERRCODE = 'check_violation';
	END IF;
	IF p_received IS NULL THEN
		RAISE EXCEPTION 'Diga se recebeu ou não o pagamento.' USING ERRCODE = 'check_violation';
	END IF;
	v_note := public.settlement_text(p_note, 'O comentário');
	UPDATE public.expense_settlements
	SET status      = CASE WHEN p_received THEN 'confirmed' ELSE 'rejected' END,
	    answered_at = now(),
	    answer_note = v_note
	WHERE id = st.id;
	PERFORM public.settlement_notify(st.id);
END;
$$;


-- ── 4. The one who recorded it takes it back while it waits ─────────────────
-- Body from 20260924160000_f34_expenses.sql; only the guard.

CREATE OR REPLACE FUNCTION public.cancel_settlement(p_id bigint)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me public.profiles%ROWTYPE := public.expense_settle_guard();
	st public.expense_settlements%ROWTYPE;
BEGIN
	SELECT * INTO st FROM public.expense_settlements
	WHERE id = p_id AND family_id = me.family_id
	FOR UPDATE;
	IF st.id IS NULL OR st.from_profile <> me.id THEN
		RAISE EXCEPTION 'Só quem registrou o acerto pode cancelá-lo.' USING ERRCODE = 'insufficient_privilege';
	END IF;
	IF st.status <> 'pending' THEN
		RAISE EXCEPTION 'Este acerto já foi respondido.' USING ERRCODE = 'check_violation';
	END IF;
	UPDATE public.expense_settlements SET status = 'cancelled', answered_at = now() WHERE id = st.id;
END;
$$;


-- ── 5. Reminders already set keep ringing ───────────────────────────────────
-- Body from 20261008180000_f105_agenda_eve_reminders.sql; the Premium filter
-- is gone (F-124). Nothing a free family can CREATE carries a structured
-- reminder — `add_child_event` / `save_child_routine` refuse it — so every
-- structured reminder this job finds on a free family was set under Premium.

CREATE OR REPLACE FUNCTION public.agenda_reminders_due(p_family_id bigint DEFAULT NULL)
RETURNS int
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
	ev    public.child_events%ROWTYPE;
	sent  int := 0;
BEGIN
	IF NOT public.setting_bool('feature.child_agenda', false) THEN
		RETURN 0;
	END IF;

	FOR ev IN
		UPDATE public.child_events ce SET reminded_at = now()
		WHERE ce.id IN (
			SELECT x.id FROM public.child_events x
			WHERE x.remind_minutes IS NOT NULL
			  AND x.reminded_at IS NULL
			  AND x.deleted_at IS NULL
			  AND x.start_time IS NOT NULL
			  AND x.notify_to <> 'none'
			  AND x.event_date BETWEEN today - 1 AND today + 1
			  AND (p_family_id IS NULL OR x.family_id = p_family_id)
			  -- F-105: -1 is "na véspera às 19h", a fixed hour of the day before;
			  -- every other value is minutes before the start.
			  AND (CASE WHEN x.remind_minutes = -1
			            THEN ((x.event_date - 1) + time '19:00') AT TIME ZONE 'America/Sao_Paulo'
			            ELSE ((x.event_date + x.start_time) AT TIME ZONE 'America/Sao_Paulo')
			                 - make_interval(mins => x.remind_minutes)
			       END) <= now()
			  AND ((x.event_date + x.start_time) AT TIME ZONE 'America/Sao_Paulo')
			        + interval '10 minutes' > now()
			  -- F-124: a downgrade no longer silences a reminder already set;
			  -- the free plan may turn it off (`clear_child_event_reminder`).
			FOR UPDATE SKIP LOCKED)
		RETURNING ce.*
	LOOP
		sent := sent + public.agenda_notify(ev, 'agenda_reminder', ev.created_by);
	END LOOP;
	RETURN sent;
END;
$$;


-- ── 6. The free plan may take away: the row a REMOVAL may touch ─────────────
-- `agenda_editable_row` (20260924110000) without its Premium check: found in
-- the family, alive, today or ahead. Used only by the removing paths.

CREATE OR REPLACE FUNCTION public.agenda_removable_row(p_me public.profiles, p_event_id bigint)
RETURNS public.child_events
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	ev    public.child_events%ROWTYPE;
	today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
BEGIN
	SELECT * INTO ev FROM public.child_events
	WHERE id = p_event_id AND family_id = p_me.family_id AND deleted_at IS NULL;
	IF ev.id IS NULL THEN
		RAISE EXCEPTION 'Evento não encontrado na agenda da sua família.'
			USING ERRCODE = 'no_data_found';
	END IF;
	IF ev.event_date < today THEN
		RAISE EXCEPTION 'A agenda aceita eventos de hoje em diante. Um dia que já passou é só leitura.'
			USING ERRCODE = 'check_violation';
	END IF;
	RETURN ev;
END;
$$;

ALTER FUNCTION public.agenda_removable_row(public.profiles, bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.agenda_removable_row(public.profiles, bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.agenda_removable_row(public.profiles, bigint) TO service_role;

-- Body from 20260924110000_f55_agenda_events.sql; the removable row instead
-- of the editable one (F-124: deleting is taking away).
CREATE OR REPLACE FUNCTION public.delete_child_event(p_event_id bigint)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me public.profiles%ROWTYPE := public.agenda_writer_guard();
	ev public.child_events%ROWTYPE;
BEGIN
	ev := public.agenda_removable_row(me, p_event_id);
	UPDATE public.child_events SET deleted_by = me.id, deleted_at = now()
	WHERE id = ev.id;
END;
$$;

-- New: turn one item's reminder off, on any plan. Touches nothing the
-- routine trigger compares (`child_event_leave_routine`), so a routine's item
-- stays in its routine. A reminder already sent has nothing left to turn off.
CREATE OR REPLACE FUNCTION public.clear_child_event_reminder(p_event_id bigint)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me public.profiles%ROWTYPE := public.agenda_writer_guard();
	ev public.child_events%ROWTYPE;
BEGIN
	ev := public.agenda_removable_row(me, p_event_id);
	IF ev.remind_minutes IS NULL OR ev.reminded_at IS NOT NULL THEN
		RAISE EXCEPTION 'Este item não tem lembrete para desligar.'
			USING ERRCODE = 'check_violation';
	END IF;
	UPDATE public.child_events
	SET remind_minutes = NULL,
	    updated_by     = me.id,
	    updated_at     = now()
	WHERE id = ev.id;
END;
$$;

ALTER FUNCTION public.clear_child_event_reminder(bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.clear_child_event_reminder(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.clear_child_event_reminder(bigint) TO authenticated, service_role;

-- Body from 20260924120000_f55_agenda_routine.sql; the Premium check is gone
-- (F-124: stopping a routine is taking away).
CREATE OR REPLACE FUNCTION public.stop_child_routine(p_routine_id uuid, p_from date)
RETURNS int
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me      public.profiles%ROWTYPE := public.agenda_writer_guard();
	today   date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
	r       public.child_routines%ROWTYPE;
	removed int := 0;
BEGIN
	IF p_from IS NULL OR p_from < today THEN
		RAISE EXCEPTION 'A agenda aceita eventos de hoje em diante. Um dia que já passou é só leitura.'
			USING ERRCODE = 'check_violation';
	END IF;

	SELECT * INTO r FROM public.child_routines
	WHERE id = p_routine_id AND family_id = me.family_id AND stopped_at IS NULL
	FOR UPDATE;
	IF r.id IS NULL THEN
		RAISE EXCEPTION 'Rotina não encontrada na agenda da sua família.'
			USING ERRCODE = 'no_data_found';
	END IF;

	UPDATE public.child_events SET deleted_by = me.id, deleted_at = now()
	WHERE batch_id = r.id AND deleted_at IS NULL AND event_date >= p_from;
	GET DIAGNOSTICS removed = ROW_COUNT;

	UPDATE public.child_routines SET stopped_by = me.id, stopped_at = now()
	WHERE id = r.id;

	RETURN removed;
END;
$$;


-- ── 7. F-125: the end of a paid Premium is told, once per downgrade ─────────
-- Fires on every writer of `plan`: `set_family_plan` (Asaas webhook, Play
-- webhook and verify) and `billing_grace_downgrade` (the hourly cron, which
-- updates the column directly). A family still Premium by another road (an
-- operator comp) hears nothing; nor does one with a pending deletion (F-70,
-- F-77). Recipients: the admins with an account — only an admin can
-- subscribe again on either rail (F-77's reasoning).

CREATE OR REPLACE FUNCTION public.premium_ended_notice()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	v_day  date := (timezone('America/Sao_Paulo', now()))::date;
	v_date text := to_char(v_day, 'DD/MM/YYYY');
BEGIN
	IF public.is_premium(NEW.id) THEN
		RETURN NEW;
	END IF;
	IF EXISTS (SELECT 1 FROM public.family_deletion_requests d
	           WHERE d.family_id = NEW.id AND d.status = 'pending') THEN
		RETURN NEW;
	END IF;

	INSERT INTO public.notifications (recipient_profile_id, type, title, message, params)
	SELECT p.id, 'premium_trial',
	       'O Premium da família terminou',
	       'O Premium da família terminou em ' || v_date ||
	       '. Nada foi apagado: a família segue no plano gratuito, e o Premium pode ser assinado de novo a qualquer momento.',
	       jsonb_build_object('kind', 'subscription_ended',
	                          'date', to_char(v_day, 'YYYY-MM-DD'))
	  FROM public.profiles p
	 WHERE p.family_id = NEW.id
	   AND p.is_admin
	   AND p.left_at IS NULL
	   AND p.user_id IS NOT NULL;

	RETURN NEW;
END;
$$;

ALTER FUNCTION public.premium_ended_notice() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.premium_ended_notice() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trigger_premium_ended_notice ON public.families;
CREATE TRIGGER trigger_premium_ended_notice
	AFTER UPDATE OF plan ON public.families
	FOR EACH ROW
	WHEN (OLD.plan = 'premium' AND NEW.plan = 'free')
	EXECUTE FUNCTION public.premium_ended_notice();
