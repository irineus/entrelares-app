-- U-69 (PR 3) — the invitation e-mail speaks with the preview's voice.
--
-- Owner, 01/12/2026: the e-mail is the other parent's FIRST contact, so it
-- carries the same names and the same next days as the warm page — the child
-- in the subject, a small calendar in the body. The e-mail is built by
-- `send-swap-email` with the service role, at the moment the invitation is
-- created, and must NOT count as "the invitee opened it": F-112's `opened_at`
-- is the invitee's first read, never our own send.
--
-- So the body of `invitation_preview` (20261201120000) is split in two:
--   · `invitation_preview_data(p_invitation_id)` — the same answer, keyed by
--     the invitation's id, with no stamp; service role only;
--   · `invitation_preview(p_token)` — unchanged for the app: the F-112 stamp
--     first, then the token resolved to its id, then the same data.
-- One body, two doors: the e-mail and the screen can never show different
-- things for the same invitation.

CREATE OR REPLACE FUNCTION public.invitation_preview_data(p_invitation_id bigint)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	inv       public.family_invitations%ROWTYPE;
	seat      public.profiles%ROWTYPE;
	fam       public.families%ROWTYPE;
	today     date := (timezone('America/Sao_Paulo', now()))::date;
	horizon   constant int := 14;
	v_inviter text;
	v_role    text;
	v_children jsonb;
	v_members  jsonb;
	v_days     jsonb;
BEGIN
	SELECT * INTO inv
	  FROM public.family_invitations i
	 WHERE i.id = p_invitation_id
	   AND i.accepted_at IS NULL
	   AND i.revoked_at  IS NULL
	   AND i.expires_at  > timezone('utc', now());
	IF inv.id IS NULL OR inv.member_type <> 'full' OR inv.profile_id IS NULL THEN
		RETURN NULL;
	END IF;

	SELECT * INTO seat FROM public.profiles p
	 WHERE p.id = inv.profile_id
	   AND p.family_id = inv.family_id
	   AND p.user_id IS NULL
	   AND p.left_at IS NULL;
	IF seat.id IS NULL THEN
		RETURN NULL;
	END IF;

	SELECT * INTO fam FROM public.families f WHERE f.id = inv.family_id;
	SELECT public.first_word(p.full_name) INTO v_inviter
	  FROM public.profiles p WHERE p.id = inv.invited_by;
	SELECT r.role INTO v_role FROM public.roles r WHERE r.id = inv.role_id;

	SELECT coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'first_name', c.first_name)
	                          ORDER BY c.sort_order, c.id), '[]'::jsonb)
	  INTO v_children
	  FROM public.children c WHERE c.family_id = fam.id;

	SELECT coalesce(jsonb_agg(jsonb_build_object(
	           'id', p.id,
	           'first_name', public.first_word(p.full_name),
	           'color_slot', p.color_slot)
	         ORDER BY p.id), '[]'::jsonb)
	  INTO v_members
	  FROM public.profiles p
	 WHERE p.family_id = fam.id
	   AND p.left_at IS NULL
	   AND p.membership_type = 'full';

	SELECT coalesce(jsonb_agg(jsonb_build_object(
	           'date', cs.schedule_date,
	           'child_id', cs.child_id,
	           'profile_id', coalesce(cs.actual_parent_id, cs.scheduled_parent_id))
	         ORDER BY cs.child_id NULLS FIRST, cs.schedule_date), '[]'::jsonb)
	  INTO v_days
	  FROM public.care_schedules cs
	 WHERE cs.family_id = fam.id
	   AND cs.schedule_date >= today
	   AND cs.schedule_date <  today + horizon
	   AND CASE WHEN fam.schedule_mode = 'per_child'
	            THEN cs.child_id IS NOT NULL
	            ELSE cs.child_id IS NULL END;

	RETURN jsonb_build_object(
		'family_name',   fam.name,
		'inviter_name',  v_inviter,
		'invitee_id',    seat.id,
		'invitee_name',  public.first_word(seat.full_name),
		'role_name',     v_role,
		'expires_at',    inv.expires_at,
		'schedule_mode', fam.schedule_mode,
		'today',         today,
		'horizon_days',  horizon,
		'children',      v_children,
		'members',       v_members,
		'days',          v_days);
END;
$$;

ALTER FUNCTION public.invitation_preview_data(bigint) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.invitation_preview_data(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.invitation_preview_data(bigint) TO service_role;

COMMENT ON FUNCTION public.invitation_preview_data(bigint) IS
	'U-69: the body of invitation_preview, keyed by the invitation id and WITHOUT the F-112 opened_at stamp — what send-swap-email reads to build the invitation e-mail (our own send is never "the invitee opened it"). Service role only.';


-- The app's door: the stamp, the token resolved to its id, the same data.
CREATE OR REPLACE FUNCTION public.invitation_preview(p_token uuid)
RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
	inv_id bigint;
BEGIN
	PERFORM public.note_invitation_opened(p_token);
	SELECT i.id INTO inv_id FROM public.family_invitations i WHERE i.token = p_token;
	IF inv_id IS NULL THEN
		RETURN NULL;
	END IF;
	RETURN public.invitation_preview_data(inv_id);
END;
$$;

COMMENT ON FUNCTION public.invitation_preview(uuid) IS
	'U-69: what a caregiver invitation for a pending member shows before sign-up — first names (inviter, invitee seat, caregivers, children), the family name, role, expiry and the next 14 days of the current mode''s lanes as (date, child_id, effective profile_id). NULL for a dead token, a viewer or legacy invitation, or a seat already taken. Stamps F-112''s opened_at first, so VOLATILE. Body: invitation_preview_data (shared with the invitation e-mail).';
