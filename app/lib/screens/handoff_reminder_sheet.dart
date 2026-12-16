import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:material_ui/material_ui.dart';

import '../services/analytics_service.dart';
import '../services/custody_data_source.dart';
import '../theme/tokens.dart';
import '../widgets/app_l10n.dart';
import '../widgets/app_snack.dart';
import '../widgets/ui/ui.dart';

/// What the reader ended on: [moment] null is "off".
typedef HandoffReminderChoice = ({HandoffMoment? moment});

/// The reminder was just answered somewhere in the app. The shell keeps its
/// tabs alive, so the calendar would go on offering what the reader accepted a
/// second ago on Notificações: it listens here.
class HandoffReminderSignal extends ChangeNotifier {
  /// What was saved; null when the offer was declined.
  HandoffReminderChoice? saved;

  void tell(HandoffReminderChoice? choice) {
    saved = choice;
    notifyListeners();
  }
}

final handoffReminderSignal = HandoffReminderSignal();

/// "Na véspera, às 19:00" — one choice, in the reader's words and clock. The
/// hours come from [HandoffReminderRules], the numbers the job uses.
String handoffMomentLabel(Localization l, HandoffMoment? moment) {
  String clock(int hour) => l.formatTime(DateTime(2000, 1, 1, hour));
  return switch (moment) {
    null => l[KApp.handoffReminderOff],
    HandoffMoment.eve =>
      l.format(KApp.handoffReminderEve, [clock(HandoffReminderRules.eveHour)]),
    HandoffMoment.morning => l.format(
        KApp.handoffReminderMorning, [clock(HandoffReminderRules.morningHour)]),
    HandoffMoment.oneHour => l.format(KApp.handoffReminderHoursOne, ['1']),
    _ => l.format(KApp.handoffReminderHoursMany, ['${moment.hoursBefore}']),
  };
}

/// The plan's rows as the offer's rule reads them.
Iterable<HandoffReminderDay> handoffReminderDays(Iterable<CareSchedule> rows) =>
    rows.map((d) => HandoffReminderDay(
        date: d.scheduleDate,
        childId: d.childId,
        effectiveParentId: d.effectiveParentId));

/// F-122 — choosing the ONE moment the handoff reminder arrives.
///
/// [offer]: the reader did not come looking for it (the strip under the Hoje
/// card, or right after *Ativar notificações*), so the way out says "Agora
/// não" and "off" is not a choice — it is what they have. From the profile and
/// the push sheet it is a setting, "Desligado" included.
///
/// Saves, says so, and returns the choice; null when nothing was saved.
Future<HandoffReminderChoice?> showHandoffReminderSheet({
  required BuildContext context,
  required CustodyDataSource dataSource,
  required HandoffMoment? current,
  bool offer = false,
  AnalyticsService? analytics,
}) async {
  final choice = await showAppSheet<HandoffReminderChoice>(
    context: context,
    builder: (_) => _HandoffReminderSheet(
        dataSource: dataSource, current: current, offer: offer),
  );
  if (choice == null) return null;
  handoffReminderSignal.tell(choice);
  if (analytics != null) {
    unawaited(analytics.trackEvent(AnalyticsEvents.preferenceChanged, props: {
      'pref': 'handoff-reminder',
      'value': choice.moment?.wire ?? 'off',
    }));
  }
  if (context.mounted) {
    showAppSnack(
        context,
        AppL10n.of(context).l[choice.moment == null
            ? KApp.handoffReminderOffDone
            : KApp.handoffReminderOnDone]);
  }
  return choice;
}

class _HandoffReminderSheet extends StatefulWidget {
  final CustodyDataSource dataSource;
  final HandoffMoment? current;
  final bool offer;

  const _HandoffReminderSheet(
      {required this.dataSource, required this.current, required this.offer});

  @override
  State<_HandoffReminderSheet> createState() => _HandoffReminderSheetState();
}

class _HandoffReminderSheetState extends State<_HandoffReminderSheet> {
  /// The offer opens on the eve: the one moment that is right for every
  /// plan, with or without a handoff time.
  late HandoffMoment? _moment =
      widget.offer ? widget.current ?? HandoffMoment.eve : widget.current;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final l = AppL10n.of(context).l;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.dataSource.setHandoffMoment(_moment);
      if (!mounted) return;
      Navigator.of(context).pop((moment: _moment));
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      setState(() {
        _busy = false;
        _error = isSessionExpired(raw)
            ? sessionExpiredMessage(l)
            : translateSaveError(raw, l[K.errSaveFailed], l);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    return AppSheetFrame(
      title: l[KApp.handoffReminderTitle],
      subtitle: l[KApp.handoffReminderIntro],
      error: _error,
      primaryLabel:
          widget.offer ? l[KApp.handoffReminderTurnOn] : l[K.commonSave],
      onPrimary: _busy ? null : _save,
      secondaryLabel:
          widget.offer ? l[KApp.handoffReminderLater] : l[K.commonCancel],
      onSecondary: () => Navigator.of(context).pop(),
      busy: _busy,
      children: [
        for (final moment in [
          if (!widget.offer) null,
          ...HandoffMoment.values,
        ])
          AppRadioRow(
            key: Key('handoff-reminder-${moment?.wire ?? 'off'}'),
            label: handoffMomentLabel(l, moment),
            selected: _moment == moment,
            enabled: !_busy,
            onSelected: () => setState(() => _moment = moment),
          ),
        const SizedBox(height: Spacing.sm),
        Text(
          l.format(KApp.handoffReminderNoTime, [
            l.formatTime(
                DateTime(2000, 1, 1, HandoffReminderRules.morningHour)),
          ]),
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: context.tokens.textMuted),
        ),
      ],
    );
  }
}
