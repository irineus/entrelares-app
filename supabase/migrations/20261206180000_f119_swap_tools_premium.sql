-- =============================================================================
-- F-119 — the F-114 conveniences become Premium (owner, 06/12/2026)
--
-- The "como fica se aprovar" preview (F-115), the WhatsApp summary (F-117)
-- and "Aprovar os N pedidos" (F-118) make answering easier, but the swap
-- workflow itself — asking, seeing, approving or refusing one by one — stays
-- free. Owner's decisions: ONE operator key for the three, ONE gate token per
-- feature for the funnel and for F-102's ask.
--
--   1. `swap_tools.premium_only` (T-84/T-80 shape, default true). The app
--      reads it for the three doors (a free family sees them with the Premium
--      mark and lands on /family/plan); the server reads it only where there
--      is a write to refuse — the batch approval below. The preview and the
--      summary are composed on the device from rows the family already reads,
--      so their gate is the app's, as for the PDF and the .ics export (F-08).
--   2. `approve_swap_requests` — the F-118 body copied VERBATIM, plus the
--      refusal of a family without Premium while the key is on (a trial
--      counts: `is_premium`). `approve_swap_request` is not touched.
--   3. Three F-79/F-102 gate tokens — `swap-preview`, `swap-summary`,
--      `swap-approve-all` — in `request_premium_from_admin` (the F-08 body
--      copied VERBATIM with the tokens and their PT-BR labels added,
--      byte-identical to the catalog's `notifRender.premiumGate.*` and to
--      push.ts; `premium_gate_mirror_test` pins the three sides).
-- =============================================================================


-- ── 1. The key ───────────────────────────────────────────────────────────────

INSERT INTO public.app_settings
	(key, value, value_type, category, description, is_public, unit, impact, min_value, max_value, help)
VALUES
	('swap_tools.premium_only', 'true', 'bool', 'swaps',
	 'Só o Premium usa as facilidades dos pedidos de troca: a prévia, o resumo e aprovar vários de uma vez.',
	 true, 'flag', 'sensitive', NULL, NULL,
	 jsonb_build_object(
		'controls', 'Se a prévia "como fica se aprovar", o resumo dos pedidos pendentes e o "Aprovar os N pedidos" são só da família Premium.',
		'shown_at', jsonb_build_array('app'),
		'if_increased', 'Ligado (padrão): os três aparecem para a família gratuita com a marca Premium e levam à página do plano; o servidor recusa aprovar vários de uma vez.',
		'if_decreased', 'Desligado: toda família usa os três.',
		'takes_effect', 'App na próxima abertura; a recusa do servidor, na hora.',
		'caveats', 'Pedir, ver e responder um pedido por vez continua gratuito com a chave ligada. A prévia e o resumo são montados no aparelho com dados que a família já lê: a trava deles é só do app, como a do PDF.'))
ON CONFLICT (key) DO NOTHING;


-- ── 2. The batch approval, Premium ───────────────────────────────────────────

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

	-- F-119: approving several at once is Premium while the key is on. The
	-- single approval (`approve_swap_request`) is untouched — every family
	-- still answers every request, one by one.
	IF public.setting_bool('swap_tools.premium_only', true)
	   AND NOT public.is_premium(me.family_id) THEN
		RAISE EXCEPTION 'Aprovar vários pedidos de uma vez é um recurso Premium. Os pedidos continuam podendo ser aprovados um a um.'
			USING ERRCODE = 'check_violation';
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


-- ── 3. The gate tokens ───────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.request_premium_from_admin(p_gate text DEFAULT NULL)
RETURNS int
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	me      public.profiles%ROWTYPE;
	today   date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
	v_gate  text;
	v_label text;
	v_name  text;
	told    int;
BEGIN
	SELECT * INTO me
	  FROM public.profiles
	 WHERE user_id = auth.uid()
	   AND left_at IS NULL;
	IF me.id IS NULL THEN
		RAISE EXCEPTION 'Sua conta não pode pedir o Premium.'
			USING ERRCODE = 'insufficient_privilege';
	END IF;

	IF me.is_admin THEN
		RAISE EXCEPTION 'Você é administrador da família: a assinatura é feita por você, na página do plano.'
			USING ERRCODE = 'check_violation';
	END IF;

	IF public.is_premium(me.family_id) THEN
		RAISE EXCEPTION 'A família já tem o Premium.'
			USING ERRCODE = 'check_violation';
	END IF;

	-- One per requester per São Paulo day.
	IF EXISTS (
		SELECT 1 FROM public.premium_requests r
		 WHERE r.requester_profile_id = me.id
		   AND (r.created_at AT TIME ZONE 'America/Sao_Paulo')::date = today
	) THEN
		RAISE EXCEPTION 'Você já pediu o Premium hoje. Dá para pedir de novo amanhã.'
			USING ERRCODE = 'check_violation';
	END IF;

	-- The F-79 gate tokens; anything else is the generic ask.
	v_gate := CASE WHEN p_gate IN ('chat', 'chat-export', 'agenda', 'expenses', 'pdf', 'calendar-export',
	                                 'swap-preview', 'swap-summary', 'swap-approve-all')
	               THEN p_gate ELSE 'premium' END;
	-- PT-BR label of what the gate guards — byte-identical to the catalog's
	-- `notifRender.premiumGate.*`.
	v_label := CASE v_gate
		WHEN 'chat'        THEN 'escrever na Conversa'
		WHEN 'chat-export' THEN 'exportar a Conversa em PDF'
		WHEN 'agenda'      THEN 'a agenda da criança'
		WHEN 'expenses'    THEN 'as despesas'
		WHEN 'pdf'         THEN 'o relatório em PDF'
		WHEN 'calendar-export' THEN 'exportar para outro calendário'
		WHEN 'swap-preview' THEN 'ver a prévia dos pedidos de troca'
		WHEN 'swap-summary' THEN 'enviar o resumo dos pedidos de troca'
		WHEN 'swap-approve-all' THEN 'aprovar vários pedidos de uma vez'
		ELSE                    'a família'
	END;
	v_name := coalesce(nullif(btrim(me.full_name), ''), 'Um membro da família');

	INSERT INTO public.premium_requests (family_id, requester_profile_id, gate)
	VALUES (me.family_id, me.id, v_gate);

	INSERT INTO public.notifications (recipient_profile_id, type, title, message, params)
	SELECT p.id, 'premium_request',
	       'Pedido de Premium',
	       v_name || ' quer o Premium para ' || v_label || '.',
	       jsonb_build_object('kind', 'ask', 'name', v_name, 'gate', v_gate)
	  FROM public.profiles p
	 WHERE p.family_id = me.family_id
	   AND p.is_admin
	   AND p.left_at IS NULL
	   AND p.user_id IS NOT NULL
	   AND p.id <> me.id;
	GET DIAGNOSTICS told = ROW_COUNT;

	RETURN told;
END;
$$;

ALTER FUNCTION public.request_premium_from_admin(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.request_premium_from_admin(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_premium_from_admin(text) TO authenticated, service_role;

COMMENT ON FUNCTION public.request_premium_from_admin(text) IS
	'F-102 (+ F-08 calendar-export, F-119 swap-preview/swap-summary/swap-approve-all tokens): a non-admin member tells the family''s admins they want Premium (push + in-app, type premium_request, params kind/name/gate). Refuses an admin, a Premium family and a second ask on the same São Paulo day. Who may pay does not change.';
