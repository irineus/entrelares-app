/// F-119 — the F-114 conveniences are Premium (owner, 06/12/2026).
///
/// The "como fica se aprovar" preview (F-115, with U-73's icon), the summary
/// of my pending requests (F-117, with U-73's bar icon) and "Aprovar os N
/// pedidos" (F-118) make answering easier; the swap workflow itself — asking,
/// seeing a request, approving or refusing it one by one — stays free, and so
/// do U-72's swapped-day mark and F-116's `/pendentes` link.
///
/// ONE operator key rules the three (`swap_tools.premium_only`, default on);
/// each has its OWN gate token, so the F-79 funnel and F-102's ask say which
/// of the three was wanted. A free family SEES each door, with the Premium
/// mark, and the tap opens the plan page — never the feature.
///
/// The server refuses only where there is a write: the batch approval
/// (`approve_swap_requests`). The preview and the summary are composed on the
/// device from rows the family already reads, so their gate is this one, like
/// the PDF's and the .ics export's (F-08).
library;

abstract final class SwapToolsRules {
  /// The calendar's preview icon and the "Ver no calendário como fica" doors.
  static const String previewGate = 'swap-preview';

  /// The summary's bar icon and the "Enviar resumo para {nome}" doors.
  static const String summaryGate = 'swap-summary';

  /// "Aprovar os N pedidos" on Para você.
  static const String approveAllGate = 'swap-approve-all';

  static const Set<String> gates = {previewGate, summaryGate, approveAllGate};

  /// Whether a door leads to the plan page instead of its feature.
  ///
  /// [isPremium] is null when the entitlement read FAILED: the door stays
  /// open, as the calendar's paging does ("no wrongful block") — the batch
  /// approval is the server's to refuse, and the other two only read what
  /// the family already reads.
  static bool locked({required bool premiumOnly, required bool? isPremium}) =>
      premiumOnly && isPremium == false;

  /// The plan page, carrying [gate] for the funnel and for F-102's ask
  /// (U-35: every gate navigates there).
  static String planLocation(String gate) => '/family/plan?gate=$gate';
}
