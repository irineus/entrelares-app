import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'package:material_ui/material_ui.dart';

import '../services/analytics_service.dart';
import '../services/custody_data_source.dart';
import '../services/pending_preview_reader.dart';
import '../theme/tokens.dart';
import 'app_l10n.dart';
import 'ui/ui.dart';

/// F-118 — "Aprovar os N pedidos", from "Para você".
///
/// Reads what the confirmation needs (read-only, the reader's own RLS),
/// shows one line per day — who keeps it after approving, F-115's mirror
/// applied to THESE requests only, as F-117's summary does — and, on the
/// confirmed tap, sends the ids the reader saw to `approve_swap_requests`.
/// A request that arrived after the sheet opened is not in the list, so
/// nothing is approved that the reader did not see.
abstract final class ApproveAllLauncher {
  /// The open requests waiting for [meId] in [incoming], in date order —
  /// null below [ApproveAllRules.minimum] (no door).
  static List<SwapRequest>? requests(List<SwapRequest> incoming, int meId) {
    final target = ApproveAllRules.target([
      for (final r in incoming) (request: _summary(r), status: r.status),
    ], meId);
    if (target == null) return null;
    final byId = {for (final r in incoming) r.id: r};
    return [for (final r in target.requests) ?byId[r.id]];
  }

  static SummaryRequest _summary(SwapRequest r, {int? lane}) => SummaryRequest(
        id: r.id,
        date: r.scheduleDate,
        scheduleId: r.scheduleId,
        lane: lane,
        targetId: r.targetProfileId,
        isRevert: r.isRevertPending,
        proposedCarerId: r.proposedActualParentId,
        proposedHandoffTime: r.proposedHandoffTime,
      );

  /// The whole flow: read, confirm, call. The result of the call, or null
  /// when the reader closed the sheet without approving.
  static Future<ApproveAllResult?> open(
    BuildContext context, {
    required CustodyDataSource dataSource,
    required List<SwapRequest> requests,
    required Member me,
    required List<Member> members,
    AnalyticsService? analytics,
  }) async {
    final l = AppL10n.of(context).l;
    final lines = await _lines(dataSource, requests, me, members, l);
    if (!context.mounted) return null;
    final result = await showAppSheet<ApproveAllResult>(
      context: context,
      builder: (_) => ApproveAllSheet(
        count: requests.length,
        lines: lines,
        onConfirm: (note) => dataSource.approveSwaps(requests,
            approvalNote: note, allProfiles: members),
      ),
    );
    if (result != null) {
      analytics?.trackEvent(AnalyticsEvents.swapApproveAll, props: {
        'channel': analytics.channel,
        'count': ApproveAllRules.countToken(requests.length),
        'skipped': result.skipped.isEmpty ? 'no' : 'yes',
      });
    }
    return result;
  }

  /// One sentence per request. A failed read still lists every day, from
  /// each request's own proposal — the reader is still approving them.
  static Future<List<String>> _lines(CustodyDataSource ds,
      List<SwapRequest> requests, Member me, List<Member> members,
      Localization l) async {
    final firstNames = {
      for (final m in members) m.id: PendingSummaryRules.firstName(m.fullName),
    };
    var laneNames = const <int, String>{};
    var perChild = false;
    SummaryTarget target() => SummaryTarget(me.id, [
          for (final r in requests)
            _summary(r, lane: perChild ? r.childId : null),
        ]);
    List<SummaryLine> fromProposals() => [
          for (final r in target().requests)
            SummaryLine(
              date: r.date,
              lane: r.lane,
              isRevert: r.isRevert,
              carerId: r.isRevert ? null : r.proposedCarerId,
              handoffTime: r.isRevert ? null : r.proposedHandoffTime,
            ),
        ];
    List<SummaryLine> lines;
    try {
      final family = await ds.fetchOwnFamily();
      perChild = family?.scheduleMode == ScheduleModeRules.perChild;
      if (perChild) {
        final children = await ds.fetchChildren();
        laneNames = {for (final Child c in children) c.id: c.firstName};
      }
      final dates = [for (final r in requests) r.scheduleDate];
      final weeks = PendingSummaryRules.pictureWeeks(dates);
      final range = PendingSummaryRules.readRange(weeks.weeks, dates);
      final days = DateTime.utc(range.to.year, range.to.month, range.to.day)
          .difference(
              DateTime.utc(range.from.year, range.from.month, range.from.day))
          .inDays;
      final results = await Future.wait([
        ds.fetchUpcoming(range.from, days),
        PendingPreviewReader.read(ds, requests),
      ]);
      final upcoming = results[0] as List<CareSchedule>;
      final previewRequests = results[1] as List<PreviewRequest>;
      final rows = [
        for (final d in upcoming)
          PreviewRow(
            id: d.id,
            date: d.scheduleDate,
            lane: perChild ? d.childId : null,
            scheduledParentId: d.scheduledParentId,
            actualParentId: d.actualParentId,
            handoffTime: d.handoffTime,
            handoffTimeBackup: d.handoffTimeBackup,
          ),
      ];
      lines = PendingSummaryRules.lines(
        target: target(),
        realRows: {for (final r in rows) r.id: r},
        preview:
            PendingPreviewRules.apply(rows: rows, requests: previewRequests),
      );
    } catch (_) {
      lines = fromProposals();
    }
    return ApproveAllRules.lineTexts(l, lines,
        meId: me.id, firstNames: firstNames, laneNames: laneNames);
  }
}

/// The confirmation: the days, the optional note (sent once, F-44) and
/// "Aprovar os N pedidos". Pops with the server's answer; an error stays in
/// the sheet (U-38), so the reader can try again or close.
class ApproveAllSheet extends StatefulWidget {
  final int count;
  final List<String> lines;
  final Future<ApproveAllResult> Function(String? note) onConfirm;

  const ApproveAllSheet({
    super.key,
    required this.count,
    required this.lines,
    required this.onConfirm,
  });

  static const noteKey = ValueKey('approve-all-note');

  @override
  State<ApproveAllSheet> createState() => _ApproveAllSheetState();
}

class _ApproveAllSheetState extends State<ApproveAllSheet> {
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final l = AppL10n.of(context).l;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onConfirm(_note.text);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = translateSaveError(e.toString(), l[K.errSaveFailed], l);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final theme = Theme.of(context).textTheme;
    final label = l.format(KApp.approveAllAction, [widget.count]);
    return AppSheetFrame(
      title: l.format(KApp.approveAllTitle, [widget.count]),
      onClose: _busy ? null : () => Navigator.of(context).pop(),
      closeLabel: l[K.commonClose],
      error: _error,
      busy: _busy,
      primaryLabel: label,
      onPrimary: _busy ? null : _confirm,
      secondaryLabel: l[K.commonCancel],
      onSecondary: _busy ? null : () => Navigator.of(context).pop(),
      children: [
        Text(l[KApp.approveAllIntro], style: theme.bodyMedium),
        const SizedBox(height: Spacing.sm),
        for (final (i, line) in widget.lines.indexed)
          Padding(
            key: ValueKey('approve-all-line-$i'),
            padding: const EdgeInsets.only(bottom: Spacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Text('${PendingSummaryRules.bullet} ',
                      style: theme.bodyMedium),
                ),
                Expanded(child: Text(line, style: theme.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: Spacing.sm),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                key: ApproveAllSheet.noteKey,
                label: l[K.frozenNoteLabel],
                hint: l[K.frozenNotePlaceholder],
                controller: _note,
                maxLength: 200,
                enabled: !_busy,
              ),
            ),
            AppInfoTip(message: l[KApp.approveAllNoteHint]),
          ],
        ),
      ],
    );
  }
}
