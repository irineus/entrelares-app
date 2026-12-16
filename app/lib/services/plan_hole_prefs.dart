import 'package:entrelares_core/entrelares_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// U-76 — the dismissals of the "N dias sem responsável" strip, per family,
/// on THIS device. A display preference (the U-12 stance): it never becomes
/// family data. The rhythm is U-54's (owner, 16/12/2026) — 14 days, three
/// times at most — read by [InstallHintRules.isQuiet], because a family that
/// plans only part of the days on purpose must stop being asked.
abstract interface class PlanHolePrefs {
  InstallHintDismissals read(int familyId);
  Future<void> dismiss(int familyId, DateTime now);
}

class SharedPlanHolePrefs implements PlanHolePrefs {
  final SharedPreferences _prefs;
  SharedPlanHolePrefs(this._prefs);

  static String _countKey(int familyId) =>
      'app.planHole.dismissCount.$familyId';
  static String _lastKey(int familyId) =>
      'app.planHole.lastDismissedMs.$familyId';

  @override
  InstallHintDismissals read(int familyId) {
    final lastMs = _prefs.getInt(_lastKey(familyId));
    return InstallHintDismissals(
      count: _prefs.getInt(_countKey(familyId)) ?? 0,
      last: lastMs == null ? null : DateTime.fromMillisecondsSinceEpoch(lastMs),
    );
  }

  /// Best-effort, like every display preference: a failed write costs the
  /// reader one more sight of the strip, never the calendar.
  @override
  Future<void> dismiss(int familyId, DateTime now) async {
    final next = read(familyId).next(now);
    try {
      await _prefs.setInt(_countKey(familyId), next.count);
      await _prefs.setInt(_lastKey(familyId), next.last!.millisecondsSinceEpoch);
    } catch (_) {}
  }
}
