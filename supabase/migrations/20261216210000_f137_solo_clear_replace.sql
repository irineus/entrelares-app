-- F-137 (PR 2) — a solo family clears and replaces its whole plan.
--
-- `clear_schedule_range` and `replace_schedule_range` spare a swapped day
-- because it is a deal between two people. With ONE caregiver holding an
-- account there is no deal: since 20261216180000 the mark is a direct, one-
-- person note, and sparing it would leave days behind in a month the
-- caregiver asked to clear.
--
-- Both bodies are 20260928210000's, VERBATIM, plus the F-137 lines (`v_solo`).
-- The signatures are the same, so the grants stay as they are.

CREATE OR REPLACE FUNCTION public.clear_schedule_range(p_from date, p_to date, p_child_id bigint DEFAULT NULL)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
DECLARE
	me           public.profiles%ROWTYPE;
	today        date;
	v_from       date;
	batch        uuid;
	v_solo       boolean;
	deleted      integer := 0;
	kept_frozen  integer := 0;
	kept_swap    integer := 0;
BEGIN
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid();
	IF me.id IS NULL THEN
		RAISE EXCEPTION 'Perfil não encontrado.' USING ERRCODE = 'check_violation';
	END IF;
	-- The same sentence the trigger raises for a single day, checked HERE so a
	-- non-admin is refused even over an empty range — a silent "0 deleted"
	-- would read as permission.
	IF NOT me.is_admin THEN
		RAISE EXCEPTION 'Um dia já planejado só pode ser limpo por um administrador.'
			USING ERRCODE = 'check_violation';
	END IF;
	IF p_from IS NULL OR p_to IS NULL OR p_to < p_from THEN
		RAISE EXCEPTION 'Intervalo de datas inválido.' USING ERRCODE = 'check_violation';
	END IF;

	-- F-137: in a solo family a swapped day is the caregiver's own mark, never
	-- a deal with somebody, so nothing spares it.
	v_solo := me.left_at IS NULL AND public.active_member_count(me.family_id) = 1;

	today  := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
	v_from := GREATEST(p_from, today);
	IF v_from > p_to THEN
		RETURN jsonb_build_object('deleted', 0, 'kept_frozen', 0, 'kept_swap', 0);
	END IF;

	-- What the WHERE below will spare, counted first so the numbers describe
	-- the same rows the DELETE saw. A frozen day counts as frozen even when it
	-- also holds an approved swap — the pending request is the stronger reason.
	SELECT
		COUNT(*) FILTER (WHERE frozen),
		COUNT(*) FILTER (WHERE NOT frozen AND swapped)
	INTO kept_frozen, kept_swap
	FROM (
		SELECT
			EXISTS (SELECT 1 FROM public.swap_requests s
			        WHERE s.family_id = d.family_id AND s.schedule_date = d.schedule_date
			          AND s.child_id IS NOT DISTINCT FROM d.child_id
			          AND s.status IN ('pending', 'revert_pending')) AS frozen,
			(NOT v_solo AND d.actual_parent_id IS NOT NULL AND d.actual_parent_id <> d.scheduled_parent_id) AS swapped
		FROM public.care_schedules d
		WHERE d.family_id = me.family_id
		  AND (p_child_id IS NULL OR d.child_id = p_child_id)
		  AND d.schedule_date BETWEEN v_from AND p_to
	) k;

	batch := gen_random_uuid();
	PERFORM set_config('app.schedule_batch', batch::text, true);
	PERFORM set_config('app.schedule_batch_kind', 'clear_range', true);

	DELETE FROM public.care_schedules d
	WHERE d.family_id = me.family_id
	  AND (p_child_id IS NULL OR d.child_id = p_child_id)
	  AND d.schedule_date BETWEEN v_from AND p_to
	  AND NOT EXISTS (SELECT 1 FROM public.swap_requests s
	                  WHERE s.family_id = d.family_id AND s.schedule_date = d.schedule_date
	                    AND s.child_id IS NOT DISTINCT FROM d.child_id
	                    AND s.status IN ('pending', 'revert_pending'))
	  AND (v_solo OR d.actual_parent_id IS NULL OR d.actual_parent_id = d.scheduled_parent_id);
	GET DIAGNOSTICS deleted = ROW_COUNT;

	PERFORM set_config('app.schedule_batch', '', true);
	PERFORM set_config('app.schedule_batch_kind', '', true);

	RETURN jsonb_build_object(
		'deleted',     deleted,
		'kept_frozen', kept_frozen,
		'kept_swap',   kept_swap,
		'batch_id',    batch);
END;
$function$;

CREATE OR REPLACE FUNCTION public.replace_schedule_range(p_from date, p_to date, p_days jsonb, p_child_id bigint DEFAULT NULL)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
DECLARE
	me            public.profiles%ROWTYPE;
	today         date;
	v_from        date;
	batch         uuid;
	v_solo        boolean;
	deleted       integer := 0;
	kept_frozen   integer := 0;
	kept_swap     integer := 0;
	inserted      integer := 0;
	offered       integer := 0;
BEGIN
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid();
	IF me.id IS NULL THEN
		RAISE EXCEPTION 'Perfil não encontrado.' USING ERRCODE = 'check_violation';
	END IF;
	IF NOT me.is_admin THEN
		RAISE EXCEPTION 'Um dia já planejado só pode ser limpo por um administrador.'
			USING ERRCODE = 'check_violation';
	END IF;
	IF p_from IS NULL OR p_to IS NULL OR p_to < p_from THEN
		RAISE EXCEPTION 'Intervalo de datas inválido.' USING ERRCODE = 'check_violation';
	END IF;
	IF p_days IS NULL OR jsonb_typeof(p_days) <> 'array' THEN
		RAISE EXCEPTION 'Lista de dias inválida.' USING ERRCODE = 'check_violation';
	END IF;
	-- A day outside the range would be planted on ground this call did not
	-- clear — a client bug, refused rather than half-honoured.
	IF EXISTS (
		SELECT 1 FROM jsonb_to_recordset(p_days) AS x(schedule_date date)
		WHERE x.schedule_date IS NULL OR x.schedule_date < p_from OR x.schedule_date > p_to
	) THEN
		RAISE EXCEPTION 'Todos os dias devem estar dentro do intervalo substituído.'
			USING ERRCODE = 'check_violation';
	END IF;
	-- F-07: the same rule for the lane — a day for another child would land
	-- in a lane this call did not clear.
	IF p_child_id IS NOT NULL AND EXISTS (
		SELECT 1 FROM jsonb_to_recordset(p_days) AS x(child_id bigint)
		WHERE x.child_id IS DISTINCT FROM p_child_id
	) THEN
		RAISE EXCEPTION 'Todos os dias devem ser da criança substituída.'
			USING ERRCODE = 'check_violation';
	END IF;

	-- F-137: in a solo family a swapped day is the caregiver's own mark, never
	-- a deal with somebody, so nothing spares it.
	v_solo := me.left_at IS NULL AND public.active_member_count(me.family_id) = 1;

	today  := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
	v_from := GREATEST(p_from, today);

	IF v_from <= p_to THEN
		SELECT
			COUNT(*) FILTER (WHERE frozen),
			COUNT(*) FILTER (WHERE NOT frozen AND swapped)
		INTO kept_frozen, kept_swap
		FROM (
			SELECT
				EXISTS (SELECT 1 FROM public.swap_requests s
				        WHERE s.family_id = d.family_id AND s.schedule_date = d.schedule_date
				          AND s.child_id IS NOT DISTINCT FROM d.child_id
				          AND s.status IN ('pending', 'revert_pending')) AS frozen,
				(NOT v_solo AND d.actual_parent_id IS NOT NULL AND d.actual_parent_id <> d.scheduled_parent_id) AS swapped
			FROM public.care_schedules d
			WHERE d.family_id = me.family_id
			  AND (p_child_id IS NULL OR d.child_id = p_child_id)
			  AND d.schedule_date BETWEEN v_from AND p_to
		) k;
	END IF;

	batch := gen_random_uuid();
	PERFORM set_config('app.schedule_batch', batch::text, true);
	PERFORM set_config('app.schedule_batch_kind', 'replace_range', true);

	IF v_from <= p_to THEN
		DELETE FROM public.care_schedules d
		WHERE d.family_id = me.family_id
		  AND (p_child_id IS NULL OR d.child_id = p_child_id)
		  AND d.schedule_date BETWEEN v_from AND p_to
		  AND NOT EXISTS (SELECT 1 FROM public.swap_requests s
		                  WHERE s.family_id = d.family_id AND s.schedule_date = d.schedule_date
		                    AND s.child_id IS NOT DISTINCT FROM d.child_id
		                    AND s.status IN ('pending', 'revert_pending'))
		  AND (v_solo OR d.actual_parent_id IS NULL OR d.actual_parent_id = d.scheduled_parent_id);
		GET DIAGNOSTICS deleted = ROW_COUNT;
	END IF;

	-- Past days in p_days are dropped here, not refused: the wizard validates
	-- its start against the client's clock, and a plan generated at 23:59 must
	-- not fail at 00:00 over its first day. `family_id` is stamped by
	-- trigger_a from the scheduled parent's profile, as for every insert; the
	-- lane guard judges each day's `child_id` against the family's mode.
	SELECT COUNT(*) INTO offered
	FROM jsonb_to_recordset(p_days) AS x(schedule_date date)
	WHERE x.schedule_date >= today;

	INSERT INTO public.care_schedules (schedule_date, scheduled_parent_id, handoff_time, notes, child_id)
	SELECT x.schedule_date, x.scheduled_parent_id, x.handoff_time, x.notes, x.child_id
	FROM jsonb_to_recordset(p_days)
	     AS x(schedule_date date, scheduled_parent_id bigint, handoff_time time, notes text, child_id bigint)
	WHERE x.schedule_date >= today
	ORDER BY x.child_id NULLS FIRST, x.schedule_date
	ON CONFLICT (family_id, child_id, schedule_date) DO NOTHING;
	GET DIAGNOSTICS inserted = ROW_COUNT;

	PERFORM set_config('app.schedule_batch', '', true);
	PERFORM set_config('app.schedule_batch_kind', '', true);

	RETURN jsonb_build_object(
		'deleted',       deleted,
		'kept_frozen',   kept_frozen,
		'kept_swap',     kept_swap,
		'inserted',      inserted,
		'kept_existing', offered - inserted,
		'batch_id',      batch);
END;
$function$;
