// F-09 — the push copy, rendered SERVER-SIDE in the recipient's language.
//
// **Why this file duplicates Dart.** In-app, a notification is rendered on the
// reader's device by `NotificationRenderer` (U-13/U-24): the row stores DATA
// (`params`) and the sentence is built from `type` + `params` in whatever
// language that reader uses. A push has no device to render on — the OS shows
// the payload as it arrives, and on iOS a data-only message is throttled and
// not guaranteed to be delivered at all. So the text must be assembled here,
// per recipient, exactly as `send-swap-email` already assembles an e-mail.
// Deno cannot call Dart, so this is a deliberate duplication, and
// `push_notification_mirror_test.dart` is the gate that keeps it honest: it
// reads THIS file and compares every string against the Dart catalog.
//
// **Why only ten types.** The `notifications` table carries ~25 types, and
// pushing all of them would mean mirroring the whole catalog for events nobody
// needs woken for. The line drawn here is: **push only what the recipient did
// not just do.** A receipt for your own action (`swap_sent`, `revert_sent`,
// `swap_approved_self`, `revert_approved_self`) reaches a person who is holding
// the phone that produced it. The F-28 family fan-out (`swap_family_info`) is
// information, not a call to action. Billing has an e-mail and a screen.
//
// F-59 (02/10/2026) moved the line for membership: someone joining, coming
// back or leaving, and a family deletion asked for, refused, withdrawn or about
// to run, used to reach the rest of the family by e-mail. E-mail is now kept
// only where nothing else can reach the reader, so these push instead — the
// wordings about SOMEONE ELSE only; the dispatcher filters the rest by `kind`.
//
// Anything outside PUSH_TYPES simply never reaches this module — the database
// trigger filters first, and `renderPush` refuses a second time, because a
// trigger shipped ahead of a function is exactly how a silent gap opens.

import { formatDateIn, formatTimeIn, type Lang } from "./i18n.ts";

/// The notification types that earn a push. Kept in sync with the database
/// trigger's own list by `push_notification_mirror_test.dart` — the trigger is
/// the cheap filter, this is the authority.
export const PUSH_TYPES: readonly string[] = [
	"auto_reminder",
	"auto_approved",
	"swap_requested",
	"swap_approved",
	"swap_rejected",
	"swap_cancelled",
	"revert_requested",
	"revert_approved",
	"revert_rejected",
	"revert_cancelled",
	// F-52. All four wordings of an aviso reach a phone. The FIRST version cut
	// three of them, because routing was by TYPE alone and a courtesy note would
	// have landed on "Para você" without being listed there. The owner sent two
	// courtesy avisos on the first real round and nothing rang: "vou atrasar 15
	// minutes" is the most common one there is. So the payload carries `kind` now
	// and both channels route on it — asking goes to "Para você", telling goes to
	// "Todas", where the row always is.
	"day_notice",
	// F-70. The family's own plan runs out (D-30, D-7) or ran out. Nobody did
	// anything, so the rule above holds: the calendar is emptying under them,
	// and the member who stopped opening the app is exactly the one a row in
	// the list never reaches. Lands on "Todas", where the row always is.
	"plan_ending",
	// F-55. The agenda's notice (to whom the creator chose — never the creator)
	// and its reminder (0/15/30/60 minutes before the start). Nobody on the
	// receiving end did anything; the reminder is the product's strongest push
	// case after the handoff ("remédio às 14h"). The creator may have said "no
	// push" for the item: the dispatcher skips that row before pg_net. Both
	// land on "Todas".
	"agenda_notice",
	"agenda_reminder",
	// F-34. An expense the reader takes part in was added, changed or deleted;
	// a settle-up waits for the reader to confirm it; the reader's settle-up
	// was answered. All land on "Todas" (the Despesas tab holds the pending
	// confirmation). Never e-mail.
	"expense_changed",
	"settlement_requested",
	"settlement_answered",
	// F-34 after the owner's validation (25/09/2026): the one who is owed
	// reminds the one who owes — no amount in the text, at most one per pair
	// per `expenses.reminder_cooldown_hours`. Lands on "Todas". Never e-mail.
	"settlement_reminder",
	// F-35. A caregiver wrote in the family chat. To every reader but the
	// author (viewers included); a reader who silenced the chat gets
	// a params.push of false and the dispatcher never calls this. Lands on
	// the Conversa tab. Never e-mail.
	"chat_message",
	// F-59. The membership notices, which used to be e-mail + in-app. Only the
	// `kind`s about someone else reach this module (the dispatcher filters the
	// rest), and none of them states a day of the plan — so they are rendered
	// before the date guard below. All land on "Todas".
	"member_joined",
	"member_returned",
	"account_deletion",
	"family_deletion",
	// F-77. The family's Premium trial ends (D-7, D-1) or ended. Nobody did
	// anything: the trial runs out under the family, and only its admins
	// can subscribe, so only they are written to. Lands on the plan page.
	"premium_trial",
	// F-80 PR 3. A family the reader's family referred paid and stayed paid, and
	// the free month was delivered. Nobody in the family did anything today.
	// States no day and names no family (params carries the kind alone),
	// so it is rendered before the date guard. Lands on the plan page.
	"referral_reward",
	// F-81. An admin changed, on their own authority, a day that is (or was)
	// the reader's — the reader did nothing, and found out by opening the
	// calendar until now. ONE per action and recipient: `single` names the day
	// and lands on it; `batch` names the first and last day and the count, and
	// lands on Relatórios → Histórico. Never e-mail.
	"day_admin_change",
	// F-101. The invitation the reader sent expired unanswered — the second
	// parent did not join, which is the activation step, and it stalled in
	// silence. ONE per invitation, to the inviter only. States no day, so it is
	// rendered before the date guard. Lands on Família, where "Compartilhar de
	// novo" makes a new link. Never e-mail (F-59).
	"invitation_expired",
	// F-112. ONE gentle nudge about an invitation, never e-mail (F-59): to the
	// inviter, invitation.founder_nudge_hours after it was created and while it
	// is open — kind `not_opened` or `opened`; or to the admins, about a pending
	// member nobody invited — kind `no_invite`. F-113: kind `declined`, to the
	// inviter, when the invitee said no. States no day, so it is rendered
	// before the date guard. Every kind lands on Família.
	"invitation_nudge",
	// F-102. A member who is not an admin met a Premium gate and asked: "Bruno
	// quer o Premium para a agenda da criança" — to the family's admins, at most
	// once per requester per day (the RPC's guard). States no day, so it is
	// rendered before the date guard. Lands on the plan page, where the
	// subscribe button is. Never e-mail (F-59).
	"premium_request",
	// F-103. An admin granted or removed the reader's admin bit — the person
	// it happened to used to find out when "Convidar" refused them. States no
	// day, so it is rendered before the date guard. Lands on "Todas". Never
	// e-mail (F-59).
	"admin_changed",
	// F-122. The child changes home: "Hoje às 18:00, Lia fica com você". To the
	// two ends of the handoff, each at the moment they chose (the eve, the
	// morning or hours before) and only if they turned it on. Once per person,
	// day and lane. Lands on the day. Never e-mail (F-59).
	"handoff_reminder",
];

/// Catalog keys, spelled exactly as `K` spells them on the Dart side. The
/// mirror test matches on these strings, so a rename that is not made in both
/// places fails the core lane rather than shipping an untranslated push.
const K = {
	titleAutoReminder: "notifRender.title.autoReminder",
	titleAutoApproved: "notifRender.title.autoApproved",
	titleSwapRequested: "notifRender.title.swapRequested",
	titleSwapApproved: "notifRender.title.swapApproved",
	titleSwapRejected: "notifRender.title.swapRejected",
	titleSwapCancelled: "notifRender.title.swapCancelled",
	titleRevertRequested: "notifRender.title.revertRequested",
	titleRevertApproved: "notifRender.title.revertApproved",
	titleRevertRejected: "notifRender.title.revertRejected",
	titleRevertCancelled: "notifRender.title.revertCancelled",

	autoReminder: "notifRender.autoReminder",
	autoReminderDeadline: "notifRender.autoReminder.deadline",
	// F-94: the eve reminder — the same type with `kind: 'eve'`.
	titleAutoReminderEve: "notifRender.title.autoReminder.eve",
	autoReminderEve: "notifRender.autoReminder.eve",
	autoApprovedRequester: "notifRender.autoApproved.requester",
	autoApprovedApprover: "notifRender.autoApproved.approver",
	swapRequestedTarget: "notifRender.swapRequested.target",
	swapRequestedRequester: "notifRender.swapRequested.requester",
	swapApprovedTarget: "notifRender.swapApproved.target",
	swapApprovedRequester: "notifRender.swapApproved.requester",
	swapRejected: "notifRender.swapRejected",
	swapCancelledByRequester: "notifRender.swapCancelled.byRequester",
	swapCancelledMemberLeft: "notifRender.swapCancelled.memberLeft",
	revertRequested: "notifRender.revertRequested",
	revertApproved: "notifRender.revertApproved",
	revertRejected: "notifRender.revertRejected",
	revertCancelled: "notifRender.revertCancelled",

	titleDayNotice: "notifRender.title.dayNotice",
	dayNoticeInfo: "notifRender.dayNotice.info",
	dayNoticePickup: "notifRender.dayNotice.pickup",
	dayNoticeKeep: "notifRender.dayNotice.keep",
	dayNoticeReasonDelay: "notifRender.dayNotice.reason.delay",
	dayNoticeReasonMedical: "notifRender.dayNotice.reason.medical",
	dayNoticeReasonTraffic: "notifRender.dayNotice.reason.traffic",
	dayNoticeReasonOther: "notifRender.dayNotice.reason.other",
	dayNoticeEtaMinutes: "notifRender.dayNotice.eta.minutes",
	dayNoticeEtaNone: "notifRender.dayNotice.eta.none",
	dayNoticeNoteSuffix: "notifRender.dayNotice.noteSuffix",
	// The two answers and the withdrawal. They were the three wordings the old
	// trigger filter hid: it never let them reach this module, so nobody noticed
	// there was no copy for them here. Dropping the filter without writing these
	// turned a silent NON-push into a silent UNRENDERABLE one.
	titleDayNoticeHelping: "notifRender.title.dayNoticeHelping",
	titleDayNoticeKeeping: "notifRender.title.dayNoticeKeeping",
	titleDayNoticeCancelled: "notifRender.title.dayNoticeCancelled",
	dayNoticeHelping: "notifRender.dayNotice.helping",
	dayNoticeKeeping: "notifRender.dayNotice.keeping",
	dayNoticeCancelled: "notifRender.dayNotice.cancelled",

	msgSuffix: "notifRender.msgSuffix",
	tagUrgent: "notifRender.tag.urgent",
	tagOverdue: "notifRender.tag.overdue",
	fbOtherCap: "notifRender.fb.otherCap",
	fbOtherThe: "notifRender.fb.otherThe",

	titlePlanEnding: "notifRender.title.planEnding",
	titlePlanEnded: "notifRender.title.planEnded",
	titleTrialEnding: "notifRender.title.trialEnding",
	titlePlanUnplanned: "notifRender.title.planUnplanned",
	titleTrialEnded: "notifRender.title.trialEnded",
	titleSubscriptionEnded: "notifRender.title.subscriptionEnded",
	titleExpenseAdded: "notifRender.title.expenseAdded",
	titleExpenseUpdated: "notifRender.title.expenseUpdated",
	titleExpenseDeleted: "notifRender.title.expenseDeleted",
	expenseAdded: "notifRender.expenseAdded",
	expenseUpdated: "notifRender.expenseUpdated",
	expenseDeleted: "notifRender.expenseDeleted",
	titleSettlementRequested: "notifRender.title.settlementRequested",
	settlementRequested: "notifRender.settlementRequested",
	titleSettlementConfirmed: "notifRender.title.settlementConfirmed",
	titleSettlementRejected: "notifRender.title.settlementRejected",
	settlementConfirmed: "notifRender.settlementConfirmed",
	settlementRejected: "notifRender.settlementRejected",
	titleSettlementReminder: "notifRender.title.settlementReminder",
	settlementReminder: "notifRender.settlementReminder",
	expenseCategorySchool: "notifRender.expenseCategory.school",
	expenseCategoryHealth: "notifRender.expenseCategory.health",
	expenseCategoryClothes: "notifRender.expenseCategory.clothes",
	expenseCategoryActivities: "notifRender.expenseCategory.activities",
	expenseCategoryFood: "notifRender.expenseCategory.food",
	expenseCategoryTransport: "notifRender.expenseCategory.transport",
	expenseCategoryOther: "notifRender.expenseCategory.other",
	titleChatMessage: "notifRender.title.chatMessage",
	chatMessage: "notifRender.chatMessage",
	chatMessageHidden: "notifRender.chatMessage.hidden",
	titleAgendaNotice: "notifRender.title.agendaNotice",
	titleAgendaReminder: "notifRender.title.agendaReminder",
	agendaNotice: "notifRender.agendaNotice",
	agendaRoutineNotice: "notifRender.agendaRoutineNotice",
	agendaReminder: "notifRender.agendaReminder",
	agendaTextSuffix: "notifRender.agendaTextSuffix",
	agendaKindSchool: "notifRender.agendaKind.school",
	agendaKindHealth: "notifRender.agendaKind.health",
	agendaKindMedicine: "notifRender.agendaKind.medicine",
	agendaKindActivity: "notifRender.agendaKind.activity",
	agendaKindFree: "notifRender.agendaKind.free",
	agendaKindNote: "notifRender.agendaKind.note",
	agendaKindOther: "notifRender.agendaKind.other",
	titleHandoffReminder: "notifRender.title.handoffReminder",
	handoffTodayAt: "notifRender.handoff.todayAt",
	handoffToday: "notifRender.handoff.today",
	handoffTomorrowAt: "notifRender.handoff.tomorrowAt",
	handoffTomorrow: "notifRender.handoff.tomorrow",
	handoffReceiveChild: "notifRender.handoff.receiveChild",
	handoffReceive: "notifRender.handoff.receive",
	handoffGiveChild: "notifRender.handoff.giveChild",
	handoffGive: "notifRender.handoff.give",
	titleHeld: "notifRender.title.held",
	held: "notifRender.held",
	planEnding: "notifRender.planEnding",
	planEnded: "notifRender.planEnded",
	trialEnding: "notifRender.trialEnding",
	planUnplanned: "notifRender.planUnplanned",
	trialEnded: "notifRender.trialEnded",
	subscriptionEnded: "notifRender.subscriptionEnded",
	titleReferralReward: "notifRender.title.referralReward",
	referralReward: "notifRender.referralReward",
	titlePremiumRequest: "notifRender.title.premiumRequest",
	premiumRequest: "notifRender.premiumRequest",
	premiumGateChat: "notifRender.premiumGate.chat",
	premiumGateChatExport: "notifRender.premiumGate.chatExport",
	premiumGateAgenda: "notifRender.premiumGate.agenda",
	premiumGateExpenses: "notifRender.premiumGate.expenses",
	premiumGatePdf: "notifRender.premiumGate.pdf",
	premiumGateCalendarExport: "notifRender.premiumGate.calendarExport",
	// F-119: the three F-114 conveniences.
	premiumGateSwapPreview: "notifRender.premiumGate.swapPreview",
	premiumGateSwapSummary: "notifRender.premiumGate.swapSummary",
	premiumGateSwapApproveAll: "notifRender.premiumGate.swapApproveAll",
	premiumGateFamily: "notifRender.premiumGate.family",
	titleDayAdminChangeSingle: "notifRender.title.dayAdminChange.single",
	titleDayAdminChangeBatch: "notifRender.title.dayAdminChange.batch",
	dayAdminChangeSingle: "notifRender.dayAdminChange.single",
	dayAdminChangeBatch: "notifRender.dayAdminChange.batch",
	// F-118: several requests approved in one action (only the requester's
	// row is pushed; the receipt and the F-28 fan-out stay in-app).
	titleSwapApprovedBatch: "notifRender.title.swapApproved.batch",
	swapApprovedBatch: "notifRender.swapApproved.batch",

	titleMemberJoined: "notifRender.title.memberJoined",
	titleInvitationExpired: "notifRender.title.invitationExpired",
	titleMemberReturned: "notifRender.title.memberReturned",
	titleMemberLeft: "notifRender.title.memberLeft",
	titleFamilyDeletionRequested: "notifRender.title.familyDeletionRequested",
	titleFamilyDeletionCancelled: "notifRender.title.familyDeletionCancelled",
	titleFamilyDeletionWithdrawn: "notifRender.title.familyDeletionWithdrawn",
	titleFamilyDeletionNear: "notifRender.title.familyDeletionNear",
	memberJoined: "notifRender.memberJoined",
	invitationExpired: "notifRender.invitationExpired",
	titleInvitationNudgeNotOpened: "notifRender.title.invitationNudgeNotOpened",
	invitationNudgeNotOpened: "notifRender.invitationNudgeNotOpened",
	titleInvitationNudgeOpened: "notifRender.title.invitationNudgeOpened",
	invitationNudgeOpened: "notifRender.invitationNudgeOpened",
	titleInvitationNudgeNoInvite: "notifRender.title.invitationNudgeNoInvite",
	invitationNudgeNoInvite: "notifRender.invitationNudgeNoInvite",
	titleInvitationNudgeDeclined: "notifRender.title.invitationNudgeDeclined",
	invitationNudgeDeclined: "notifRender.invitationNudgeDeclined",
	titleAdminGranted: "notifRender.title.adminGranted",
	titleAdminRevoked: "notifRender.title.adminRevoked",
	adminGranted: "notifRender.adminGranted",
	adminRevoked: "notifRender.adminRevoked",
	memberReturned: "notifRender.memberReturned",
	leaveOther: "notifRender.leave.other",
	famDelRequestedOther: "notifRender.famDel.requestedOther",
	famDelRefused: "notifRender.famDel.refused",
	famDelWithdrawn: "notifRender.famDel.withdrawn",
	famDelReminder: "notifRender.famDel.reminder",
} as const;

/// The strings themselves — byte-identical to `StringsPtBr`/`StringsEn` for
/// the same keys. The PT-BR side is also byte-identical to the sentence the
/// writer stored, which is the U-13 rule the Dart catalog already carries: a
/// Portuguese reader's history must never appear to change retroactively.
const STRINGS: Record<Lang, Record<string, string>> = {
	"pt-BR": {
		"notifRender.title.autoReminder": "Solicitação pendente aguardando resposta",
		"notifRender.title.autoApproved": "Solicitação aprovada automaticamente",
		"notifRender.title.swapRequested": "Nova solicitação de troca",
		"notifRender.title.swapApproved": "Troca aprovada!",
		"notifRender.title.swapRejected": "Troca recusada",
		"notifRender.title.swapCancelled": "Solicitação cancelada",
		"notifRender.title.revertRequested": "Pedido de reversão de troca",
		"notifRender.title.revertApproved": "Reversão confirmada",
		"notifRender.title.revertRejected": "Reversão recusada",
		"notifRender.title.revertCancelled": "Pedido de reversão cancelado",
		"notifRender.autoReminder": "A solicitação do dia {0} será aprovada automaticamente se não houver resposta.",
		"notifRender.autoReminder.deadline": "A solicitação do dia {0} será aprovada automaticamente se não houver resposta até {1}.",
		"notifRender.title.autoReminder.eve": "Pedido para amanhã sem resposta",
		"notifRender.autoReminder.eve": "{0} fez um pedido para amanhã, {1}, que ainda espera a sua resposta.",
		"notifRender.autoApproved.requester": "A solicitação do dia {0} foi aprovada automaticamente por falta de resposta.",
		"notifRender.autoApproved.approver": "A solicitação do dia {0} foi aprovada automaticamente. Você não respondeu dentro do prazo.",
		"notifRender.swapRequested.target": "{0} solicitou que você fique responsável pela criança no dia {1}.{2}",
		"notifRender.swapRequested.requester": "{0} solicitou ficar responsável pela criança no dia {1} no seu lugar.{2}",
		"notifRender.swapApproved.target": "{0} aceitou ficar com a criança no dia {1}.{2}",
		"notifRender.swapApproved.requester": "{0} aceitou que você fique com a criança no dia {1}.{2}",
		"notifRender.swapRejected": "{0} recusou a troca de guarda para o dia {1}.{2}",
		"notifRender.swapCancelled.byRequester": "A solicitação de troca para o dia {0} foi cancelada pelo solicitante.",
		"notifRender.swapCancelled.memberLeft": "{0} saiu da família e a solicitação de troca de {1} foi cancelada.",
		"notifRender.revertRequested": "{0} quer reverter a troca de guarda do dia {1}. Você precisa confirmar.{2}",
		"notifRender.revertApproved": "{0} confirmou a reversão da troca do dia {1}. O calendário voltou ao normal.{2}",
		"notifRender.revertRejected": "{0} recusou reverter a troca do dia {1}.{2} A troca permanece ativa.",
		"notifRender.revertCancelled": "O pedido de reversão da troca do dia {0} foi cancelado.",
		"notifRender.title.dayNotice": "Aviso de imprevisto",
		"notifRender.dayNotice.info": "{0} avisou que {1}{2}.{3}",
		"notifRender.dayNotice.pickup": "{0} avisou que {1}{2} e precisa que alguém busque a criança.{3}",
		"notifRender.dayNotice.keep": "{0} avisou que {1}{2} e precisa que alguém fique com a criança hoje.{3}",
		"notifRender.dayNotice.reason.delay": "vai atrasar",
		"notifRender.dayNotice.reason.medical": "teve um imprevisto médico",
		"notifRender.dayNotice.reason.traffic": "está preso no trânsito",
		"notifRender.dayNotice.reason.other": "teve um imprevisto",
		"notifRender.dayNotice.eta.minutes": " (cerca de {0} min)",
		"notifRender.dayNotice.eta.none": " (sem previsão)",
		"notifRender.dayNotice.noteSuffix": " \"{0}\"",
		"notifRender.title.dayNoticeHelping": "Alguém vai ajudar",
		"notifRender.title.dayNoticeKeeping": "O dia de hoje mudou de responsável",
		"notifRender.title.dayNoticeCancelled": "Aviso cancelado",
		"notifRender.dayNotice.helping": "{0} vai ajudar agora.{1}",
		"notifRender.dayNotice.keeping": "{0} vai ficar com a criança hoje. O dia de hoje passou para {0}.{1}",
		"notifRender.dayNotice.cancelled": "{0} cancelou o aviso de hoje.",
		"notifRender.msgSuffix": " Mensagem: {0}",
		"notifRender.tag.urgent": "URGENTE: ",
		"notifRender.tag.overdue": "ATRASADO: ",
		"notifRender.fb.otherCap": "Outro responsável",
		"notifRender.fb.otherThe": "O outro responsável",
		"notifRender.title.planEnding": "O planejamento termina em breve",
		"notifRender.title.planEnded": "O planejamento terminou",
		"notifRender.planEnding": "O planejamento da família vai até {0}. Planeje os próximos meses.",
		"notifRender.planEnded": "O último dia planejado foi {0}. Planeje os próximos meses no calendário.",
		"notifRender.title.trialEnding": "A avaliação Premium termina em breve",
		"notifRender.title.planUnplanned": "Falta planejar o primeiro mês",
		"notifRender.planUnplanned": "O calendário da família ainda não tem nenhum dia planejado. Comece pelo primeiro mês.",
		"notifRender.title.trialEnded": "A avaliação Premium terminou",
		"notifRender.trialEnding": "A avaliação Premium da família vai até {0}. Para continuar com o Premium depois dessa data, veja o plano.",
		"notifRender.trialEnded": "A avaliação Premium da família terminou em {0}. A família segue no plano gratuito, e o Premium pode ser assinado a qualquer momento.",
		"notifRender.title.subscriptionEnded": "O Premium da família terminou",
		"notifRender.subscriptionEnded": "O Premium da família terminou em {0}. Nada foi apagado: a família segue no plano gratuito, e o Premium pode ser assinado de novo a qualquer momento.",
		"notifRender.title.referralReward": "Um mês de Premium pela indicação",
		"notifRender.referralReward": "Uma família que vocês indicaram assinou o Premium: a sua família ganhou um mês de Premium.",
		"notifRender.title.premiumRequest": "Pedido de Premium",
		"notifRender.premiumRequest": "{0} quer o Premium para {1}.",
		"notifRender.premiumGate.chat": "escrever na Conversa",
		"notifRender.premiumGate.chatExport": "exportar a Conversa em PDF",
		"notifRender.premiumGate.agenda": "a agenda da criança",
		"notifRender.premiumGate.expenses": "as despesas",
		"notifRender.premiumGate.pdf": "o relatório em PDF",
		"notifRender.premiumGate.calendarExport": "exportar para outro calendário",
		"notifRender.premiumGate.swapPreview": "ver a prévia dos pedidos de troca",
		"notifRender.premiumGate.swapSummary": "enviar o resumo dos pedidos de troca",
		"notifRender.premiumGate.swapApproveAll": "aprovar vários pedidos de uma vez",
		"notifRender.premiumGate.family": "a família",
		"notifRender.title.dayAdminChange.single": "Dia alterado no calendário",
		"notifRender.title.dayAdminChange.batch": "Dias alterados no calendário",
		"notifRender.dayAdminChange.single": "{0} alterou o dia {1} no calendário.",
		"notifRender.dayAdminChange.batch": "{0} alterou {1} dias entre {2} e {3} no calendário.",
		"notifRender.title.swapApproved.batch": "Pedidos aprovados",
		"notifRender.swapApproved.batch": "{0} aprovou {1} pedidos seus entre {2} e {3}.{4}",
		"notifRender.title.expenseAdded": "Despesa lançada",
		"notifRender.title.expenseUpdated": "Despesa alterada",
		"notifRender.title.expenseDeleted": "Despesa apagada",
		"notifRender.expenseAdded": "{0} lançou uma despesa de {1} em {2}: {4} ({3}).",
		"notifRender.expenseUpdated": "{0} alterou uma despesa de {1} em {2}: {4} ({3}).",
		"notifRender.expenseDeleted": "{0} apagou uma despesa de {1} em {2}: {4} ({3}).",
		"notifRender.title.settlementRequested": "Confirme um acerto",
		"notifRender.settlementRequested": "{0} registrou em {1} que pagou {2} a você. Confirme em Despesas se recebeu.",
		"notifRender.title.settlementConfirmed": "Acerto confirmado",
		"notifRender.title.settlementRejected": "Acerto não confirmado",
		"notifRender.settlementConfirmed": "{0} confirmou que recebeu {1} ({2}).",
		"notifRender.settlementRejected": "{0} não confirmou que recebeu {1} ({2}).",
		"notifRender.title.settlementReminder": "Lembrete de acerto",
		"notifRender.settlementReminder": "{0} lembrou do acerto pendente entre vocês. Veja o saldo em Despesas.",
		"notifRender.expenseCategory.school": "Escola",
		"notifRender.expenseCategory.health": "Saúde",
		"notifRender.expenseCategory.clothes": "Roupas",
		"notifRender.expenseCategory.activities": "Atividades",
		"notifRender.expenseCategory.food": "Alimentação",
		"notifRender.expenseCategory.transport": "Transporte",
		"notifRender.expenseCategory.other": "Outros",
		"notifRender.title.chatMessage": "Conversa da família",
		"notifRender.chatMessage": "{0}: {1}",
		"notifRender.chatMessage.hidden": "Nova mensagem de {0} na Conversa",
		"notifRender.title.agendaNotice": "Novo na agenda",
		"notifRender.title.agendaReminder": "Lembrete da agenda",
		"notifRender.agendaNotice": "{0} adicionou à agenda de {1}: {2}.{3}",
		"notifRender.agendaRoutineNotice": "{0} criou uma rotina na agenda a partir de {1}: {2}.{3}",
		"notifRender.agendaReminder": "{0} ({1}).{2}",
		"notifRender.agendaTextSuffix": " {0}",
		"notifRender.agendaKind.school": "Escola",
		"notifRender.agendaKind.health": "Saúde",
		"notifRender.agendaKind.medicine": "Remédio",
		"notifRender.agendaKind.activity": "Atividade",
		"notifRender.agendaKind.free": "Livre",
		"notifRender.agendaKind.note": "Nota",
		"notifRender.agendaKind.other": "Outro",
		"notifRender.title.handoffReminder": "Entrega de {0}",
		"notifRender.handoff.todayAt": "Hoje às {0}",
		"notifRender.handoff.today": "Hoje",
		"notifRender.handoff.tomorrowAt": "Amanhã às {0}",
		"notifRender.handoff.tomorrow": "Amanhã",
		"notifRender.handoff.receiveChild": "{0}, {1} fica com você.",
		"notifRender.handoff.receive": "{0}, você recebe de {1}.",
		"notifRender.handoff.giveChild": "{0}, {1} vai para {2}.",
		"notifRender.handoff.give": "{0}, você entrega para {1}.",
		"notifRender.title.held": "Durante o horário de silêncio",
		"notifRender.held": "Chegaram {0} notificações. Toque para ver.",
		"notifRender.title.memberJoined": "Novo responsável na família",
		"notifRender.title.invitationExpired": "O convite expirou",
		"notifRender.title.memberReturned": "Responsável voltou à família",
		"notifRender.title.memberLeft": "Um responsável saiu",
		"notifRender.title.familyDeletionRequested": "Exclusão da família solicitada",
		"notifRender.title.familyDeletionCancelled": "Exclusão da família cancelada",
		"notifRender.title.familyDeletionWithdrawn": "Exclusão da família retirada",
		"notifRender.title.familyDeletionNear": "Exclusão da família se aproxima",
		"notifRender.memberJoined": "{0} juntou-se à família. Confira o calendário para incluí-lo no planejamento.",
		"notifRender.invitationExpired": "{0} não respondeu ao convite e o link expirou. Compartilhe de novo — um link pelo WhatsApp costuma funcionar melhor.",
		"notifRender.title.invitationNudgeNotOpened": "Que tal falar sobre o convite?",
		"notifRender.invitationNudgeNotOpened": "{0} ainda não abriu o convite para se juntar à família {1}. Para ajudar a entender o objetivo de se juntar a você no Entrelares, preparamos mensagens prontas para você mandar pelo WhatsApp.",
		"notifRender.title.invitationNudgeOpened": "O convite foi visto",
		"notifRender.invitationNudgeOpened": "{0} abriu o convite, mas ainda não se juntou a você na família {1}. Para ajudar a outra pessoa a entender a ideia do Entrelares, no que ele pode ajudar e como entrar, preparamos mensagens prontas, com o passo a passo, para você mandar pelo WhatsApp.",
		"notifRender.title.invitationNudgeNoInvite": "O convite ainda não foi enviado",
		"notifRender.invitationNudgeNoInvite": "{0} já está na família, mas ainda não recebeu o convite. Quando se sentir à vontade, mande o convite — o calendário fica pronto para quando {0} chegar.",
		"notifRender.title.invitationNudgeDeclined": "Resposta ao convite",
		"notifRender.invitationNudgeDeclined": "{0} preferiu não entrar por agora. O calendário segue funcionando com você, e você pode convidar de novo quando fizer sentido.",
		"notifRender.title.adminGranted": "Você agora é administrador(a)",
		"notifRender.title.adminRevoked": "Você deixou de ser administrador(a)",
		"notifRender.adminGranted": "{0} tornou você administrador(a) da família.",
		"notifRender.adminRevoked": "{0} removeu a sua permissão de administrador(a) da família.",
		"notifRender.memberReturned": "{0} cancelou a saída e voltou à família.",
		"notifRender.leave.other": "{0} saiu da família. Os dias futuros dessa pessoa foram liberados — verifique o calendário e reatribua o que for necessário.",
		"notifRender.famDel.requestedOther": "{0} solicitou a exclusão da família. Se ninguém recusar até {1}, TODOS os dados (calendário, histórico e contas de todos) serão apagados definitivamente. Você pode recusar em Perfil > Exclusão da família — qualquer recusa cancela a exclusão.",
		"notifRender.famDel.refused": "{0} recusou a exclusão da família. A solicitação foi encerrada e a família continua.",
		"notifRender.famDel.withdrawn": "{0} retirou a solicitação de exclusão da família. A família continua normalmente.",
		"notifRender.famDel.reminder": "A família será excluída definitivamente em {0}. Você ainda pode recusar em Perfil > Exclusão da família, ou exportar seus dados antes.",
	},
	"en": {
		"notifRender.title.autoReminder": "Pending request awaiting your reply",
		"notifRender.title.autoApproved": "Request approved automatically",
		"notifRender.title.swapRequested": "New swap request",
		"notifRender.title.swapApproved": "Swap approved!",
		"notifRender.title.swapRejected": "Swap declined",
		"notifRender.title.swapCancelled": "Request cancelled",
		"notifRender.title.revertRequested": "Swap revert request",
		"notifRender.title.revertApproved": "Revert confirmed",
		"notifRender.title.revertRejected": "Revert declined",
		"notifRender.title.revertCancelled": "Revert request cancelled",
		"notifRender.autoReminder": "The request for {0} will be approved automatically if nobody replies.",
		"notifRender.autoReminder.deadline": "The request for {0} will be approved automatically if nobody replies by {1}.",
		"notifRender.title.autoReminder.eve": "Request for tomorrow still unanswered",
		"notifRender.autoReminder.eve": "{0} made a request for tomorrow, {1}, that is still waiting for your answer.",
		"notifRender.autoApproved.requester": "The request for {0} was approved automatically for lack of a reply.",
		"notifRender.autoApproved.approver": "The request for {0} was approved automatically. You did not reply before the deadline.",
		"notifRender.swapRequested.target": "{0} asked you to be responsible for the child on {1}.{2}",
		"notifRender.swapRequested.requester": "{0} asked to be responsible for the child on {1} in your place.{2}",
		"notifRender.swapApproved.target": "{0} agreed to have the child on {1}.{2}",
		"notifRender.swapApproved.requester": "{0} agreed that you have the child on {1}.{2}",
		"notifRender.swapRejected": "{0} declined the custody swap for {1}.{2}",
		"notifRender.swapCancelled.byRequester": "The swap request for {0} was cancelled by whoever opened it.",
		"notifRender.swapCancelled.memberLeft": "{0} left the family, so the swap request for {1} was cancelled.",
		"notifRender.revertRequested": "{0} wants to revert the custody swap for {1}. You need to confirm.{2}",
		"notifRender.revertApproved": "{0} confirmed the revert of the swap for {1}. The calendar is back to normal.{2}",
		"notifRender.revertRejected": "{0} declined to revert the swap for {1}.{2} The swap stays active.",
		"notifRender.revertCancelled": "The revert request for the swap on {0} was cancelled.",
		"notifRender.title.dayNotice": "Notice about today",
		"notifRender.dayNotice.info": "{0} let you know they {1}{2}.{3}",
		"notifRender.dayNotice.pickup": "{0} let you know they {1}{2} and need someone to collect the child.{3}",
		"notifRender.dayNotice.keep": "{0} let you know they {1}{2} and need someone to keep the child today.{3}",
		"notifRender.dayNotice.reason.delay": "are running late",
		"notifRender.dayNotice.reason.medical": "have a medical emergency",
		"notifRender.dayNotice.reason.traffic": "are stuck in traffic",
		"notifRender.dayNotice.reason.other": "ran into a problem",
		"notifRender.dayNotice.eta.minutes": " (about {0} min)",
		"notifRender.dayNotice.eta.none": " (no estimate)",
		"notifRender.dayNotice.noteSuffix": " \"{0}\"",
		"notifRender.title.dayNoticeHelping": "Someone is helping",
		"notifRender.title.dayNoticeKeeping": "Today changed carer",
		"notifRender.title.dayNoticeCancelled": "Notice cancelled",
		"notifRender.dayNotice.helping": "{0} is coming to help now.{1}",
		"notifRender.dayNotice.keeping": "{0} will keep the child today. Today has moved to {0}.{1}",
		"notifRender.dayNotice.cancelled": "{0} cancelled today's notice.",
		"notifRender.msgSuffix": " Message: {0}",
		"notifRender.tag.urgent": "URGENT: ",
		"notifRender.tag.overdue": "OVERDUE: ",
		"notifRender.fb.otherCap": "Another caregiver",
		"notifRender.fb.otherThe": "The other caregiver",
		"notifRender.title.planEnding": "Your plan ends soon",
		"notifRender.title.planEnded": "Your plan has ended",
		"notifRender.planEnding": "Your family's plan runs until {0}. Plan the next months.",
		"notifRender.planEnded": "The last planned day was {0}. Plan the next months in the calendar.",
		"notifRender.title.trialEnding": "Your Premium trial ends soon",
		"notifRender.title.planUnplanned": "The first month still needs a plan",
		"notifRender.planUnplanned": "Your family's calendar has no planned day yet. Start with the first month.",
		"notifRender.title.trialEnded": "Your Premium trial has ended",
		"notifRender.trialEnding": "Your family's Premium trial runs until {0}. To keep Premium after that date, see the plan.",
		"notifRender.trialEnded": "Your family's Premium trial ended on {0}. The family stays on the free plan, and Premium can be subscribed at any time.",
		"notifRender.title.subscriptionEnded": "Your family's Premium has ended",
		"notifRender.subscriptionEnded": "Your family's Premium ended on {0}. Nothing was deleted: the family stays on the free plan, and Premium can be subscribed again at any time.",
		"notifRender.title.referralReward": "A month of Premium for your referral",
		"notifRender.referralReward": "A family you referred subscribed to Premium: your family got one month of Premium.",
		"notifRender.title.premiumRequest": "Premium request",
		"notifRender.premiumRequest": "{0} wants Premium for {1}.",
		"notifRender.premiumGate.chat": "writing in the chat",
		"notifRender.premiumGate.chatExport": "exporting the chat as PDF",
		"notifRender.premiumGate.agenda": "the child's agenda",
		"notifRender.premiumGate.expenses": "the expenses",
		"notifRender.premiumGate.pdf": "the PDF report",
		"notifRender.premiumGate.calendarExport": "exporting to another calendar",
		"notifRender.premiumGate.swapPreview": "previewing the swap requests",
		"notifRender.premiumGate.swapSummary": "sending the swap request summary",
		"notifRender.premiumGate.swapApproveAll": "approving several requests at once",
		"notifRender.premiumGate.family": "the family",
		"notifRender.title.dayAdminChange.single": "Day changed on the calendar",
		"notifRender.title.dayAdminChange.batch": "Days changed on the calendar",
		"notifRender.dayAdminChange.single": "{0} changed {1} on the calendar.",
		"notifRender.dayAdminChange.batch": "{0} changed {1} days between {2} and {3} on the calendar.",
		"notifRender.title.swapApproved.batch": "Requests approved",
		"notifRender.swapApproved.batch": "{0} approved {1} of your requests between {2} and {3}.{4}",
		"notifRender.title.expenseAdded": "Expense added",
		"notifRender.title.expenseUpdated": "Expense changed",
		"notifRender.title.expenseDeleted": "Expense deleted",
		"notifRender.expenseAdded": "{0} added an expense of {1} on {2}: {4} ({3}).",
		"notifRender.expenseUpdated": "{0} changed an expense of {1} on {2}: {4} ({3}).",
		"notifRender.expenseDeleted": "{0} deleted an expense of {1} on {2}: {4} ({3}).",
		"notifRender.title.settlementRequested": "Confirm a settle-up",
		"notifRender.settlementRequested": "{0} recorded on {1} that they paid you {2}. Confirm in Expenses whether you received it.",
		"notifRender.title.settlementConfirmed": "Settle-up confirmed",
		"notifRender.title.settlementRejected": "Settle-up not confirmed",
		"notifRender.settlementConfirmed": "{0} confirmed receiving {1} ({2}).",
		"notifRender.settlementRejected": "{0} did not confirm receiving {1} ({2}).",
		"notifRender.title.settlementReminder": "Settle-up reminder",
		"notifRender.settlementReminder": "{0} sent a reminder about the settle-up pending between you. See the balance in Expenses.",
		"notifRender.expenseCategory.school": "School",
		"notifRender.expenseCategory.health": "Health",
		"notifRender.expenseCategory.clothes": "Clothes",
		"notifRender.expenseCategory.activities": "Activities",
		"notifRender.expenseCategory.food": "Food",
		"notifRender.expenseCategory.transport": "Transport",
		"notifRender.expenseCategory.other": "Other",
		"notifRender.title.chatMessage": "Family chat",
		"notifRender.chatMessage": "{0}: {1}",
		"notifRender.chatMessage.hidden": "New message from {0} in the chat",
		"notifRender.title.agendaNotice": "New on the agenda",
		"notifRender.title.agendaReminder": "Agenda reminder",
		"notifRender.agendaNotice": "{0} added to the agenda for {1}: {2}.{3}",
		"notifRender.agendaRoutineNotice": "{0} created an agenda routine starting {1}: {2}.{3}",
		"notifRender.agendaReminder": "{0} ({1}).{2}",
		"notifRender.agendaTextSuffix": " {0}",
		"notifRender.agendaKind.school": "School",
		"notifRender.agendaKind.health": "Health",
		"notifRender.agendaKind.medicine": "Medicine",
		"notifRender.agendaKind.activity": "Activity",
		"notifRender.agendaKind.free": "Free time",
		"notifRender.agendaKind.note": "Note",
		"notifRender.agendaKind.other": "Other",
		"notifRender.title.handoffReminder": "Handover on {0}",
		"notifRender.handoff.todayAt": "Today at {0}",
		"notifRender.handoff.today": "Today",
		"notifRender.handoff.tomorrowAt": "Tomorrow at {0}",
		"notifRender.handoff.tomorrow": "Tomorrow",
		"notifRender.handoff.receiveChild": "{0}, {1} will be with you.",
		"notifRender.handoff.receive": "{0}, handover from {1} to you.",
		"notifRender.handoff.giveChild": "{0}, {1} goes to {2}.",
		"notifRender.handoff.give": "{0}, handover from you to {1}.",
		"notifRender.title.held": "During your quiet hours",
		"notifRender.held": "{0} notifications arrived. Tap to see them.",
		"notifRender.title.memberJoined": "New caregiver in the family",
		"notifRender.title.invitationExpired": "The invitation expired",
		"notifRender.title.memberReturned": "A caregiver is back",
		"notifRender.title.memberLeft": "A caregiver left",
		"notifRender.title.familyDeletionRequested": "Family deletion requested",
		"notifRender.title.familyDeletionCancelled": "Family deletion cancelled",
		"notifRender.title.familyDeletionWithdrawn": "Family deletion withdrawn",
		"notifRender.title.familyDeletionNear": "Family deletion is near",
		"notifRender.memberJoined": "{0} joined the family. Check the calendar to include them in the planning.",
		"notifRender.invitationExpired": "{0} did not answer the invitation and the link expired. Share it again — a WhatsApp link usually works best.",
		"notifRender.title.invitationNudgeNotOpened": "How about talking about the invitation?",
		"notifRender.invitationNudgeNotOpened": "{0} has not opened the invitation to join the family {1} yet. To help them understand why it is worth joining you on Entrelares, we prepared ready-made messages for you to send on WhatsApp.",
		"notifRender.title.invitationNudgeOpened": "The invitation was seen",
		"notifRender.invitationNudgeOpened": "{0} opened the invitation but has not joined you in the family {1} yet. To help them understand the idea of Entrelares, what it can help with and how to join, we prepared ready-made messages, with the steps, for you to send on WhatsApp.",
		"notifRender.title.invitationNudgeNoInvite": "The invitation has not been sent yet",
		"notifRender.invitationNudgeNoInvite": "{0} is already in the family but has not received the invitation. Whenever you feel ready, send it — the calendar will be ready for when {0} arrives.",
		"notifRender.title.invitationNudgeDeclined": "Answer to the invitation",
		"notifRender.invitationNudgeDeclined": "{0} would rather not join for now. The calendar keeps working with you, and you can invite again whenever it makes sense.",
		"notifRender.title.adminGranted": "You are now an admin",
		"notifRender.title.adminRevoked": "You are no longer an admin",
		"notifRender.adminGranted": "{0} made you an admin of the family.",
		"notifRender.adminRevoked": "{0} removed your admin permission in the family.",
		"notifRender.memberReturned": "{0} cancelled their departure and is back in the family.",
		"notifRender.leave.other": "{0} left the family. That person's future days were freed — check the calendar and reassign whatever is needed.",
		"notifRender.famDel.requestedOther": "{0} requested the deletion of the family. If nobody refuses by {1}, EVERYONE's data (calendar, history and accounts) will be permanently erased. You can refuse under Profile > Family deletion — a single refusal cancels the deletion.",
		"notifRender.famDel.refused": "{0} refused to delete the family. The request is closed and the family continues.",
		"notifRender.famDel.withdrawn": "{0} withdrew the family deletion request. The family continues normally.",
		"notifRender.famDel.reminder": "The family will be permanently deleted on {0}. You can still refuse under Profile > Family deletion, or export your data first.",
	},
};

/// `{0}`-style substitution — the same placeholder shape the Dart catalog uses,
/// so a string can be copied between the two without editing.
/// F-60: `params.deadline` is the `YYYY-MM-DDTHH:MM` wall clock of
/// `America/Sao_Paulo` that `auto_approve_expired()` computes. Split here so
/// each language positions its own preposition around the two halves.
///
/// Every component is RANGE-CHECKED, because neither `formatDateIn` nor
/// `formatTimeIn` validates: they would happily print `40/13/2026` or turn
/// `24:99` into `12:99 PM`. A deadline the reader plans around is the wrong
/// place to print whatever arrived, so anything off-shape returns null and the
/// caller sends the sentence with no instant in it.
function splitDeadline(value: string | undefined): { date: string; time: string } | null {
	if (!value) return null;
	const match = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::\d{2})?$/.exec(value);
	if (match === null) return null;
	const [y, mo, d, h, mi] = match.slice(1, 6).map(Number) as [number, number, number, number, number];
	const at = new Date(Date.UTC(y, mo - 1, d, h, mi));
	if (
		at.getUTCFullYear() !== y || at.getUTCMonth() !== mo - 1 || at.getUTCDate() !== d ||
		at.getUTCHours() !== h || at.getUTCMinutes() !== mi
	) return null;
	return { date: `${match[1]}-${match[2]}-${match[3]}`, time: `${match[4]}:${match[5]}` };
}

/// U-63: the deadline as a person says it — the twin of Dart's
/// `formatDeadline` (core `date_formats.dart`) and of SQL's
/// `pt_deadline_words`: "sábado, 10/10, à 0h" / "domingo, 11/10, às 18h30" ·
/// "Saturday, 10 Oct, at 12 AM" / "Sunday, 11 Oct, at 6:30 PM". PT-BR says "à"
/// for the singular hours (0h, 1h) and "às" for the rest.
const PT_WEEKDAYS_FULL = ["domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado"];
const EN_WEEKDAYS_FULL = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const EN_MONTHS_ABBREV = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
function formatDeadlineIn(lang: Lang, deadline: { date: string; time: string }): string {
	const [y, mo, d] = deadline.date.split("-").map(Number) as [number, number, number];
	const [h, mi] = deadline.time.split(":").map(Number) as [number, number];
	const weekday = new Date(Date.UTC(y, mo - 1, d)).getUTCDay();
	const dd = String(d).padStart(2, "0");
	const mm = String(mi).padStart(2, "0");
	if (lang === "en") {
		const h12 = h % 12 === 0 ? 12 : h % 12;
		const ampm = h < 12 ? "AM" : "PM";
		const time = mi === 0 ? `${h12} ${ampm}` : `${h12}:${mm} ${ampm}`;
		return `${EN_WEEKDAYS_FULL[weekday]}, ${dd} ${EN_MONTHS_ABBREV[mo - 1]}, at ${time}`;
	}
	const prep = h <= 1 ? "à" : "às";
	const time = mi === 0 ? `${h}h` : `${h}h${mm}`;
	return `${PT_WEEKDAYS_FULL[weekday]}, ${dd}/${String(mo).padStart(2, "0")}, ${prep} ${time}`;
}

/// F-34: "R$ 1.234,56" / "R$1,234.56" from integer cents (a string in params).
function brl(lang: Lang, raw: string | undefined): string | null {
	if (raw === undefined || !/^-?\d+$/.test(raw)) return null;
	const v = Math.abs(Number(raw));
	const whole = Math.floor(v / 100).toString();
	const frac = String(v % 100).padStart(2, "0");
	return lang === "en"
		? `R$${whole.replace(/\B(?=(\d{3})+(?!\d))/g, ",")}.${frac}`
		: `R$ ${whole.replace(/\B(?=(\d{3})+(?!\d))/g, ".")},${frac}`;
}

function fmt(lang: Lang, key: string, args: string[] = []): string {
	const template = STRINGS[lang][key] ?? STRINGS["pt-BR"][key] ?? "";
	return template.replace(/\{(\d+)\}/g, (whole, index) => args[Number(index)] ?? whole);
}

/// F-59: the pushable types that state no day of the plan.
const MEMBERSHIP_TYPES: readonly string[] = [
	"member_joined",
	"member_returned",
	"account_deletion",
	"family_deletion",
	// F-101's branch below was unreachable until F-112: the type was missing
	// here, fell to the date guard and every expiry push was dropped as
	// unrenderable. The mirror now requires every `case` of renderMembership
	// to be listed.
	"invitation_expired",
	"invitation_nudge",
];

/// F-59 — someone joined, came back or left; a family deletion was asked for,
/// refused, withdrawn or is about to run. Each `kind` the dispatcher lets
/// through has a branch; any other is a receipt for the reader's own action or
/// a future writer's shape, and gets no push, never a guess.
function renderMembership(lang: Lang, type: string, params: PushParams): PushCopy | null {
	const who = params["name"] ?? fmt(lang, K.fbOtherCap);
	const kind = params["kind"];
	switch (type) {
		case "member_joined":
			if (params["name"] === undefined) return null;
			return { title: fmt(lang, K.titleMemberJoined), body: fmt(lang, K.memberJoined, [who]) };
		// F-101: the invitation the reader sent expired unanswered. `name` is the
		// placeholder's name or the address; without it the row stays in-app.
		case "invitation_expired":
			if (params["name"] === undefined) return null;
			return { title: fmt(lang, K.titleInvitationExpired), body: fmt(lang, K.invitationExpired, [who]) };
		// F-112: the one gentle nudge. An unknown kind is a future writer's shape
		// — no push, never a guess.
		case "invitation_nudge":
			if (params["name"] === undefined) return null;
			switch (kind) {
				// F-112: both name the family the invitation joins (`family`).
				case "not_opened":
					if (params["family"] === undefined) return null;
					return { title: fmt(lang, K.titleInvitationNudgeNotOpened), body: fmt(lang, K.invitationNudgeNotOpened, [who, params["family"]]) };
				case "opened":
					if (params["family"] === undefined) return null;
					return { title: fmt(lang, K.titleInvitationNudgeOpened), body: fmt(lang, K.invitationNudgeOpened, [who, params["family"]]) };
				case "no_invite":
					return { title: fmt(lang, K.titleInvitationNudgeNoInvite), body: fmt(lang, K.invitationNudgeNoInvite, [who]) };
				// F-113: the invitee declined — to the inviter, once, no reason given.
				case "declined":
					return { title: fmt(lang, K.titleInvitationNudgeDeclined), body: fmt(lang, K.invitationNudgeDeclined, [who]) };
				default:
					return null;
			}
		case "member_returned":
			if (params["name"] === undefined) return null;
			return { title: fmt(lang, K.titleMemberReturned), body: fmt(lang, K.memberReturned, [who]) };
		case "account_deletion":
			if (kind !== "other_left") return null;
			return { title: fmt(lang, K.titleMemberLeft), body: fmt(lang, K.leaveOther, [who]) };
		case "family_deletion": {
			const isoDate = params["date"];
			const date = isoDate ? formatDateIn(lang, isoDate) : null;
			switch (kind) {
				case "requested_other":
					if (date === null) return null;
					return {
						title: fmt(lang, K.titleFamilyDeletionRequested),
						body: fmt(lang, K.famDelRequestedOther, [who, date]),
					};
				case "refused":
					return { title: fmt(lang, K.titleFamilyDeletionCancelled), body: fmt(lang, K.famDelRefused, [who]) };
				case "withdrawn":
					return { title: fmt(lang, K.titleFamilyDeletionWithdrawn), body: fmt(lang, K.famDelWithdrawn, [who]) };
				case "reminder":
					if (date === null) return null;
					return { title: fmt(lang, K.titleFamilyDeletionNear), body: fmt(lang, K.famDelReminder, [date]) };
				default:
					return null;
			}
		}
		default:
			return null;
	}
}

export interface PushCopy {
	title: string;
	body: string;
}

/// The `params` payload as it reaches us: values only, never sentences.
export type PushParams = Record<string, string | undefined>;

/// F-134: what the quiet hours held, when there is more than one — one ring and
/// a count. A single one is told as itself, by [renderPush].
export function renderHeld(lang: Lang, count: number): PushCopy {
	return { title: fmt(lang, K.titleHeld), body: fmt(lang, K.held, [String(count)]) };
}

/// Builds the notification's push copy, or `null` when it cannot be built.
///
/// **`null` means "do not push", never "push the stored sentence".** In-app,
/// an unknown type or a malformed payload falls back to the stored PT-BR text,
/// because the reader is already looking at a screen and a truthful sentence in
/// the wrong language beats a blank row. A push is the opposite situation: it
/// interrupts someone, it cannot be corrected once shown, and the same event is
/// always reachable in-app anyway. So a payload we cannot render is dropped and
/// logged — the person still gets the notification and the e-mail.
export function renderPush(
	lang: Lang,
	type: string,
	params: PushParams | null,
): PushCopy | null {
	if (!PUSH_TYPES.includes(type)) return null;
	if (params === null) return null;

	// F-59: the membership notices name a person, not a day of the plan.
	if (MEMBERSHIP_TYPES.includes(type)) return renderMembership(lang, type, params);

	// F-80 PR 3: the referral reward states no day and names no one. An
	// unknown kind is a future writer's shape — no push, never a guess.
	if (type === "referral_reward") {
		if (params["kind"] !== "granted") return null;
		return { title: fmt(lang, K.titleReferralReward), body: fmt(lang, K.referralReward) };
	}

	// F-103: an admin granted or removed the reader's admin bit. States no day.
	// An unknown kind is a future writer's shape — no push, never a guess.
	if (type === "admin_changed") {
		const name = params["name"];
		if (name === undefined) return null;
		if (params["kind"] === "granted") {
			return { title: fmt(lang, K.titleAdminGranted), body: fmt(lang, K.adminGranted, [name]) };
		}
		if (params["kind"] === "revoked") {
			return { title: fmt(lang, K.titleAdminRevoked), body: fmt(lang, K.adminRevoked, [name]) };
		}
		return null;
	}

	// F-102: a member asked the admins for Premium. States no day; `gate` is the
	// F-79 token, rendered through a closed map — an unknown one reads as the
	// generic words, never a hole.
	if (type === "premium_request") {
		if (params["kind"] !== "ask" || params["name"] === undefined) return null;
		const gate = params["gate"];
		const gateKey = gate === "chat" ? K.premiumGateChat
			: gate === "chat-export" ? K.premiumGateChatExport
			: gate === "agenda" ? K.premiumGateAgenda
			: gate === "expenses" ? K.premiumGateExpenses
			: gate === "pdf" ? K.premiumGatePdf
			: gate === "calendar-export" ? K.premiumGateCalendarExport
			: gate === "swap-preview" ? K.premiumGateSwapPreview
			: gate === "swap-summary" ? K.premiumGateSwapSummary
			: gate === "swap-approve-all" ? K.premiumGateSwapApproveAll
			: K.premiumGateFamily;
		return {
			title: fmt(lang, K.titlePremiumRequest),
			body: fmt(lang, K.premiumRequest, [params["name"], fmt(lang, gateKey)]),
		};
	}

	// F-118: several of the reader's requests approved in one action. The row
	// carries `from` and never `date` (an older Android build would read
	// `date` as ONE approved day), so it is rendered before the day rule. An
	// off-shape batch is a future writer's — no push, never a guess.
	if (type === "swap_approved" && params["kind"] === "batch") {
		const count = params["count"];
		const from = params["from"];
		const to = params["to"];
		if (!count || !/^\d+$/.test(count) || !from || !to) return null;
		const note = params["msg"];
		const child = (params["child"] ?? "").trim();
		return {
			title: fmt(lang, K.titleSwapApprovedBatch) + (child === "" ? "" : ` · ${child}`),
			body: fmt(lang, K.swapApprovedBatch, [
				params["name"] ?? fmt(lang, K.fbOtherCap),
				count,
				formatDateIn(lang, from),
				formatDateIn(lang, to),
				!note || note.trim() === "" ? "" : fmt(lang, K.msgSuffix, [note]),
			]),
		};
	}

	const isoDate = params["date"];
	const date = isoDate ? formatDateIn(lang, isoDate) : null;
	if (date === null) return null;   // every pushable type states a day

	const kind = params["kind"];
	const name = params["name"];

	// F-44 free text is the LAST placeholder of every body that accepts one.
	// Blank collapses to "", so no dangling "Mensagem:" label can render.
	const msg = params["msg"];
	const suffix = !msg || msg.trim() === "" ? "" : fmt(lang, K.msgSuffix, [msg]);

	const otherCap = () => fmt(lang, K.fbOtherCap);
	const otherThe = () => fmt(lang, K.fbOtherThe);

	let titleKey: string;
	let body: string;

	switch (type) {
		case "auto_reminder": {
			// F-94: 19:00 on the eve of the day — who asked, and the day.
			if (kind === "eve") {
				titleKey = K.titleAutoReminderEve;
				body = fmt(lang, K.autoReminderEve, [name ?? otherCap(), date]);
				break;
			}
			titleKey = K.titleAutoReminder;
			// F-60: the push says the INSTANT the request stops waiting, the
			// same one the in-app sentence and the e-mail say. A row written
			// before the item carries no `deadline` and falls back to the
			// window-free sentence — never to a number that was wrong in both
			// directions.
			const deadline = splitDeadline(params["deadline"]);
			body = deadline === null
				? fmt(lang, K.autoReminder, [date])
				: fmt(lang, K.autoReminderDeadline, [date, formatDeadlineIn(lang, deadline)]);
			break;
		}

		case "auto_approved":
			titleKey = K.titleAutoApproved;
			body = fmt(
				lang,
				params["role"] === "approver" ? K.autoApprovedApprover : K.autoApprovedRequester,
				[date],
			);
			break;

		// `proposed` is the scenario-A/B discriminator. Reading it wrong inverts
		// the request's meaning, so it gets a branch and never a default.
		case "swap_requested":
			titleKey = K.titleSwapRequested;
			body = fmt(
				lang,
				params["proposed"] === "target" ? K.swapRequestedTarget : K.swapRequestedRequester,
				[name ?? otherThe(), date, suffix],
			);
			break;

		case "swap_approved":
			titleKey = K.titleSwapApproved;
			body = fmt(
				lang,
				params["proposed"] === "target" ? K.swapApprovedTarget : K.swapApprovedRequester,
				[name ?? otherThe(), date, suffix],
			);
			break;

		case "swap_rejected":
			titleKey = K.titleSwapRejected;
			body = fmt(lang, K.swapRejected, [name ?? otherThe(), date, suffix]);
			break;

		// Two writers, one type: the swap service cancels a request, and
		// request_account_deletion cancels it BECAUSE someone left.
		case "swap_cancelled":
			titleKey = K.titleSwapCancelled;
			if (kind === "by_requester") {
				body = fmt(lang, K.swapCancelledByRequester, [date]);
			} else if (kind === "member_left") {
				body = fmt(lang, K.swapCancelledMemberLeft, [name ?? otherCap(), date]);
			} else {
				return null;   // a future `kind` — guessing one of these would state something false
			}
			break;

		case "revert_requested":
			titleKey = K.titleRevertRequested;
			body = fmt(lang, K.revertRequested, [name ?? otherThe(), date, suffix]);
			break;

		case "revert_approved":
			titleKey = K.titleRevertApproved;
			body = fmt(lang, K.revertApproved, [name ?? otherThe(), date, suffix]);
			break;

		case "revert_rejected":
			titleKey = K.titleRevertRejected;
			body = fmt(lang, K.revertRejected, [name ?? otherThe(), date, suffix]);
			break;

		case "revert_cancelled":
			titleKey = K.titleRevertCancelled;
			body = fmt(lang, K.revertCancelled, [date]);
			break;

		// F-52. The reason and the estimate are VALUES, woven into the request's
		// own template — the same composition `noticeSentence` does in Dart, which
		// is why the push and the row the reader then opens say the same thing.
		// An unknown `reason` or `request` is a FUTURE writer's, and a push that
		// cannot be built is DROPPED rather than guessed: the person still gets
		// the notification in the app.
		case "day_notice": {
			// The three wordings that are NEWS rather than a request: they carry no
			// reason and no estimate, only who acted. They are handled first, and
			// they earn a push for the same reason the aviso does — somebody is
			// waiting on an answer, and "o dia de hoje mudou de responsável" is the
			// one fact the sender must not learn late.
			const answerKey = ({
				helping: K.dayNoticeHelping,
				keeping: K.dayNoticeKeeping,
				cancelled: K.dayNoticeCancelled,
			} as Record<string, string>)[kind ?? ""];
			if (answerKey !== undefined) {
				const answerNote = params["note"];
				// `cancelled` takes no note, and its template has no {1}; passing one
				// extra argument to `fmt` is inert, so the three share one call.
				const answerSuffix = !answerNote || answerNote.trim() === ""
					? ""
					: fmt(lang, K.dayNoticeNoteSuffix, [answerNote]);
				titleKey = kind === "helping"
					? K.titleDayNoticeHelping
					: kind === "keeping"
					? K.titleDayNoticeKeeping
					: K.titleDayNoticeCancelled;
				body = fmt(lang, answerKey, [name ?? otherCap(), answerSuffix]);
				break;
			}

			const reasonKey = ({
				atraso: K.dayNoticeReasonDelay,
				medico: K.dayNoticeReasonMedical,
				transito: K.dayNoticeReasonTraffic,
				outro: K.dayNoticeReasonOther,
			} as Record<string, string>)[params["reason"] ?? ""];
			const templateKey = ({
				info: K.dayNoticeInfo,
				pickup: K.dayNoticePickup,
				keep: K.dayNoticeKeep,
			} as Record<string, string>)[kind ?? ""];
			if (reasonKey === undefined || templateKey === undefined) return null;

			const eta = params["eta"];
			// Absent is a VALUE here, not a gap: it is what tells the reader
			// nobody knows when this ends, and it is the state in which somebody
			// may offer to take the day.
			const etaClause = eta === undefined || eta === ""
				? fmt(lang, K.dayNoticeEtaNone)
				: fmt(lang, K.dayNoticeEtaMinutes, [eta]);

			// The sender's own line is QUOTED, never labelled: "Mensagem" belongs
			// to F-44 and "Observação" to the day note, and an aviso borrowing
			// either word is the blurring U-34 exists to stop.
			const noteText = params["note"];
			const noteSuffix = !noteText || noteText.trim() === ""
				? ""
				: fmt(lang, K.dayNoticeNoteSuffix, [noteText]);

			titleKey = K.titleDayNotice;
			body = fmt(lang, templateKey, [
				name ?? otherCap(),
				fmt(lang, reasonKey),
				etaClause,
				noteSuffix,
			]);
			break;
		}

		// F-70: `kind` says whether the last planned day is still ahead or past.
		// An unknown one is a future writer's shape — no push, never a guess.
		case "plan_ending":
			if (kind === "ending") {
				titleKey = K.titlePlanEnding;
				body = fmt(lang, K.planEnding, [date]);
			} else if (kind === "ended") {
				titleKey = K.titlePlanEnded;
				body = fmt(lang, K.planEnded, [date]);
			} else if (kind === "unplanned") {
				// F-78: the plan never started; the sentence states no day.
				titleKey = K.titlePlanUnplanned;
				body = fmt(lang, K.planUnplanned);
			} else {
				return null;
			}
			break;

		// F-77: the same two kinds, about the Premium trial's end.
		case "premium_trial":
			if (kind === "ending") {
				titleKey = K.titleTrialEnding;
				body = fmt(lang, K.trialEnding, [date]);
			} else if (kind === "ended") {
				titleKey = K.titleTrialEnded;
				body = fmt(lang, K.trialEnded, [date]);
			} else if (kind === "subscription_ended") {
				// F-125: a paid Premium ended (the plan column went back to free).
				titleKey = K.titleSubscriptionEnded;
				body = fmt(lang, K.subscriptionEnded, [date]);
			} else {
				return null;
			}
			break;

		// F-55. "What" is the item as the day sheet heads it (time, kind,
		// child); its own text follows as written. An unknown kind is a
		// future writer's — dropped, never guessed.
		case "agenda_notice":
		case "agenda_reminder": {
			const kindKey = ({
				school: K.agendaKindSchool,
				health: K.agendaKindHealth,
				medicine: K.agendaKindMedicine,
				activity: K.agendaKindActivity,
				free: K.agendaKindFree,
				note: K.agendaKindNote,
				other: K.agendaKindOther,
			} as Record<string, string>)[kind ?? ""];
			if (kindKey === undefined) return null;
			const time = params["time"];
			const what = [
				time ? (formatTimeIn(lang, time) ?? time) : null,
				fmt(lang, kindKey),
				params["child"] ?? null,
			].filter((x) => x !== null && x !== "").join(" · ");
			const text = !msg || msg.trim() === "" ? "" : fmt(lang, K.agendaTextSuffix, [msg]);
			if (type === "agenda_notice") {
				titleKey = K.titleAgendaNotice;
				body = fmt(
					lang,
					params["routine"] === "1" ? K.agendaRoutineNotice : K.agendaNotice,
					[name ?? otherCap(), date, what, text],
				);
			} else {
				titleKey = K.titleAgendaReminder;
				body = fmt(lang, K.agendaReminder, [what, date, text]);
			}
			break;
		}

		// F-122. The heading carries the DATE (the row outlives the day it calls
		// "Hoje"), so it is formatted here and not by the shared tail. An
		// unknown `kind` or `when` is a future writer's — no push, never a guess.
		case "handoff_reminder": {
			const when = params["when"];
			const time = params["time"] ? formatTimeIn(lang, params["time"]) : null;
			const lead = when === "today"
				? (time ? fmt(lang, K.handoffTodayAt, [time]) : fmt(lang, K.handoffToday))
				: when === "tomorrow"
				? (time ? fmt(lang, K.handoffTomorrowAt, [time]) : fmt(lang, K.handoffTomorrow))
				: null;
			if (lead === null || (kind !== "receive" && kind !== "give")) return null;
			const who = name ?? otherCap();
			const childName = (params["child_name"] ?? "").trim();
			const receives = kind === "receive";
			return {
				title: fmt(lang, K.titleHandoffReminder, [date]),
				body: childName === ""
					? fmt(lang, receives ? K.handoffReceive : K.handoffGive, [lead, who])
					: fmt(lang, receives ? K.handoffReceiveChild : K.handoffGiveChild, [lead, childName, who]),
			};
		}

		// F-34. Money travels in cents and is printed in the reader's format —
		// the twin of ExpenseRules.brl (Dart) and brl_text (SQL).
		case "expense_changed": {
			const verb = ({
				added: [K.titleExpenseAdded, K.expenseAdded],
				updated: [K.titleExpenseUpdated, K.expenseUpdated],
				deleted: [K.titleExpenseDeleted, K.expenseDeleted],
			} as Record<string, string[]>)[kind ?? ""];
			const cat = ({
				school: K.expenseCategorySchool,
				health: K.expenseCategoryHealth,
				clothes: K.expenseCategoryClothes,
				activities: K.expenseCategoryActivities,
				food: K.expenseCategoryFood,
				transport: K.expenseCategoryTransport,
				other: K.expenseCategoryOther,
			} as Record<string, string>)[params["category"] ?? ""];
			const money = brl(lang, params["amount"]);
			if (verb === undefined || cat === undefined || money === null) return null;
			titleKey = verb[0];
			body = fmt(lang, verb[1], [name ?? otherCap(), money, date, fmt(lang, cat), msg ?? ""]);
			break;
		}

		case "settlement_requested": {
			const money = brl(lang, params["amount"]);
			if (money === null) return null;
			titleKey = K.titleSettlementRequested;
			body = fmt(lang, K.settlementRequested, [name ?? otherCap(), date, money]);
			break;
		}

		case "settlement_answered": {
			const money = brl(lang, params["amount"]);
			if (money === null || (kind !== "confirmed" && kind !== "rejected")) return null;
			titleKey = kind === "confirmed" ? K.titleSettlementConfirmed : K.titleSettlementRejected;
			body = fmt(lang, kind === "confirmed" ? K.settlementConfirmed : K.settlementRejected,
				[name ?? otherCap(), money, date]);
			break;
		}

		// Who reminded — and nothing else: the amount stays inside the app.
		case "settlement_reminder": {
			titleKey = K.titleSettlementReminder;
			body = fmt(lang, K.settlementReminder, [name ?? otherCap()]);
			break;
		}

		// F-81. An admin's direct change: one day, or several with the first
		// (`date`), the last (`to`) and how many (`count`). An unknown kind or
		// an off-shape batch is a future writer's — no push, never a guess.
		case "day_admin_change": {
			if (kind === "single") {
				titleKey = K.titleDayAdminChangeSingle;
				body = fmt(lang, K.dayAdminChangeSingle, [name ?? otherCap(), date]);
			} else if (kind === "batch") {
				const count = params["count"];
				const last = params["to"];
				if (!count || !/^\d+$/.test(count) || !last) return null;
				titleKey = K.titleDayAdminChangeBatch;
				body = fmt(lang, K.dayAdminChangeBatch, [
					name ?? otherCap(),
					count,
					date,
					formatDateIn(lang, last),
				]);
			} else {
				return null;
			}
			break;
		}

		// F-35. Who wrote and the text (the server already cut it at 140).
		// S-27: the text only for a reader who turned the preview on
		// (`params.preview === "1"`); everyone else, and every row written
		// before the switch existed, reads who wrote — never what.
		case "chat_message": {
			titleKey = K.titleChatMessage;
			if (params["preview"] === "1") {
				if (msg === undefined) return null;
				body = fmt(lang, K.chatMessage, [name ?? otherCap(), msg]);
			} else {
				body = fmt(lang, K.chatMessageHidden, [name ?? otherCap()]);
			}
			break;
		}

		default:
			return null;
	}

	// The urgency prefix is CONTENT (it rides in `params.tag`) and is
	// translated; the writers' environment prefix ("[Dev] ") is a deploy-time
	// marker and is deliberately not reproduced — same rule as the in-app
	// renderer's title.
	const tag = params["tag"];
	const prefix = tag === "urgent"
		? fmt(lang, K.tagUrgent)
		: tag === "overdue"
		? fmt(lang, K.tagOverdue)
		: "";

	// F-07: a per-child plan's swap names its child after the heading, as the
	// in-app renderer's `withChild` does; `params.child` is stamped by the
	// database, so every writer carries it.
	const child = (params["child"] ?? "").trim();
	const lane = child === "" ? "" : ` · ${child}`;

	return { title: prefix + fmt(lang, titleKey) + lane, body };
}
