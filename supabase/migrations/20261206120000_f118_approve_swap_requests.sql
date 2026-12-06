-- =============================================================================
-- F-118 — "Aprovar os N pedidos": the target answers every open request with
-- ONE confirmed action (owner, 06/12/2026)
--
-- The F-114 problem from the receiving side: the other caregiver arrives
-- through the F-116 link on "Para você" with several open requests and little
-- time. Approving them one by one meant N taps — and N separate S-25
-- transactions, each writing its own three notifications, so the requester's
-- phone rang "Troca aprovada!" N times.
--
--   * approve_swap_requests(p_ids, p_note, p_notifications) — SECURITY
--     DEFINER, ONE transaction. Every id is locked FOR UPDATE first, in id
--     order (two batches touching the same rows cannot deadlock), and the list
--     is judged WHOLE before anything moves: an id that is not a request of
--     the caller's family, or a request the caller is not the target of,
--     refuses the entire batch with the S-25 sentence. Then each request is
--     approved by S-25's own `approve_swap_request` — the same lock, the same
--     `enforce_day_protection` path (`swap_target_write_ok`), a revert's
--     `restore_pre_edit_state`, T-27 and T-45 as for a single approval — in
--     date order, the order the F-115 preview replays them in. There is no
--     second way for a day to change hands (§2).
--   * A request that is no longer open (answered or cancelled between the
--     confirmation and the tap — the owner's "pula e informa") is SKIPPED and
--     reported, never an error: the answer carries `approved` and `skipped`.
--     Ids are explicit on purpose: a request that arrived after the reader
--     opened the confirmation is not in the list, so nothing is approved that
--     the reader did not see.
--   * Notifications: the client sends the drafts it would have sent for each
--     request (core keeps those texts, as in S-25), each tagged with its
--     `request_id`. Only the drafts of requests that actually changed count.
--     Per recipient and role, ONE draft is inserted as is (with its
--     `swap_request_id`, so the F-07 child stamp still applies); two or more
--     become ONE row composed here from the server's own data — count, first
--     and last day, the approver's name, the note, the child when every
--     request is one child's lane — exactly F-81's single/batch shape:
--       requester  → `swap_approved`      kind `batch` (pushed)
--       approver   → `swap_approved_self` kind `batch` (a receipt, no push)
--       the others → `swap_family_info`   kind `batch` (F-28, no push)
--     A batch row carries `from`, never `date`: every Android build already in
--     a pocket renders `swap_approved` from `date` WITHOUT reading `kind`, and
--     would have said "X aceitou que você fique com a criança no dia <first>"
--     — false. With no `date` those builds fall back to the stored PT-BR
--     sentence, which is true; a build carrying F-118 reads `kind`.
--   * The stored PT-BR sentences are byte-identical to the Dart catalog
--     (U-13); the gate suite `swap_approve_batch` pins them.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.approve_swap_requests(
	p_ids           bigint[],
	p_note          text  DEFAULT NULL,
	p_notifications jsonb DEFAULT '[]'::jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me        public.profiles%ROWTYPE;
	ids       bigint[];
	locked    integer;
	r         record;
	res       jsonb;
	approved  bigint[] := '{}';
	skipped   bigint[] := '{}';
	note      text := NULLIF(btrim(p_note), '');
	g         record;
	lane      text;
	who       text;
	first_day date;
	last_day  date;
BEGIN
	SELECT * INTO me FROM public.profiles WHERE user_id = auth.uid() AND left_at IS NULL;
	IF me.id IS NULL THEN
		RAISE EXCEPTION 'Sessão inválida. Entre novamente.'
			USING ERRCODE = 'insufficient_privilege';
	END IF;

	SELECT array_agg(DISTINCT x ORDER BY x) INTO ids
	FROM unnest(COALESCE(p_ids, '{}'::bigint[])) AS x
	WHERE x IS NOT NULL;
	IF ids IS NULL THEN
		RAISE EXCEPTION 'Nenhum pedido para aprovar.'
			USING ERRCODE = 'invalid_parameter_value';
	END IF;

	-- Lock every row, in id order, before judging any of them.
	SELECT count(*) INTO locked FROM (
		SELECT s.id FROM public.swap_requests s
		WHERE s.id = ANY (ids) AND s.family_id = me.family_id
		ORDER BY s.id
		FOR UPDATE
	) l;
	IF locked <> cardinality(ids) THEN
		RAISE EXCEPTION 'Solicitação não encontrada.'
			USING ERRCODE = 'no_data_found';
	END IF;

	-- The list is judged whole: one request that is not the caller's to
	-- answer refuses the batch, before anything moves.
	IF EXISTS (SELECT 1 FROM public.swap_requests s
	           WHERE s.id = ANY (ids) AND s.target_profile_id IS DISTINCT FROM me.id) THEN
		RAISE EXCEPTION 'Só quem recebeu a solicitação pode respondê-la.'
			USING ERRCODE = 'insufficient_privilege';
	END IF;

	-- Each open request through S-25's own approval, in date order. No drafts
	-- go in here: the notices are written once, below, for the whole batch.
	FOR r IN
		SELECT s.id, s.status FROM public.swap_requests s
		WHERE s.id = ANY (ids)
		ORDER BY s.schedule_date, s.id
	LOOP
		IF r.status IN ('pending', 'revert_pending') THEN
			res := public.approve_swap_request(r.id, note, '[]'::jsonb);
			IF (res->>'changed')::boolean THEN
				approved := approved || r.id;
			ELSE
				skipped := skipped || r.id;
			END IF;
		ELSE
			skipped := skipped || r.id;
		END IF;
	END LOOP;

	who := COALESCE(NULLIF(btrim(me.full_name), ''), 'Outro responsável');

	IF cardinality(approved) > 0
	   AND p_notifications IS NOT NULL AND jsonb_typeof(p_notifications) = 'array' THEN
		FOR g IN
			WITH drafts AS (
				SELECT n,
				       CASE WHEN (n->>'request_id') ~ '^[0-9]+$'
				            THEN (n->>'request_id')::bigint END AS request_id,
				       CASE WHEN (n->>'recipient_profile_id') ~ '^[0-9]+$'
				            THEN (n->>'recipient_profile_id')::bigint END AS recipient,
				       CASE n->>'type'
				            WHEN 'swap_approved'        THEN 'requester'
				            WHEN 'revert_approved'      THEN 'requester'
				            WHEN 'swap_approved_self'   THEN 'self'
				            WHEN 'revert_approved_self' THEN 'self'
				            WHEN 'swap_family_info'     THEN 'info' END AS role
				FROM jsonb_array_elements(p_notifications) AS n
				WHERE COALESCE(btrim(n->>'title'), '') <> ''
				  AND COALESCE(btrim(n->>'message'), '') <> ''
			)
			SELECT d.recipient, d.role,
			       array_agg(DISTINCT d.request_id) AS requests,
			       (array_agg(d.n ORDER BY d.request_id))[1] AS draft
			FROM drafts d
			JOIN public.profiles p ON p.id = d.recipient
			WHERE d.role IS NOT NULL
			  AND d.request_id = ANY (approved)
			  AND p.family_id = me.family_id
			  AND p.left_at IS NULL
			  AND p.user_id IS NOT NULL
			GROUP BY d.recipient, d.role
		LOOP
			IF cardinality(g.requests) = 1 THEN
				-- One request for this reader: the single notice, as S-25
				-- would have written it.
				INSERT INTO public.notifications (
					recipient_profile_id, type, title, message, params,
					swap_request_id, is_read, created_at)
				VALUES (
					g.recipient, g.draft->>'type', g.draft->>'title', g.draft->>'message',
					CASE WHEN jsonb_typeof(g.draft->'params') = 'object'
					     THEN g.draft->'params' ELSE NULL END,
					g.requests[1], false, timezone('utc', now()));
				CONTINUE;
			END IF;

			SELECT min(s.schedule_date), max(s.schedule_date),
			       -- F-07: the child is named only when every request is ONE lane.
			       CASE WHEN bool_and(s.child_id IS NOT NULL)
			                 AND count(DISTINCT s.child_id) = 1
			            THEN (SELECT c.first_name FROM public.children c
			                  WHERE c.id = min(s.child_id) AND c.family_id = me.family_id) END
			  INTO first_day, last_day, lane
			FROM public.swap_requests s
			WHERE s.id = ANY (g.requests);

			INSERT INTO public.notifications (
				recipient_profile_id, type, title, message, params, is_read, created_at)
			VALUES (
				g.recipient,
				CASE g.role WHEN 'requester' THEN 'swap_approved'
				            WHEN 'self'      THEN 'swap_approved_self'
				            ELSE 'swap_family_info' END,
				CASE g.role WHEN 'requester' THEN 'Pedidos aprovados'
				            WHEN 'self'      THEN 'Pedidos confirmados'
				            ELSE 'Calendário atualizado' END
					|| COALESCE(' · ' || lane, ''),
				CASE g.role
				     WHEN 'requester'
				     THEN who || ' aprovou ' || cardinality(g.requests)
				          || ' pedidos seus entre ' || to_char(first_day, 'DD/MM/YYYY')
				          || ' e ' || to_char(last_day, 'DD/MM/YYYY') || '.'
				          || COALESCE(' Mensagem: ' || note, '')
				     WHEN 'self'
				     THEN 'Você aprovou ' || cardinality(g.requests)
				          || ' pedidos entre ' || to_char(first_day, 'DD/MM/YYYY')
				          || ' e ' || to_char(last_day, 'DD/MM/YYYY') || '.'
				     ELSE who || ' aprovou ' || cardinality(g.requests)
				          || ' pedidos de troca entre ' || to_char(first_day, 'DD/MM/YYYY')
				          || ' e ' || to_char(last_day, 'DD/MM/YYYY') || '.' END,
				jsonb_strip_nulls(jsonb_build_object(
					'kind',  'batch',
					'from',  to_char(first_day, 'YYYY-MM-DD'),
					'to',    to_char(last_day, 'YYYY-MM-DD'),
					'count', cardinality(g.requests)::text,
					'name',  CASE WHEN g.role = 'self' THEN NULL ELSE NULLIF(btrim(me.full_name), '') END,
					'msg',   CASE WHEN g.role = 'requester' THEN note END,
					'child', lane)),
				false, timezone('utc', now()));
		END LOOP;
	END IF;

	RETURN jsonb_build_object(
		'approved', to_jsonb(approved),
		'skipped',  to_jsonb(skipped));
END;
$$;

ALTER FUNCTION public.approve_swap_requests(bigint[], text, jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.approve_swap_requests(bigint[], text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_swap_requests(bigint[], text, jsonb) TO authenticated, service_role;
