import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';

import 'custody_data_source.dart';

/// F-115's inputs as [PendingPreviewRules] reads them, shared since F-117 by
/// the calendar's preview and the summary's picture: each open request, a
/// revert with the plan its snapshot gives — the same plan the revert's
/// approval restores (`restore_pre_edit_state`).
abstract final class PendingPreviewReader {
  /// [requests] as the mirror reads them. Reads the reverts' snapshots once,
  /// in one call; with no open revert, reads nothing.
  static Future<List<PreviewRequest>> read(
      CustodyDataSource ds, List<SwapRequest> requests) async {
    final logIds = [
      for (final r in requests)
        if (r.isRevertPending && r.preEditLogId != null) r.preEditLogId!,
    ];
    final snapshots = logIds.isEmpty
        ? const <int, Object?>{}
        : await ds.fetchPreEditSnapshots(logIds);
    return [for (final r in requests) of(r, snapshots)];
  }

  /// One request, with its revert plan read from [snapshots] (by log id).
  static PreviewRequest of(SwapRequest r, Map<int, Object?> snapshots) =>
      PreviewRequest(
        id: r.id,
        date: r.scheduleDate,
        scheduleId: r.scheduleId,
        isRevert: r.isRevertPending,
        proposedActualParentId: r.proposedActualParentId,
        proposedHandoffTime: r.proposedHandoffTime,
        revertPlan: r.isRevertPending
            ? revertRestorePlan(
                hasPreEditLogId: r.preEditLogId != null,
                oldData: snapshots[r.preEditLogId],
                revertNotes: r.revertNotes)
            : const RevertClearActualOnly(),
      );
}
