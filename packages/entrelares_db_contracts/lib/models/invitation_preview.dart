/// U-69 — what `invitation_preview(p_token)` tells an ANONYMOUS visitor before
/// the sign-up form: the warm page the invitee reads first.
///
/// Only a caregiver invitation for a pending member (F-56/F-108) answers; a
/// viewer's (F-50), a legacy one and every dead token answer NULL, the same
/// for all of them. Names are FIRST words only — a forwarded link carries no
/// surname — and a day is (date, lane, effective carer), nothing typed.
class InvitationPreview {
  final String familyName;

  /// First name of who sent the invitation.
  final String inviterName;

  /// The pending member this invitation is for — the invitee's own seat.
  final int inviteeId;

  /// First word of the name the founder gave the seat.
  final String inviteeName;

  /// Raw role; `RoleCatalog` translates the built-ins.
  final String roleName;

  final DateTime expiresAt;

  /// F-07: `single` (one family lane) or `per_child` (one lane per child).
  final String scheduleMode;

  /// The family's today (America/Sao_Paulo), the first day of [days].
  final DateTime today;
  final int horizonDays;

  final List<PreviewChild> children;
  final List<PreviewMember> members;
  final List<PreviewDay> days;

  bool get perChild => scheduleMode == 'per_child';

  const InvitationPreview({
    required this.familyName,
    required this.inviterName,
    required this.inviteeId,
    required this.inviteeName,
    required this.roleName,
    required this.expiresAt,
    required this.scheduleMode,
    required this.today,
    required this.horizonDays,
    required this.children,
    required this.members,
    required this.days,
  });

  factory InvitationPreview.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> list(String key) => [
          for (final e in (json[key] as List?) ?? const [])
            Map<String, dynamic>.from(e as Map)
        ];
    return InvitationPreview(
      familyName: (json['family_name'] as String?) ?? '',
      inviterName: (json['inviter_name'] as String?) ?? '',
      inviteeId: (json['invitee_id'] as num).toInt(),
      inviteeName: (json['invitee_name'] as String?) ?? '',
      roleName: (json['role_name'] as String?) ?? '',
      expiresAt: DateTime.parse(json['expires_at'] as String),
      scheduleMode: (json['schedule_mode'] as String?) ?? 'single',
      today: DateTime.parse(json['today'] as String),
      horizonDays: (json['horizon_days'] as num?)?.toInt() ?? 14,
      children: list('children').map(PreviewChild.fromJson).toList(),
      members: list('members').map(PreviewMember.fromJson).toList(),
      days: list('days').map(PreviewDay.fromJson).toList(),
    );
  }
}

class PreviewChild {
  final int id;
  final String firstName;

  const PreviewChild({required this.id, required this.firstName});

  factory PreviewChild.fromJson(Map<String, dynamic> json) => PreviewChild(
        id: (json['id'] as num).toInt(),
        firstName: (json['first_name'] as String?) ?? '',
      );
}

/// A live caregiver the strip can paint (pending included — F-56).
class PreviewMember {
  final int id;
  final String firstName;
  final int? colorSlot;

  const PreviewMember({required this.id, required this.firstName, this.colorSlot});

  factory PreviewMember.fromJson(Map<String, dynamic> json) => PreviewMember(
        id: (json['id'] as num).toInt(),
        firstName: (json['first_name'] as String?) ?? '',
        colorSlot: (json['color_slot'] as num?)?.toInt(),
      );
}

/// One planned day: the lane ([childId], null in a single plan) and the
/// EFFECTIVE carer (real after a swap, else planned).
class PreviewDay {
  final DateTime date;
  final int? childId;
  final int profileId;

  const PreviewDay({required this.date, this.childId, required this.profileId});

  factory PreviewDay.fromJson(Map<String, dynamic> json) => PreviewDay(
        date: DateTime.parse(json['date'] as String),
        childId: (json['child_id'] as num?)?.toInt(),
        profileId: (json['profile_id'] as num).toInt(),
      );
}
