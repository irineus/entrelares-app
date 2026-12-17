import 'package:entrelares_core/entrelares_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// F-122 — the "Agora não" of the handoff reminder's offer, on THIS device: a
/// display preference (the U-12 stance). The choice itself is the account's
/// and lives in `notification_prefs`. The rhythm is U-54's — 14 days, three
/// times at most — read by [InstallHintRules.isQuiet], and shared by the two
/// places that offer: right after *Ativar notificações* and the strip under
/// the Hoje card.
abstract interface class HandoffOfferPrefs {
  InstallHintDismissals read();
  Future<void> dismiss(DateTime now);
}

class SharedHandoffOfferPrefs implements HandoffOfferPrefs {
  final SharedPreferences _prefs;
  SharedHandoffOfferPrefs(this._prefs);

  static const _countKey = 'app.handoffOffer.dismissCount';
  static const _lastKey = 'app.handoffOffer.lastDismissedMs';

  @override
  InstallHintDismissals read() {
    final lastMs = _prefs.getInt(_lastKey);
    return InstallHintDismissals(
      count: _prefs.getInt(_countKey) ?? 0,
      last: lastMs == null ? null : DateTime.fromMillisecondsSinceEpoch(lastMs),
    );
  }

  /// Best-effort, like every display preference: a failed write costs the
  /// reader one more sight of the offer, never the screen.
  @override
  Future<void> dismiss(DateTime now) async {
    final next = read().next(now);
    try {
      await _prefs.setInt(_countKey, next.count);
      await _prefs.setInt(_lastKey, next.last!.millisecondsSinceEpoch);
    } catch (_) {}
  }
}
