-- T-119 — the weekly bulletin measures ACTIVATION.
--
-- WHY. The T-99 bulletin (and its T-101 real-cohort block) counted families,
-- invitations, planning within 7 days and sales — not the steps the open
-- decisions depend on: F-111's reading on 21/12/2026 (does the other caregiver
-- join within 7 days in ≥ 30 % of new families?) and the F-121 / F-123 / F-126
-- calls. Every one of them was going to be a hand-written SELECT in production.
--
-- WHAT. `admin_weekly_sales_bulletin_cohort` gains, per acquisition source and
-- for the test cohort (owner, 10/12/2026):
--
--   · founder_email / founder_email_confirmed — families whose founder signed
--     up with an e-mail and a password (GoTrue provider `email`; a Google
--     sign-up is confirmed by construction and stays out), and how many of
--     those founders have the address confirmed TODAY;
--   · families_7d_done / invitee_joined_7d_done — the families whose first 7
--     days are OVER, and among them the ones whose invitee joined inside those
--     7 days. F-108's `invitee_joined_7d` counts families created yesterday in
--     a denominator nobody had, so a rate read from it was diluted; this pair
--     is F-111's rate as it stands;
--   · two_caregivers / push_both / caregivers / caregivers_with_push — a
--     PICTURE of today (the push prune deletes the history, T-109): families
--     with ≥ 2 live caregivers with an account, and how many of those have a
--     live push target at ≥ 2 of them; and the live caregivers with an
--     account, and how many have one. Viewers (F-50) stay out of both;
--   · swap_asked + first_swap_by_hand / first_swap_auto / first_swap_cancelled
--     / first_swap_open — families that ever opened a swap request, and how
--     the FIRST of them ended: answered by a person, approved by the deadline
--     (resolved_by = 'system', F-24), cancelled by the requester, still open.
--     Since ever, not a window (owner): a family that takes weeks to ask is
--     exactly the one a window would hide;
--   · families_14d_done / active_week2, families_28d_done / active_week4 — the
--     families whose second (fourth) week after creation is OVER, and among
--     them the ones where any member used the app in that week (T-78's
--     member_activity_days, São Paulo days d0+7…d0+13 and d0+21…d0+27).
--
-- Counts only — no family id, name, e-mail or campaign token (T-99's closed
-- key list and free-text marker hold it, in the gate). The new keys are
-- additive across sources, so the e-mail sums them into a "total" line itself.
--
-- INSTRUMENTS. member_activity_days starts 23/09/2026 and the real cohort on
-- acquisition.real_cohort_start (05/10/2026), so the real cohort has every
-- instrument from its first family on; the test cohort's older families read
-- 0 for activity because the instrument did not exist (L-25).

-- The activation keys in ONE place, so the per-source block and the test
-- cohort cannot drift apart (a key added to one and not the other would pass
-- the gate's closed list and print a hole in the e-mail).
CREATE OR REPLACE FUNCTION public.bulletin_activation_stats(
	p_founder_email bigint, p_founder_email_confirmed bigint,
	p_families_7d_done bigint, p_invitee_joined_7d_done bigint,
	p_two_caregivers bigint, p_push_both bigint,
	p_caregivers bigint, p_caregivers_with_push bigint,
	p_swap_asked bigint, p_first_swap_by_hand bigint, p_first_swap_auto bigint,
	p_first_swap_cancelled bigint, p_first_swap_open bigint,
	p_families_14d_done bigint, p_active_week2 bigint,
	p_families_28d_done bigint, p_active_week4 bigint)
RETURNS jsonb
LANGUAGE sql IMMUTABLE
SET search_path TO 'public'
AS $$
	SELECT jsonb_build_object(
		'founder_email',           p_founder_email,
		'founder_email_confirmed', p_founder_email_confirmed,
		'families_7d_done',        p_families_7d_done,
		'invitee_joined_7d_done',  p_invitee_joined_7d_done,
		'two_caregivers',          p_two_caregivers,
		'push_both',               p_push_both,
		'caregivers',              p_caregivers,
		'caregivers_with_push',    p_caregivers_with_push,
		'swap_asked',              p_swap_asked,
		'first_swap_by_hand',      p_first_swap_by_hand,
		'first_swap_auto',         p_first_swap_auto,
		'first_swap_cancelled',    p_first_swap_cancelled,
		'first_swap_open',         p_first_swap_open,
		'families_14d_done',       p_families_14d_done,
		'active_week2',            p_active_week2,
		'families_28d_done',       p_families_28d_done,
		'active_week4',            p_active_week4);
$$;

ALTER FUNCTION public.bulletin_activation_stats(bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.bulletin_activation_stats(bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.bulletin_activation_stats(bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint) TO service_role;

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
	today  date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
	result jsonb;
BEGIN
	WITH
	base AS (
		SELECT f.*,
		       (f.created_at AT TIME ZONE 'America/Sao_Paulo')::date AS d0
		  FROM public.families f
	),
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
		         WHERE r.referrer_family_id = f.id) AS referred,
		       -- T-119: the founder is the family's first profile (handle_new_user
		       -- writes the family and then the founder's row). A founder who left
		       -- GoTrue (user_id NULL, S-11) has no address to read and drops out.
		       fu.provider = 'email' AS founder_email,
		       fu.provider = 'email' AND fu.email_confirmed_at IS NOT NULL AS founder_confirmed,
		       -- windows that are OVER (São Paulo days for the weeks)
		       f.created_at + interval '7 days' <= now() AS done_7d,
		       f.d0 + 14 <= today AS done_14d,
		       f.d0 + 28 <= today AS done_28d,
		       EXISTS (SELECT 1 FROM public.member_activity_days a
		                 JOIN public.profiles p ON p.id = a.profile_id
		                WHERE p.family_id = f.id
		                  AND a.day >= f.d0 + 7 AND a.day < f.d0 + 14) AS active_w2,
		       EXISTS (SELECT 1 FROM public.member_activity_days a
		                 JOIN public.profiles p ON p.id = a.profile_id
		                WHERE p.family_id = f.id
		                  AND a.day >= f.d0 + 21 AND a.day < f.d0 + 28) AS active_w4,
		       cg.caregivers,
		       cg.with_push,
		       fs.status AS first_status,
		       fs.resolved_by AS first_resolved_by
		  FROM base f
		  LEFT JOIN LATERAL (
			SELECT u.email_confirmed_at,
			       coalesce(u.raw_app_meta_data ->> 'provider', 'email') AS provider
			  FROM public.profiles p
			  JOIN auth.users u ON u.id = p.user_id
			 WHERE p.id = (SELECT min(p0.id) FROM public.profiles p0 WHERE p0.family_id = f.id)
		  ) fu ON true
		  LEFT JOIN LATERAL (
			SELECT count(*) AS caregivers,
			       count(*) FILTER (WHERE EXISTS (
			           SELECT 1 FROM public.push_subscriptions ps
			            WHERE ps.profile_id = p.id)) AS with_push
			  FROM public.profiles p
			 WHERE p.family_id = f.id
			   AND p.user_id IS NOT NULL
			   AND p.left_at IS NULL
			   AND p.membership_type = 'full'
		  ) cg ON true
		  LEFT JOIN LATERAL (
			SELECT sr.status, sr.resolved_by
			  FROM public.swap_requests sr
			 WHERE sr.family_id = f.id
			 ORDER BY sr.created_at, sr.id
			 LIMIT 1
		  ) fs ON true
	),
	-- How the family's first swap request ended. Open and cancelled first; then
	-- the deadline (resolved_by 'system', F-24 — kept on a later revert); any
	-- other outcome was a person's answer (F-52's answered aviso included).
	fam2 AS (
		SELECT fam.*,
		       CASE
		         WHEN first_status IS NULL THEN NULL
		         WHEN first_status IN ('pending', 'revert_pending') THEN 'open'
		         WHEN first_status IN ('cancelled', 'revert_cancelled') THEN 'cancelled'
		         WHEN first_resolved_by = 'system' THEN 'auto'
		         ELSE 'by_hand'
		       END AS first_swap
		  FROM fam
	),
	src(source) AS (
		VALUES ('google_app'), ('google_search'), ('meta'), ('referral'), ('organic'), ('unknown')
	)
	SELECT jsonb_build_object(
		'start', start,
		'by_source', (
			SELECT jsonb_object_agg(t.source, t.stats)
			  FROM (
				SELECT s.source,
				       jsonb_build_object(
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
					'referred_others',      coalesce(sum(f.referred), 0))
				       || public.bulletin_activation_stats(
					count(f.id) FILTER (WHERE f.founder_email),
					count(f.id) FILTER (WHERE f.founder_confirmed),
					count(f.id) FILTER (WHERE f.done_7d),
					count(f.id) FILTER (WHERE f.done_7d AND f.joined_7d),
					count(f.id) FILTER (WHERE f.caregivers >= 2),
					count(f.id) FILTER (WHERE f.caregivers >= 2 AND f.with_push >= 2),
					coalesce(sum(f.caregivers), 0)::bigint,
					coalesce(sum(f.with_push), 0)::bigint,
					count(f.id) FILTER (WHERE f.first_swap IS NOT NULL),
					count(f.id) FILTER (WHERE f.first_swap = 'by_hand'),
					count(f.id) FILTER (WHERE f.first_swap = 'auto'),
					count(f.id) FILTER (WHERE f.first_swap = 'cancelled'),
					count(f.id) FILTER (WHERE f.first_swap = 'open'),
					count(f.id) FILTER (WHERE f.done_14d),
					count(f.id) FILTER (WHERE f.done_14d AND f.active_w2),
					count(f.id) FILTER (WHERE f.done_28d),
					count(f.id) FILTER (WHERE f.done_28d AND f.active_w4)) AS stats
				  FROM src s
				  LEFT JOIN fam2 f ON f.source = s.source AND f.is_real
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
			       || public.bulletin_activation_stats(
				count(*) FILTER (WHERE founder_email),
				count(*) FILTER (WHERE founder_confirmed),
				count(*) FILTER (WHERE done_7d),
				count(*) FILTER (WHERE done_7d AND joined_7d),
				count(*) FILTER (WHERE caregivers >= 2),
				count(*) FILTER (WHERE caregivers >= 2 AND with_push >= 2),
				coalesce(sum(caregivers), 0)::bigint,
				coalesce(sum(with_push), 0)::bigint,
				count(*) FILTER (WHERE first_swap IS NOT NULL),
				count(*) FILTER (WHERE first_swap = 'by_hand'),
				count(*) FILTER (WHERE first_swap = 'auto'),
				count(*) FILTER (WHERE first_swap = 'cancelled'),
				count(*) FILTER (WHERE first_swap = 'open'),
				count(*) FILTER (WHERE done_14d),
				count(*) FILTER (WHERE done_14d AND active_w2),
				count(*) FILTER (WHERE done_28d),
				count(*) FILTER (WHERE done_28d AND active_w4))
			  FROM fam2 WHERE NOT is_real)
	) INTO result;

	RETURN result;
END;
$$;

COMMENT ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) IS
	'T-101: the bulletin''s real-cohort block — per acquisition source, cumulative since acquisition.real_cohort_start (São Paulo), plus the test cohort apart. F-108: pending_no_invite_7d / invited_7d / invitee_joined_7d read the family''s first 7 days. F-112: invitations_opened_7d (from 30/11/2026). F-113: invitee_reminded_7d / invitations_declined_7d (from 03/12/2026). T-119: activation — founder e-mail confirmed, the 7/14/28-day windows over with their numerators (invitee joined, active in week 2 / week 4, member_activity_days), push at ≥ 2 caregivers and per caregiver (a picture of today), and how the first swap request ended (by hand / auto-approved / cancelled / open). Counts only, no campaign token. Service role only.';

ALTER FUNCTION public.admin_weekly_sales_bulletin_cohort(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_weekly_sales_bulletin_cohort(date) TO service_role;
