/// F-134 — what rings this member's phone: categories, and quiet hours.
///
/// The server holds the rules (`push_decision`: send, mute or hold) and the
/// defaults; this side names the choices and reads them already resolved from
/// `my_push_prefs()`. `push_category_mirror_test` pins the names to the
/// migration. The notification list in the app is never filtered by any of it.
library;

import 'handoff_reminder_rules.dart';

/// A category the member mutes by name. The Conversa and the handoff reminder
/// are not here: each keeps the switch it already had (`set_chat_push_muted`,
/// `set_handoff_reminder`).
enum PushCategory {
  swaps,
  notices,
  agenda,
  expenses,

  /// The plan's end, the Premium, the invitations and who comes and goes. A
  /// family deletion is in no category: it cannot be turned off.
  family;

  /// What `notification_prefs.muted_categories` holds.
  String get wire => name;
}

/// A wall-clock time, São Paulo like the server's.
typedef QuietTime = ({int hour, int minute});

class PushPrefs {
  final Set<PushCategory> muted;
  final bool chatMuted;
  final HandoffMoment? handoffMoment;
  final bool quietOn;

  /// Always set: the member's own hours, or the operator's defaults.
  final QuietTime quietFrom;
  final QuietTime quietTo;

  const PushPrefs({
    this.muted = const {},
    this.chatMuted = false,
    this.handoffMoment,
    this.quietOn = true,
    this.quietFrom = (hour: 22, minute: 0),
    this.quietTo = (hour: 7, minute: 0),
  });

  factory PushPrefs.fromJson(Map<String, dynamic> json) {
    final muted = (json['muted'] as List? ?? const []).toSet();
    return PushPrefs(
      muted: {
        for (final c in PushCategory.values)
          if (muted.contains(c.wire)) c,
      },
      chatMuted: json['chat_muted'] == true,
      handoffMoment: HandoffMoment.fromWire(json['handoff_moment'] as String?),
      quietOn: json['quiet_on'] != false,
      quietFrom: _time(json['quiet_from'] as String),
      quietTo: _time(json['quiet_to'] as String),
    );
  }

  bool rings(PushCategory category) => !muted.contains(category);

  PushPrefs withCategory(PushCategory category, {required bool on}) => _copy(
      muted: on ? ({...muted}..remove(category)) : {...muted, category});

  PushPrefs withChatMuted(bool value) => _copy(chatMuted: value);

  PushPrefs withHandoffMoment(HandoffMoment? moment) => PushPrefs(
      muted: muted,
      chatMuted: chatMuted,
      handoffMoment: moment,
      quietOn: quietOn,
      quietFrom: quietFrom,
      quietTo: quietTo);

  PushPrefs withQuiet({bool? on, QuietTime? from, QuietTime? to}) =>
      _copy(quietOn: on, quietFrom: from, quietTo: to);

  /// The server refuses a window that starts and ends at the same minute.
  bool get quietIsValid => quietFrom != quietTo;

  PushPrefs _copy({
    Set<PushCategory>? muted,
    bool? chatMuted,
    bool? quietOn,
    QuietTime? quietFrom,
    QuietTime? quietTo,
  }) =>
      PushPrefs(
          muted: muted ?? this.muted,
          chatMuted: chatMuted ?? this.chatMuted,
          handoffMoment: handoffMoment,
          quietOn: quietOn ?? this.quietOn,
          quietFrom: quietFrom ?? this.quietFrom,
          quietTo: quietTo ?? this.quietTo);

  /// "22:00" — the shape both directions speak.
  static String wireTime(QuietTime t) => '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';

  static QuietTime _time(String wire) {
    final parts = wire.split(':');
    return (hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }
}
