import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import 'package:material_ui/material_ui.dart';

import '../deep_link_urls.dart';
import '../services/analytics_service.dart';
import '../services/custody_data_source.dart';
import '../services/message_share.dart';
import '../services/pending_preview_reader.dart';
import 'app_l10n.dart';
import 'app_snack.dart';
import 'pending_summary_sheet.dart';
import 'ui/ui.dart';

/// F-117 — how a host offers "Enviar resumo". A screen given one shows the
/// entries; null hides them (tests, hosts without the summary). The three
/// seams let a widget test read what would leave; null uses the platform.
class PendingSummaryActions {
  final ShareMessage? share;
  final OpenWhatsApp? whatsApp;
  final CopyText? copy;
  const PendingSummaryActions({this.share, this.whatsApp, this.copy});
}

/// One person a summary can go to — what an entry needs to name them.
class PendingSummaryEntry {
  final int targetId;
  final String firstName;
  final int count;
  const PendingSummaryEntry(this.targetId, this.firstName, this.count);
}

/// F-117 — reads what a summary needs and opens [PendingSummarySheet].
///
/// Everything is read through the requester's own RLS, read-only; nothing is
/// written and nothing typed in the sheet reaches our server. The picture
/// applies F-115's mirror to THIS summary's requests only (owner,
/// 05/12/2026) — a day another request would also change is drawn as the
/// person answering would see it after answering THESE.
abstract final class PendingSummaryLauncher {
  static const pictureFileName = 'entrelares-pedidos-pendentes.png';

  /// The people my OPEN requests wait for, soonest first — what the entries
  /// name. [sent] is the Enviadas list (any status); [members] names them.
  static List<PendingSummaryEntry> entries(
      List<SwapRequest> sent, int meId, List<Member> members) {
    final targets = PendingSummaryRules.targets(
        [for (final r in sent) _input(r, perChild: false)], meId);
    return [
      for (final t in targets)
        PendingSummaryEntry(
          t.targetId,
          PendingSummaryRules.firstName(
              members.where((m) => m.id == t.targetId).firstOrNull?.fullName),
          t.requests.length,
        ),
    ];
  }

  static ({SummaryRequest request, int requesterId, String status}) _input(
          SwapRequest r,
          {required bool perChild}) =>
      (
        request: SummaryRequest(
          id: r.id,
          date: r.scheduleDate,
          scheduleId: r.scheduleId,
          lane: perChild ? r.childId : null,
          targetId: r.targetProfileId,
          isRevert: r.isRevertPending,
          proposedCarerId: r.proposedActualParentId,
          proposedHandoffTime: r.proposedHandoffTime,
        ),
        requesterId: r.requestingProfileId,
        status: r.status,
      );

  /// The whole flow from a door ([from], an analytics token): read, pick the
  /// person when there are several and [targetId] is null, compose, show.
  static Future<void> open(
    BuildContext context, {
    required CustodyDataSource dataSource,
    required PendingSummaryActions actions,
    AnalyticsService? analytics,
    required String from,
    int? targetId,
  }) async {
    final l = AppL10n.of(context).l;
    analytics?.trackEvent(AnalyticsEvents.pendingSummaryOpen, props: {
      'channel': analytics.channel,
      'from': PendingSummaryRules.fromToken(from),
    });
    final _Read? read;
    try {
      read = await _read(dataSource);
    } catch (_) {
      if (context.mounted) {
        showAppSnack(context, l[KApp.pendingSummaryFailed],
            type: AppSnackType.error);
      }
      return;
    }
    if (!context.mounted) return;
    if (read == null || read.targets.isEmpty) {
      showAppSnack(context, l[KApp.pendingSummaryFailed],
          type: AppSnackType.error);
      return;
    }

    var target = read.targets
        .where((t) => t.targetId == targetId)
        .firstOrNull;
    if (target == null) {
      if (read.targets.length == 1) {
        target = read.targets.single;
      } else {
        final picked = await _pick(context, read, l);
        if (picked == null || !context.mounted) return;
        target = picked;
      }
    }

    final composed = await _compose(dataSource, read, target, l);
    if (!context.mounted) return;
    final name = read.firstNames[target.targetId] ?? '';
    await showAppSheet<void>(
      context: context,
      builder: (sheetContext) => PendingSummarySheet(
        targetFirstName: name,
        draft: composed.draft,
        link: DeepLinkUrls.pendingAnswers,
        picture: composed.picture,
        onShare: (out) async {
          _trackSend(analytics, PendingSummaryRules.viaShare, out);
          final outcome = await MessageShare.share(out.text,
              image: out.image,
              fileName: pictureFileName,
              via: actions.share);
          if (!sheetContext.mounted) return;
          switch (outcome) {
            case ShareOutcome.shared:
              return;
            // U-73: "Enviar com a imagem" promised the picture.
            case ShareOutcome.imageDropped:
              showAppSnack(sheetContext, l[KApp.shareImageDropped],
                  type: AppSnackType.info);
            case ShareOutcome.failed:
              await _copy(out.text, sheetContext, actions, l);
          }
        },
        onWhatsApp: (out) async {
          _trackSend(analytics, PendingSummaryRules.viaWhatsApp, out);
          final opened = await MessageShare.openWhatsApp(
              PendingSummaryRules.whatsAppUri(out.text),
              via: actions.whatsApp);
          if (!opened && sheetContext.mounted) {
            await _copy(out.text, sheetContext, actions, l);
          }
        },
        onCopy: (out) async {
          _trackSend(analytics, PendingSummaryRules.viaCopy, out);
          await _copy(out.text, sheetContext, actions, l);
        },
      ),
    );
  }

  /// `pending-summary-send`: the channel, how it left and two yes/no — never
  /// the text, a name, a date or the link (T-37).
  static void _trackSend(
          AnalyticsService? analytics, String via, PendingSummaryOutgoing out) =>
      analytics?.trackEvent(AnalyticsEvents.pendingSummarySend, props: {
        'channel': analytics.channel,
        'via': via,
        'image': out.image == null ? 'no' : 'yes',
        'edited': out.edited ? 'yes' : 'no',
      });

  static Future<void> _copy(String text, BuildContext sheetContext,
      PendingSummaryActions actions, Localization l) async {
    try {
      await MessageShare.copy(text, via: actions.copy);
      if (!sheetContext.mounted) return;
      showAppSnack(sheetContext, l[KApp.inviteHelpCopied]);
    } catch (_) {
      if (!sheetContext.mounted) return;
      showAppSnack(sheetContext, l[K.famErrCopy], type: AppSnackType.error);
    }
  }

  static Future<SummaryTarget?> _pick(
      BuildContext context, _Read read, Localization l) {
    return showAppSheet<SummaryTarget>(
      context: context,
      builder: (sheetContext) => AppSheetFrame(
        title: l[KApp.pendingSummaryPickTitle],
        onClose: () => Navigator.of(sheetContext).pop(),
        closeLabel: l[K.commonClose],
        children: [
          for (final t in read.targets)
            ListTile(
              key: ValueKey('pending-summary-pick-${t.targetId}'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(read.firstNames[t.targetId] ?? ''),
              subtitle: Text(t.requests.length == 1
                  ? l[KApp.pendingSummaryPickOne]
                  : l.format(
                      KApp.pendingSummaryPickMany, [t.requests.length])),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(sheetContext).pop(t),
            ),
        ],
      ),
    );
  }

  static Future<_Read?> _read(CustodyDataSource ds) async {
    final me = await ds.fetchOwnProfile();
    if (me == null || me.isViewer) return null;
    final results = await Future.wait([
      ds.fetchMembers(),
      ds.fetchOwnFamily(),
      ds.fetchSentRequests(me.id),
    ]);
    final members = results[0] as List<Member>;
    final family = results[1] as Family?;
    final sent = results[2] as List<SwapRequest>;
    final perChild = family?.scheduleMode == ScheduleModeRules.perChild;
    final children =
        perChild ? await ds.fetchChildren() : const <Child>[];
    final targets = PendingSummaryRules.targets(
        [for (final r in sent) _input(r, perChild: perChild)], me.id);
    return _Read(
      members: members,
      children: children,
      perChild: perChild,
      targets: targets,
      sentById: {for (final r in sent) r.id: r},
      firstNames: {
        for (final m in members)
          m.id: PendingSummaryRules.firstName(m.fullName),
      },
    );
  }

  static Future<({String draft, PendingSummaryPicture? picture})> _compose(
      CustodyDataSource ds, _Read read, SummaryTarget target,
      Localization l) async {
    final dates = [for (final r in target.requests) r.date];
    final laneNames = {for (final c in read.children) c.id: c.firstName};
    var lines = [
      for (final r in target.requests)
        SummaryLine(
          date: r.date,
          lane: r.lane,
          isRevert: r.isRevert,
          carerId: r.isRevert ? null : r.proposedCarerId,
          handoffTime: r.isRevert ? null : r.proposedHandoffTime,
        ),
    ];
    PendingSummaryPicture? picture;
    try {
      final weeks = PendingSummaryRules.pictureWeeks(dates);
      final range = PendingSummaryRules.readRange(weeks.weeks, dates);
      final days = DateTime.utc(range.to.year, range.to.month, range.to.day)
          .difference(
              DateTime.utc(range.from.year, range.from.month, range.from.day))
          .inDays;
      final swaps = [
        for (final r in target.requests) ?read.sentById[r.id],
      ];
      final results = await Future.wait([
        ds.fetchUpcoming(range.from, days),
        PendingPreviewReader.read(ds, swaps),
      ]);
      final upcoming = results[0] as List<CareSchedule>;
      final requests = results[1] as List<PreviewRequest>;
      final rows = [
        for (final d in upcoming)
          PreviewRow(
            id: d.id,
            date: d.scheduleDate,
            lane: read.perChild ? d.childId : null,
            scheduledParentId: d.scheduledParentId,
            actualParentId: d.actualParentId,
            handoffTime: d.handoffTime,
            handoffTimeBackup: d.handoffTimeBackup,
          ),
      ];
      final preview = PendingPreviewRules.apply(rows: rows, requests: requests);
      lines = PendingSummaryRules.lines(
        target: target,
        realRows: {for (final r in rows) r.id: r},
        preview: preview,
      );
      final lanes = read.perChild
          ? [for (final c in read.children) (id: c.id as int?, name: c.firstName as String?)]
          : [(id: null as int?, name: null as String?)];
      final views = [
        for (final m in read.members)
          if (!m.hasLeft && !m.isViewer)
            MemberView(
              id: m.id,
              fullName: PendingSummaryRules.firstName(m.fullName),
              colorSlot: m.colorSlot,
              isActiveMember: m.isActiveMember,
              isPendingMember: m.isPendingMember,
            ),
      ];
      final aria = [
        for (final line in lines)
          PendingSummaryRules.lineText(l, line,
                  firstNames: read.firstNames, laneNames: laneNames)
              .replaceAll('*', ''),
      ].join('; ');
      picture = PendingSummaryPicture(
        lanes: PendingSummaryRules.pictureLanes(
          weeks: weeks.weeks,
          lanes: lanes,
          preview: preview,
          requests: target.requests,
        ),
        views: views,
        moreDays: weeks.moreDays,
        requestCount: target.requests.length,
        semanticsLabel: l.format(KApp.pendingSummaryImageAria, [aria]),
      );
    } catch (_) {
      // A failed read still sends the text, from each request's own
      // proposal; only the picture is left out.
      picture = null;
    }
    final draft = PendingSummaryRules.draft(
      l,
      targetFirstName: read.firstNames[target.targetId] ?? '',
      lines: lines,
      firstNames: read.firstNames,
      laneNames: laneNames,
      deadline: PendingSummaryRules.deadline(target, FamilyTime.now()),
    );
    return (draft: draft, picture: picture);
  }
}

class _Read {
  final List<Member> members;
  final List<Child> children;
  final bool perChild;
  final List<SummaryTarget> targets;
  final Map<int, SwapRequest> sentById;
  final Map<int, String> firstNames;
  const _Read({
    required this.members,
    required this.children,
    required this.perChild,
    required this.targets,
    required this.sentById,
    required this.firstNames,
  });
}
