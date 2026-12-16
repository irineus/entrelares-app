/// F-137 — a SOLO family: exactly one caregiver with a live account. The
/// others are a name only, invited, departed or a Visualizador, so nobody can
/// answer a swap request and nobody is protected by one.
///
/// Client mirror of `active_member_count(family) = 1`, the predicate
/// `enforce_day_protection` reads at write time. Derived, never a setting: a
/// second caregiver joining ends it, with nothing to switch off.
library;

import 'calendar_rules.dart';

/// One caregiver with an account, and only one. An empty list is "not loaded
/// yet", which is not solo.
bool isSoloFamily(Iterable<MemberView> members) =>
    members.where((m) => m.isActiveMember && !m.isViewer).length == 1;

/// What a solo caregiver's answer to "who has this day?" writes.
///
/// Owner, 16/12/2026: the answer REWRITES THE PLAN by default, and
/// [markSwapped] keeps the plan and marks the day as swapped instead, for the
/// caregiver's own control. The mark only means something on a day already
/// planned for someone else ([canMarkSoloSwap]); anywhere else it is ignored.
({int scheduledParentId, int? actualParentId}) soloDayAssignment({
  required int? storedScheduledParentId,
  required int carerId,
  required bool markSwapped,
}) =>
    markSwapped &&
            canMarkSoloSwap(
                storedScheduledParentId: storedScheduledParentId,
                carerId: carerId)
        ? (scheduledParentId: storedScheduledParentId!, actualParentId: carerId)
        : (scheduledParentId: carerId, actualParentId: null);

/// The day was planned for someone other than [carerId], so there is a plan
/// for the mark to preserve.
bool canMarkSoloSwap({
  required int? storedScheduledParentId,
  required int? carerId,
}) =>
    storedScheduledParentId != null &&
    storedScheduledParentId != 0 &&
    carerId != null &&
    carerId != 0 &&
    carerId != storedScheduledParentId;
