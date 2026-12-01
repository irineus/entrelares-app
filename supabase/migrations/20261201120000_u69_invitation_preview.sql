-- U-69 — the invitation opens on a warm page, not a form.
--
-- `invitation_preview(p_token)` is what the invitee's first screen reads BEFORE
-- any field: who invited, the family, the child's first name, the name the
-- founder gave the invitee's own seat, and the next 14 days of the plan in the
-- family's colours. It is anonymous by design (the reader has no session yet)
-- and the token is the capability, like `get_invite_info`.
--
-- Decisions locked with the owner (30/11 and 01/12/2026):
--   · names are shown — the caregivers' and the child's first names; tone of
--     calm and familiarity, the reader is often the other parent;
--   · only a CAREGIVER invitation for a pending member (F-56/F-108) gets a
--     preview: a viewer's (F-50) and a legacy one (no placeholder) answer
--     nothing and keep today's screen;
--   · a per-child family (F-07) gets one strip per child;
--   · the privacy policy states it as disclosure, not a material change.
--
-- What it never returns: an e-mail, a full name (first names only — less to a
-- forwarded link), an observação, an aviso, a relato, a swap message, a note,
-- anything of the past. A day is (date, lane, profile id) and nothing else.
--
-- F-112: the first read stamps `opened_at` through `note_invitation_opened`,
-- exactly like the two token-keyed reads it sits beside — so the function is
-- VOLATILE, and the measurement and the "opened" nudge keep working.
--
-- A dead token (unknown, accepted, revoked, expired) answers NULL, the same
-- for all four, as `get_invite_info` does: no enumeration oracle.

CREATE OR REPLACE FUNCTION public.first_word(p_text text)
RETURNS text
LANGUAGE sql IMMUTABLE
SET search_path TO 'public'
AS $$
	SELECT NULLIF(split_part(btrim(coalesce(p_text, '')), ' ', 1), '');
$$;

ALTER FUNCTION public.first_word(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.first_word(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.first_word(text) TO service_role;

COMMENT ON FUNCTION public.first_word(text) IS
	'U-69: the first word of a typed name — what invitation_preview shows of a caregiver, so a forwarded link carries no surname.';


CREATE OR REPLACE FUNCTION public.invitation_preview(p_token uuid)
RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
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
	-- F-112: the stamp first, as in get_invite_info; it never raises.
	PERFORM public.note_invitation_opened(p_token);

	SELECT * INTO inv
	  FROM public.family_invitations i
	 WHERE i.token = p_token
	   AND i.accepted_at IS NULL
	   AND i.revoked_at  IS NULL
	   AND i.expires_at  > timezone('utc', now());
	IF inv.id IS NULL OR inv.member_type <> 'full' OR inv.profile_id IS NULL THEN
		RETURN NULL;
	END IF;

	-- The seat must still be waiting for this invitee: pending (no account) and
	-- not departed. Anything else is not a preview of a place to take.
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

	-- The caregivers the strip can paint: live, full members (pending included —
	-- they hold a seat and a colour, F-56). First word of the name, colour slot.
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

	-- The next 14 days of the CURRENT mode's lanes (F-07): the family lane in a
	-- single plan, one lane per child in a per-child plan. The day's carer is
	-- the effective one (real after a swap, else planned) — who has the child.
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

ALTER FUNCTION public.invitation_preview(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.invitation_preview(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.invitation_preview(uuid) TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.invitation_preview(uuid) IS
	'U-69: what a caregiver invitation for a pending member shows before sign-up — first names (inviter, invitee seat, caregivers, children), the family name, role, expiry and the next 14 days of the current mode''s lanes as (date, child_id, effective profile_id). NULL for a dead token, a viewer or legacy invitation, or a seat already taken. Stamps F-112''s opened_at first, so VOLATILE.';
