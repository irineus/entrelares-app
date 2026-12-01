import 'child_rules.dart';
import 'localization/k_app.dart';

/// U-69 — the warm page an invitee reads BEFORE the sign-up form.
///
/// The reader is often the other parent, who did not choose the app and may
/// be in conflict with the one who did. The owner's decisions (30/11/2026):
/// show NAMES — the founder's, the child's, the invitee's own seat — and keep a
/// tone of calm; familiarity is what helps someone accept what the other did.
/// Only a caregiver invitation for a pending member gets the page (01/12/2026):
/// the server (`invitation_preview`) answers nothing for the rest, and the
/// screen falls back to today's form.
///
/// Everything here is pure: the screen hands in what the RPC returned, in the
/// core's own small shapes, and gets back which sentence to say and which
/// days to paint. No sentence states a number an operator can change (U-57):
/// the window is the RPC's constant, said as words, not a digit.
abstract final class InvitePreviewRules {
  /// The three things that change for the invitee, in reading order. Each is
  /// a claim about the app's CODE (S-15): the plan is visible to every member;
  /// a swap is a request the other side answers (S-25), recorded for both; the
  /// Histórico is written by trigger only and nobody edits it.
  static const changeKeys = [
    KApp.invitePreviewChangeSees,
    KApp.invitePreviewChangeSwap,
    KApp.invitePreviewChangeRecord,
  ];

  /// The greeting's lead: who prepared WHOSE calendar. One child is named;
  /// two or more are joined ("Lia e Theo"); none keeps the family's word.
  static ({String key, List<String> args}) lead({
    required String inviterName,
    required List<String> childNames,
    required String and,
  }) {
    final inviter = inviterName.trim();
    final children = ChildRules.joinNames(childNames, and: and);
    if (children == null) {
      return (key: KApp.invitePreviewLeadFamily, args: [inviter]);
    }
    return (key: KApp.invitePreviewLeadChild, args: [inviter, children]);
  }

  /// "Oi, Bruno." — or just "Oi." when the founder left the seat unnamed.
  static ({String key, List<String> args}) greeting(String inviteeName) {
    final name = inviteeName.trim();
    return name.isEmpty
        ? (key: KApp.invitePreviewHelloAnon, args: const [])
        : (key: KApp.invitePreviewHello, args: [name]);
  }

  /// The strips to paint: one per lane of the CURRENT mode (F-07) — the family
  /// lane in a single plan, one per child in a per-child plan, in the
  /// children's order. Each strip covers [horizonDays] consecutive days from
  /// [today]; a day nobody planned carries a null carer (the strip paints it
  /// grey with "?"). A lane with no planned day in the window is left out, and
  /// a plan with none at all gives no strip — the page then says nothing about
  /// a calendar rather than show an empty one.
  static List<PreviewStrip> strips({
    required DateTime today,
    required int horizonDays,
    required bool perChild,
    required List<PreviewChildIn> children,
    required List<PreviewDayIn> days,
  }) {
    final start = DateTime.utc(today.year, today.month, today.day);
    List<int?> lane(int? childId) {
      final byDate = <int, int>{};
      for (final d in days) {
        if (d.childId != childId) continue;
        final at = DateTime.utc(d.date.year, d.date.month, d.date.day);
        final index = at.difference(start).inDays;
        if (index >= 0 && index < horizonDays) byDate[index] = d.profileId;
      }
      return [for (var i = 0; i < horizonDays; i++) byDate[i]];
    }

    final strips = <PreviewStrip>[];
    if (perChild) {
      for (final c in children) {
        final carers = lane(c.id);
        if (carers.any((p) => p != null)) {
          strips.add(PreviewStrip(childName: c.firstName, start: start, carers: carers));
        }
      }
    } else {
      final carers = lane(null);
      if (carers.any((p) => p != null)) {
        strips.add(PreviewStrip(childName: null, start: start, carers: carers));
      }
    }
    return strips;
  }

  /// Whether any painted day is the invitee's own — then the page says "the
  /// days of {name} are yours", which is the calendar's strongest argument:
  /// it already includes them.
  static bool hasOwnDays(List<PreviewStrip> strips, int inviteeId) =>
      strips.any((s) => s.carers.contains(inviteeId));

  /// `channel` prop of the two events (T-78: a closed token, never a name).
  static String channelProp({required bool isWeb}) => isWeb ? 'web' : 'android';
}

/// A child as the preview knows it: id and first name.
class PreviewChildIn {
  final int id;
  final String firstName;
  const PreviewChildIn(this.id, this.firstName);
}

/// One planned day as the preview knows it: the lane and the effective carer.
class PreviewDayIn {
  final DateTime date;
  final int? childId;
  final int profileId;
  const PreviewDayIn(this.date, this.childId, this.profileId);
}

/// A row of consecutive days to paint. [carers] has one entry per day from
/// [start]; null is a day nobody planned. [childName] heads a per-child strip.
class PreviewStrip {
  final String? childName;
  final DateTime start;
  final List<int?> carers;
  const PreviewStrip({required this.childName, required this.start, required this.carers});
}
