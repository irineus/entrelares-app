import 'package:shared_preferences/shared_preferences.dart';

import 'package:entrelares_core/entrelares_core.dart';

/// U-71 — whether the "Como convidar com tranquilidade" tips were already
/// shown unfolded on THIS device. A display preference (the U-12 stance): it
/// never becomes family data. The sheet opens them unfolded the first time
/// and folded afterwards ([InviteHelpRules.tipsOpen]).
abstract interface class InviteTipsPrefs {
  bool get seen;
  Future<void> markSeen();
}

class SharedInviteTipsPrefs implements InviteTipsPrefs {
  final SharedPreferences _prefs;
  SharedInviteTipsPrefs(this._prefs);

  @override
  bool get seen => _prefs.getBool(InviteHelpRules.tipsSeenPref) ?? false;

  /// Best-effort, like every display preference: a failed write costs the
  /// founder one more unfolded sight of the tips, never the sheet.
  @override
  Future<void> markSeen() async {
    try {
      await _prefs.setBool(InviteHelpRules.tipsSeenPref, true);
    } catch (_) {}
  }
}
