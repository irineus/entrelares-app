import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services/analytics_service.dart';
import '../services/custody_data_source.dart';
import '../theme/tokens.dart';
import '../widgets/app_l10n.dart';
import '../widgets/app_snack.dart';
import '../widgets/chat_view.dart' show chatPushMutedSignal;
import '../widgets/ui/ui.dart';
import 'handoff_reminder_sheet.dart';

/// "Silêncio das 22:00 às 07:00", or that there is none — the row's subtitle
/// wherever the sheet is offered.
String quietHoursLabel(Localization l, PushPrefs prefs) => prefs.quietOn
    ? l.format(KApp.pushPrefsQuietOn,
        [_clock(l, prefs.quietFrom), _clock(l, prefs.quietTo)])
    : l[KApp.pushPrefsQuietOff];

String _clock(Localization l, QuietTime t) =>
    l.formatTime(DateTime(2000, 1, 1, t.hour, t.minute));

/// F-134 — what rings the phone: one switch per category, and the quiet hours.
///
/// Every switch saves on the spot, like the Conversa's own mute; a refusal puts
/// it back and says why on top of the sheet. [onChanged] hears each saved state.
/// A category of a module the family does not have is not offered, and a viewer
/// sees only what reaches a viewer (`filter_viewer_notifications`).
Future<void> showPushPrefsSheet({
  required BuildContext context,
  required CustodyDataSource dataSource,
  required bool isViewer,
  AnalyticsService? analytics,
  ValueChanged<PushPrefs>? onChanged,
}) async {
  final PushPrefs prefs;
  final PublicSettings settings;
  try {
    final (p, s) =
        await (dataSource.fetchPushPrefs(), dataSource.fetchPublicSettings())
            .wait;
    prefs = p;
    settings = PublicSettings(s);
  } catch (_) {
    if (context.mounted) {
      showAppSnack(context, AppL10n.of(context).l[KApp.pushPrefsErrLoad],
          type: AppSnackType.error);
    }
    return;
  }
  if (!context.mounted) return;
  await showAppSheet<void>(
    context: context,
    builder: (_) => _PushPrefsSheet(
        dataSource: dataSource,
        initial: prefs,
        settings: settings,
        isViewer: isViewer,
        analytics: analytics,
        onChanged: onChanged),
  );
}

class _PushPrefsSheet extends StatefulWidget {
  final CustodyDataSource dataSource;
  final PushPrefs initial;
  final PublicSettings settings;
  final bool isViewer;
  final AnalyticsService? analytics;
  final ValueChanged<PushPrefs>? onChanged;

  const _PushPrefsSheet({
    required this.dataSource,
    required this.initial,
    required this.settings,
    required this.isViewer,
    this.analytics,
    this.onChanged,
  });

  @override
  State<_PushPrefsSheet> createState() => _PushPrefsSheetState();
}

class _PushPrefsSheetState extends State<_PushPrefsSheet> {
  late PushPrefs _prefs = widget.initial;
  bool _busy = false;
  String? _error;

  Future<void> _save(
      PushPrefs next, Future<void> Function() write, String pref, String value,
      {VoidCallback? onSaved}) async {
    final l = AppL10n.of(context).l;
    final before = _prefs;
    // The switch moves under the finger; a refusal moves it back.
    setState(() {
      _prefs = next;
      _busy = true;
      _error = null;
    });
    try {
      await write();
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      setState(() {
        _prefs = before;
        _busy = false;
        _error = isSessionExpired(raw)
            ? sessionExpiredMessage(l)
            : translateSaveError(raw, l[K.errSaveFailed], l);
      });
      return;
    }
    onSaved?.call();
    widget.onChanged?.call(next);
    if (widget.analytics case final analytics?) {
      unawaited(analytics.trackEvent(AnalyticsEvents.preferenceChanged,
          props: {'pref': pref, 'value': value}));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setCategory(PushCategory category, bool on) => _save(
      _prefs.withCategory(category, on: on),
      () => widget.dataSource.setPushCategory(category, on: on),
      'push-${category.wire}',
      on ? 'on' : 'off');

  Future<void> _setChat(bool on) => _save(
      _prefs.withChatMuted(!on),
      () => widget.dataSource.setChatPushMuted(!on),
      'push-chat',
      on ? 'on' : 'off',
      onSaved: () => chatPushMutedSignal.value = !on);

  Future<void> _setQuiet(PushPrefs next) async {
    if (!next.quietIsValid) {
      setState(() => _error = AppL10n.of(context).l[KApp.pushPrefsQuietSame]);
      return;
    }
    await _save(
        next,
        () => widget.dataSource.setQuietHours(
            on: next.quietOn, from: next.quietFrom, to: next.quietTo),
        'push-quiet',
        next.quietOn ? 'on' : 'off');
  }

  Future<void> _editHandoff() async {
    final choice = await showHandoffReminderSheet(
        context: context,
        dataSource: widget.dataSource,
        current: _prefs.handoffMoment,
        analytics: widget.analytics);
    if (choice == null || !mounted) return;
    setState(() => _prefs = _prefs.withHandoffMoment(choice.moment));
    widget.onChanged?.call(_prefs);
  }

  Widget _switch(String key, String title, String detail, bool value,
          ValueChanged<bool> onChanged) =>
      SwitchListTile(
        key: Key('push-pref-$key'),
        contentPadding: EdgeInsets.zero,
        value: value,
        title: Text(title),
        subtitle: Text(detail),
        onChanged: _busy ? null : onChanged,
      );

  Widget _category(PushCategory category, String title, String detail) =>
      _switch(category.wire, title, detail, _prefs.rings(category),
          (on) => _setCategory(category, on));

  Widget _time(Localization l, String key, String label, QuietTime value,
          PushPrefs Function(QuietTime) next) =>
      AppTimeField(
        fieldKey: Key('push-pref-quiet-$key'),
        label: label,
        labelOnFrame: true,
        value: TimeOfDay(hour: value.hour, minute: value.minute),
        enabled: !_busy,
        formatValue: (t) => _clock(l, (hour: t.hour, minute: t.minute)),
        onChanged: (t) {
          if (t != null) _setQuiet(next((hour: t.hour, minute: t.minute)));
        },
      );

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final settings = widget.settings;
    return AppSheetFrame(
      title: l[KApp.pushPrefsTitle],
      subtitle: l[KApp.pushPrefsIntro],
      error: _error,
      onClose: () => Navigator.of(context).pop(),
      closeLabel: l[K.commonClose],
      children: [
        if (!widget.isViewer) ...[
          _category(
              PushCategory.swaps,
              l[KApp.pushPrefsSwaps],
              // The one category with a price: the deadline still runs.
              l[_prefs.rings(PushCategory.swaps)
                  ? KApp.pushPrefsSwapsOn
                  : KApp.pushPrefsSwapsOff]),
          ListTile(
            key: const Key('push-pref-handoff'),
            contentPadding: EdgeInsets.zero,
            title: Text(l[KApp.handoffReminderTitle]),
            subtitle: Text(handoffMomentLabel(l, _prefs.handoffMoment)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy ? null : _editHandoff,
          ),
        ],
        _category(PushCategory.notices, l[KApp.noticePushCategory],
            l[KApp.noticePushCategoryDetail]),
        if (settings.childAgendaEnabled)
          _category(PushCategory.agenda, l[KApp.agendaPushCategory],
              l[KApp.agendaPushCategoryDetail]),
        if (settings.expensesEnabled && !widget.isViewer)
          _category(PushCategory.expenses, l[KApp.expensePushCategory],
              l[KApp.expensePushCategoryDetail]),
        if (settings.chatEnabled)
          _switch('chat', l[KApp.chatPushCategory],
              l[KApp.chatPushCategoryDetail], !_prefs.chatMuted, _setChat),
        _category(PushCategory.family, l[KApp.pushPrefsFamily],
            l[KApp.pushPrefsFamilyDetail]),
        const Divider(),
        _switch('quiet', l[KApp.pushPrefsQuiet], l[KApp.pushPrefsQuietDetail],
            _prefs.quietOn, (on) => _setQuiet(_prefs.withQuiet(on: on))),
        if (_prefs.quietOn) ...[
          const SizedBox(height: Spacing.sm),
          Row(
            children: [
              Expanded(
                  child: _time(l, 'from', l[KApp.pushPrefsQuietFrom],
                      _prefs.quietFrom, (t) => _prefs.withQuiet(from: t))),
              const SizedBox(width: Spacing.sm),
              Expanded(
                  child: _time(l, 'to', l[KApp.pushPrefsQuietTo],
                      _prefs.quietTo, (t) => _prefs.withQuiet(to: t))),
            ],
          ),
        ],
      ],
    );
  }
}
