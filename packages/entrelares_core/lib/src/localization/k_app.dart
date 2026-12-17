/// U-13 (T-53 port) — keys that exist ONLY in the Flutter app, hand-written.
///
/// The main catalogs (`k.dart`, `strings_pt_br.dart`, `strings_en.dart`) are
/// GENERATED mirrors of the web app's — they must never gain a key the web
/// catalog does not have, or the re-sync tool would silently drop it. Strings
/// born in this client (the pilot's session-gate messages, the native day
/// sheet's read view) live here instead, under an `app.` prefix so the two
/// namespaces cannot collide. Same parity gates apply (localization_test).
library;

abstract final class KApp {
  // ── Session gate (pilot lessons 1.1/1.2) ──
  static const String sessionRestoredExpired = 'app.session.restoredExpired';
  static const String sessionExpired = 'app.session.expired';

  // ── Calendar screen ──
  static const String errCalendarLoad = 'app.calendar.loadError';

  // ── Day sheet (native summary — the web's editor has no read mode) ──
  static const String sheetNoResponsible = 'app.sheet.noResponsible';
  // U-25: the summary's chips. The responsible sentence and its "(trocado)"
  // suffix became pills; the planned carer and the handoff are what the grid
  // cell does NOT say, so they are the words that stayed.
  static const String sheetPlanned = 'app.sheet.planned';
  static const String sheetHandoffAt = 'app.sheet.handoffAt';
  static const String sheetNote = 'app.sheet.note';
  static const String sheetWhoQuestion = 'app.sheet.whoQuestion';
  static const String sheetSave = 'app.sheet.save';
  static const String errDaySave = 'app.sheet.saveError';

  // ── Save errors (mirrors of TranslateSaveError's inline literals, which
  //    the frozen web app never extracted) ──
  static const String errSwapPendingExists = 'app.save.swapPendingExists';
  static const String errConcurrentSaveRetry = 'app.save.concurrentRetry';

  // ── F-40 proactive hint (lote 2) — the web never warns upfront (the
  //    trigger refuses and the text propagates); this native editor explains
  //    BEFORE the attempt, so the copy mirrors the trigger's own messages ──
  static const String editorRetroBeyondFree = 'app.editor.retroBeyondFree';
  static const String editorRetroBeyondPremium =
      'app.editor.retroBeyondPremium';

  // ── Bulk edit (lote 2) — the web's "Salvando {x}/{y}..." progress label was
  //    a pre-U-13 hardcoded literal (Home.razor:2491), frozen with the Blazor
  //    app; the catalogued rule ports, the residue does not ──
  static const String bulkProgressSaving = 'app.bulk.progressSaving';

  // ── Rotation wizard (lote 2) — two validation sentences the web kept as
  //    pre-U-13 hardcoded PT literals (ScheduleWizard.razor:223/236) ──
  static const String wizErrTooFewBlocks = 'app.wiz.errTooFewBlocks';
  static const String wizErrBlockDays = 'app.wiz.errBlockDays';

  // ── 🔔 Resolver (lote 3) — the web's "Processando {x}/{y}..." progress
  //    label was a pre-U-13 hardcoded literal (Home.razor:2145), frozen with
  //    the Blazor app; same treatment as bulkProgressSaving ──
  static const String wfProgressProcessing = 'app.wf.progressProcessing';

  // ── Native affordances the web has no word for (lote 4) — the system share
  //    sheet replaces "copie o link e mande no WhatsApp" ──
  static const String commonShare = 'app.common.share';
  // U-47: the tooltip of a card's overflow menu (⋮).
  static const String commonMoreActions = 'app.common.moreActions';

  // ── Sudo S-10 (lote 4) — the outcomes `SudoService.ElevateAsync` builds
  //    itself in the web, as hardcoded PT literals; the catalogued rule ports,
  //    the residue does not. The SERVER's own message is preferred whenever the
  //    response carries one (pilot QA round 2) — these are the fallbacks ──
  static const String sudoErrCooldown = 'app.sudo.errCooldown';
  static const String sudoErrNoSession = 'app.sudo.errNoSession';
  static const String sudoErrWrongPassword = 'app.sudo.errWrongPassword';
  static const String sudoErrGeneric = 'app.sudo.errGeneric';
  static const String sudoErrConnection = 'app.sudo.errConnection';

  // ── Sudo S-21 — the gate's SECOND proof. The sheet offers BOTH to every
  //    session: production carries an account with a password and no `email`
  //    identity, so the client was never in a position to know which one a
  //    person can give. Asking is cheaper than guessing wrong ──
  static const String sudoSendCode = 'app.sudo.sendCode';
  static const String sudoSendingCode = 'app.sudo.sendingCode';
  static const String sudoCodeSentTo = 'app.sudo.codeSentTo';
  static const String sudoCodeLabel = 'app.sudo.codeLabel';
  static const String sudoUsePassword = 'app.sudo.usePassword';
  static const String sudoErrCodeShape = 'app.sudo.errCodeShape';
  static const String sudoErrCodeSend = 'app.sudo.errCodeSend';

  // ── Custom roles F-41 (lote 4) — four labels the web left as pre-U-13
  //    literals (CustomRolesPage.razor:73/86/216). Client-only strings with no
  //    server twin, so cataloguing them is a strict improvement ──
  static const String rolesCreateTitle = 'app.roles.createTitle';
  static const String rolesEditTitle = 'app.roles.editTitle';
  static const String rolesToastUpdated = 'app.roles.toastUpdated';
  static const String rolesNoEmoji = 'app.roles.noEmoji';

  // ── Profile page (lote 4) — two refusals the web left as pre-U-13 literals
  //    (ProfilePage.razor:493/652); client-only, no server twin ──
  static const String profErrNameTooShort = 'app.prof.errNameTooShort';
  static const String profErrPasswordShort = 'app.prof.errPasswordShort';

  // ── Invite form (lote 4) — the web kept the "pick a role" refusal as a
  //    pre-U-13 hardcoded PT literal (FamilyPage.razor:1311); same treatment
  //    as the wizard's, and safe to catalogue because this sentence has no
  //    server twin to stay byte-identical with (unlike CustomRoleRules') ──
  static const String inviteErrRoleRequired = 'app.invite.errRoleRequired';

  // ── Navigation shell (lote 1) — screens the later batches fill in ──
  static const String shellUnderConstructionTitle =
      'app.shell.underConstructionTitle';
  static const String shellUnderConstructionBody =
      'app.shell.underConstructionBody';

  // ── Play Billing (lote 5, T-48) — the store rail has no web counterpart by
  //    construction: the web catalog was written for a checkout that redirects
  //    to a payment page, and Play's flow is a system sheet the app only asks
  //    for. The PRICE never appears here: it comes from the Play product and
  //    is passed into K.premSubscribe* as an argument ──
  static const String storeManage = 'app.store.manage';
  static const String storeRestore = 'app.store.restore';
  static const String storeUnavailable = 'app.store.unavailable';
  static const String storePending = 'app.store.pending';
  static const String storeErrPurchase = 'app.store.errPurchase';
  static const String storeToastActive = 'app.store.toastActive';

  // ── F-57 social login — strings born in this client: the web app never had
  //    an OAuth button, an onboarding screen or a password-less profile ──
  static const String authGoogle = 'app.auth.google';
  static const String authGoogleErr = 'app.auth.googleErr';
  static const String onbFounderTitle = 'app.onb.founderTitle';
  static const String onbFounderSubtitle = 'app.onb.founderSubtitle';
  static const String onbFounderCta = 'app.onb.founderCta';
  static const String onbClaimCta = 'app.onb.claimCta';
  static const String onbSubmitting = 'app.onb.submitting';
  static const String onbSwitchAccount = 'app.onb.switchAccount';
  static const String onbSignedInAs = 'app.onb.signedInAs';
  static const String onbErrGeneric = 'app.onb.errGeneric';

  // ── U-44 — the founder's sign-up in two steps, and the role picker both
  //    sign-up screens share: a shortlist of chips plus "Outro…" ──
  static const String signupStep = 'app.signup.step';
  static const String signupStepAccount = 'app.signup.stepAccount';
  static const String signupStepFamily = 'app.signup.stepFamily';
  static const String signupContinue = 'app.signup.continue';
  static const String signupBack = 'app.signup.back';
  static const String roleOther = 'app.role.other';
  static const String roleOtherTitle = 'app.role.otherTitle';
  static const String profLoginMethod = 'app.prof.loginMethod';
  static const String profLoginMethodGoogle = 'app.prof.loginMethodGoogle';
  static const String profLoginMethodNote = 'app.prof.loginMethodNote';

  // ── U-30 — the account lists EVERY door it has, not just the one that
  //    happens to have a form. A Google sign-in with the address of a
  //    password account links the two (F-57), and the screen said nothing ──
  static const String profLoginMethodsIntro = 'app.prof.loginMethodsIntro';
  static const String profLoginMethodPassword = 'app.prof.loginMethodPassword';
  static const String profLoginMethodPasswordNote =
      'app.prof.loginMethodPasswordNote';
  static const String profLoginMethodGoogleLinkedNote =
      'app.prof.loginMethodGoogleLinkedNote';
  // U-50: the Google row while the server has not said whether a password
  // exists — only what is true either way.
  static const String profLoginMethodGoogleNeutralNote =
      'app.prof.loginMethodGoogleNeutralNote';
  static const String profLoginMethodOther = 'app.prof.loginMethodOther';
  static const String profLoginMethodOtherNote = 'app.prof.loginMethodOtherNote';

  // ── U-21 — the profile is read at rest and edited in a sheet. The pencil
  //    on Dados needs a name of its own (the e-mail and password pencils
  //    reuse the action labels the page already had), and the Senha card
  //    needs one line to stand in for the form it no longer shows ──
  static const String profEditData = 'app.prof.editData';
  static const String profPasswordSummary = 'app.prof.passwordSummary';
  // ── F-66: a first password on a Google-only account ──
  static const String profSetPasswordAction = 'app.prof.setPasswordAction';
  static const String profSetPasswordTitle = 'app.prof.setPasswordTitle';
  static const String profSetPasswordLead = 'app.prof.setPasswordLead';
  static const String profSetPasswordDone = 'app.prof.setPasswordDone';

  // ── F-09 push (the Notificações control) ──
  static const String pushTitle = 'app.push.title';
  static const String pushHintOff = 'app.push.hintOff';
  static const String pushHintOn = 'app.push.hintOn';
  static const String pushHintUnsupported = 'app.push.hintUnsupported';
  // ── U-54 — the one next step for a device without push (PushNudgeRules).
  //    The iPhone lines state Apple's CONDITION (a web app receives
  //    notifications only from the Home Screen — Apple's own guide, below),
  //    never that our delivery works there: T-75 measures that. The re-allow
  //    paths were read on 21/09/2026 from each vendor's own guide:
  //    support.apple.com/pt-br/guide/iphone/iph7c3d96bab/ios (iOS 27/26),
  //    support.google.com/android/answer/9079661 and
  //    support.google.com/chrome/answer/3220216. Re-check there first. ──
  static const String pushHintInstallIos = 'app.push.hintInstallIos';
  static const String pushInstallHow = 'app.push.installHow';
  static const String pushHintNeedsSafari = 'app.push.hintNeedsSafari';
  static const String pushHintReallowApp = 'app.push.hintReallowApp';
  static const String pushHintReallowIos = 'app.push.hintReallowIos';
  static const String pushHintReallowBrowser = 'app.push.hintReallowBrowser';
  static const String pushHintUnsupportedHere = 'app.push.hintUnsupportedHere';
  static const String pushEnable = 'app.push.enable';
  // ── F-59 — the strip under the Hoje card that points to Notificações for
  //    a device without push, now that most notices left e-mail. ──
  static const String pushTodayMessage = 'app.push.todayMessage';
  static const String pushTodayAction = 'app.push.todayAction';
  static const String pushTodayDismiss = 'app.push.todayDismiss';
  static const String pushDisable = 'app.push.disable';
  /// U-43: the app-bar icon that replaces the card once push is on — its
  /// tooltip is also the name a screen reader gives the button.
  static const String pushStatusOnTooltip = 'app.push.statusOnTooltip';
  static const String pushToastOn = 'app.push.toastOn';
  static const String pushToastOff = 'app.push.toastOff';
  static const String pushErrEnable = 'app.push.errEnable';
  /// U-61: the Hoje card of a family with no plan at all points at the
  /// wizard (`showPlanNudge`) — the founder's first step, where the F-31
  /// invite nudge used to stand.
  static const String cardPlanTitle = 'app.card.plan.title';
  static const String cardPlanHint = 'app.card.plan.hint';
  static const String cardPlanAction = 'app.card.plan.action';
  /// U-61: the optional child's first name on the founder's step 2 (and the
  /// Google onboarding), and the sentences that say the name where they said
  /// "a criança" when the family has exactly one child.
  static const String registerChildName = 'app.register.childName';
  static const String registerChildNameHint = 'app.register.childNameHint';
  static const String tourTodayTitleNamed = 'app.tour.todayTitleNamed';
  static const String swapAskKeepNamed = 'app.swap.askKeepNamed';
  static const String swapAskTakeNamed = 'app.swap.askTakeNamed';
  static const String noticeRequestPickupNamed = 'app.notice.requestPickupNamed';
  static const String noticeRequestKeepNamed = 'app.notice.requestKeepNamed';
  static const String noticeMinePickupNamed = 'app.notice.minePickupNamed';
  static const String noticeMineKeepNamed = 'app.notice.mineKeepNamed';
  /// F-101: the invitation card's state when the e-mail did not leave, the
  /// expired card's one action, the second-family sentence (inviter and
  /// invitee sides).
  static const String famInviteEmailUnsentBadge = 'app.fam.inviteEmailUnsentBadge';
  static const String famInviteEmailUnsentHint = 'app.fam.inviteEmailUnsentHint';
  static const String famShareAgain = 'app.fam.shareAgain';
  // F-112: the "help them understand the invitation" sheet and its doors.
  static const String inviteHelpTitle = 'app.inviteHelp.title';
  static const String inviteHelpTitleNamed = 'app.inviteHelp.titleNamed';
  static const String inviteHelpIntro = 'app.inviteHelp.intro';
  // U-70 follow-up (owner, 03/12/2026): an invitation that already left by
  // e-mail says so first; the composer is an offer, never the next screen.
  static const String inviteMailedTitle = 'app.inviteMailed.title';
  static const String inviteMailedTo = 'app.inviteMailed.to';
  static const String inviteMailedAlso = 'app.inviteMailed.also';
  static const String inviteMailedShare = 'app.inviteMailed.share';
  static const String inviteMailedLater = 'app.inviteMailed.later';
  static const String inviteHelpMessageLabel = 'app.inviteHelp.messageLabel';
  static const String inviteHelpLinkNote = 'app.inviteHelp.linkNote';
  static const String inviteHelpChipShort = 'app.inviteHelp.chip.short';
  static const String inviteHelpChipExplain = 'app.inviteHelp.chip.explain';
  static const String inviteHelpChipChild = 'app.inviteHelp.chip.child';
  static const String inviteHelpChipSteps = 'app.inviteHelp.chip.steps';
  static const String inviteHelpHello = 'app.inviteHelp.hello';
  static const String inviteHelpHelloAnon = 'app.inviteHelp.helloAnon';
  static const String inviteHelpWhatsApp = 'app.inviteHelp.whatsApp';
  static const String inviteHelpCopy = 'app.inviteHelp.copy';
  static const String inviteHelpCopied = 'app.inviteHelp.copied';
  static const String inviteHelpMsgShort = 'app.inviteHelp.msg.short';
  static const String inviteHelpMsgShortNoChild = 'app.inviteHelp.msg.shortNoChild';
  static const String inviteHelpMsgExplain = 'app.inviteHelp.msg.explain';
  static const String inviteHelpMsgExplainNoChild = 'app.inviteHelp.msg.explainNoChild';
  static const String inviteHelpMsgChild = 'app.inviteHelp.msg.child';
  static const String inviteHelpMsgChildNoChild = 'app.inviteHelp.msg.childNoChild';
  static const String inviteHelpMsgSteps = 'app.inviteHelp.msg.steps';
  static const String inviteHelpMsgStepsNoChild = 'app.inviteHelp.msg.stepsNoChild';
  static const String inviteHelpImageToggle = 'app.inviteHelp.imageToggle';
  // U-73: both composers' buttons follow the picture toggle.
  static const String shareWithImage = 'app.share.withImage';
  static const String shareTextOnlyWhatsApp = 'app.share.textOnlyWhatsApp';
  static const String shareImageDropped = 'app.share.imageDropped';
  static const String inviteHelpImageNote = 'app.inviteHelp.imageNote';
  static const String inviteHelpImageTitle = 'app.inviteHelp.imageTitle';
  static const String inviteHelpImageTitleNoChild = 'app.inviteHelp.imageTitleNoChild';
  static const String inviteHelpImageRange = 'app.inviteHelp.imageRange';
  static const String inviteHelpImageUnplanned = 'app.inviteHelp.imageUnplanned';
  static const String inviteHelpImageFooter = 'app.inviteHelp.imageFooter';
  static const String inviteTipsTitle = 'app.inviteTips.title';
  static const String inviteTipPlanFirst = 'app.inviteTips.planFirst';
  static const String inviteTipTalkFirst = 'app.inviteTips.talkFirst';
  static const String inviteTipChild = 'app.inviteTips.child';
  static const String inviteTipChildNoName = 'app.inviteTips.childNoName';
  static const String inviteTipFree = 'app.inviteTips.free';
  static const String inviteTipTime = 'app.inviteTips.time';
  static const String inviteTipIfNot = 'app.inviteTips.ifNot';
  static const String famInviteHelpMenu = 'app.fam.inviteHelpMenu';
  static const String notifInviteHelpAction = 'app.notif.inviteHelpAction';
  static const String notifSendInviteAction = 'app.notif.sendInviteAction';
  static const String famShareInvite = 'app.fam.shareInvite';
  static const String famInviteByEmail = 'app.fam.inviteByEmail';
  static const String famInviteLinkLabel = 'app.fam.inviteLinkLabel';
  static const String famInviteLinkBadge = 'app.fam.inviteLinkBadge';
  static const String famInviteLinkHint = 'app.fam.inviteLinkHint';
  static const String famNoInviteBadge = 'app.fam.noInviteBadge';
  static const String famNoInviteHint = 'app.fam.noInviteHint';
  static const String famAddAndShare = 'app.fam.addAndShare';
  static const String famInviteEmailOptionalLink = 'app.fam.inviteEmailOptionalLink';
  static const String famInviteEmailTaken = 'app.fam.inviteEmailTaken';
  static const String registerMigrationOtherEmail = 'app.register.migrationOtherEmail';
  /// F-102: the plan page for a member who is not an admin — who can
  /// subscribe, by name, and the one thing they can do about it.
  static const String premAdminNamedOne = 'app.prem.adminNamedOne';
  static const String premAdminNamedMany = 'app.prem.adminNamedMany';
  static const String premAskAdmin = 'app.prem.askAdmin';
  static const String premAskAdmins = 'app.prem.askAdmins';
  static const String premAskAdminSent = 'app.prem.askAdminSent';
  /// U-63: a day with NO handoff time is anchored at 00:00, so its request
  /// read "ATRASADO — o horário de entrega já passou" at 00:01 — a time that
  /// never existed. The state is said as what it is: the day has started.
  static const String frozenDayStarted = 'app.frozen.dayStarted';
  static const String calDayStartedAwaitingYou = 'app.cal.dayStartedAwaitingYou';
  static const String notifTagDayStartedShort = 'app.notif.tagDayStartedShort';

  // ── F-56 pending member (invited, not yet joined) ──
  static const String famPendingBadge = 'app.fam.pendingBadge';
  static const String famPendingHint = 'app.fam.pendingHint';
  static const String famInviteName = 'app.fam.inviteName';
  static const String famInviteNameHint = 'app.fam.inviteNameHint';
  static const String famInviteEmailOptional = 'app.fam.inviteEmailOptional';
  static const String famAddWithoutInvite = 'app.fam.addWithoutInvite';
  static const String famPendingAdded = 'app.fam.pendingAdded';
  static const String famPendingInvite = 'app.fam.pendingInvite';
  static const String famPendingInviteTitle = 'app.fam.pendingInviteTitle';
  static const String famPendingRemove = 'app.fam.pendingRemove';
  static const String famPendingRemoveConfirm = 'app.fam.pendingRemoveConfirm';
  static const String famPendingRemoved = 'app.fam.pendingRemoved';
  // U-47: the two questions a roster card asks before a destructive move.
  static const String famPendingRemoveTitle = 'app.fam.pendingRemoveTitle';
  static const String famRevokeTitle = 'app.fam.revokeTitle';
  static const String famRevokeConfirm = 'app.fam.revokeConfirm';
  // ── F-62 legacy invitation → placeholder ("Adicionar ao calendário") ──
  static const String famAttachInvite = 'app.fam.attachInvite';
  static const String famAttachTitle = 'app.fam.attachTitle';
  static const String famAttachHint = 'app.fam.attachHint';
  static const String famAttached = 'app.fam.attached';
  static const String inviteErrNameRequired = 'app.invite.errNameRequired';
  // F-137: the solo family's one question.
  static const String soloCarerLabel = 'app.solo.carer';
  static const String soloCarerHint = 'app.solo.carerHint';
  static const String soloMarkSwapped = 'app.solo.markSwapped';
  static const String soloMarkSwappedHint = 'app.solo.markSwappedHint';
  static const String soloBulkCarerLabel = 'app.solo.bulkCarer';
  static const String soloBulkKeep = 'app.solo.bulkKeep';
  static const String soloBulkMarkSwapped = 'app.solo.bulkMarkSwapped';
  static const String soloBulkMarkSwappedHint = 'app.solo.bulkMarkSwappedHint';
  static const String soloWizReplaceHint = 'app.solo.wizReplaceHint';
  static const String soloClearMonthBodyOne = 'app.solo.clearMonthBodyOne';
  static const String soloClearMonthBodyMany = 'app.solo.clearMonthBodyMany';
  static const String sheetSwapUnavailablePending =
      'app.sheet.swapUnavailablePending';
  static const String calMemberPending = 'app.cal.memberPending';
  static const String onbStepInviteHintPending =
      'app.onbStep.invite.hintPending';
  static const String auditActionPendingAdded = 'app.audit.pendingAdded';
  static const String auditActionPendingRemoved = 'app.audit.pendingRemoved';
  static const String auditActionPendingClaimed = 'app.audit.pendingClaimed';

  // ── T-65 web→app handoff. Shown ONLY on the web channel, and only when the
  //    browser confirms the Play app is on this device. ──
  static const String handoffBanner = 'app.handoff.banner';
  static const String handoffOpen = 'app.handoff.open';
  static const String handoffDismiss = 'app.handoff.dismiss';

  // ── F-72 install invitation — the other half of T-65: shown ONLY on the web
  //    channel, on Android, when the browser answered and did NOT list the
  //    Play app. Never beside the handoff above (installed vs not installed). ──
  static const String playInviteBanner = 'app.playInvite.banner';
  static const String playInviteOpen = 'app.playInvite.open';
  static const String playInviteDismiss = 'app.playInvite.dismiss';

  // ── U-51 iPhone install hint. Shown ONLY on the web channel, in Safari on
  //    an iPhone or iPad that has not added the app to the Home Screen. The
  //    two steps mirror the landing's L-19 guide, which was checked against
  //    Apple's own iOS 26 guide on 11/09/2026
  //    (support.apple.com/pt-br/guide/iphone/iph42ab2f3a7/ios): the Share
  //    button is not always in view, the list must be SCROLLED, and the flow
  //    ends on "Adicionar". U-54 (21/09/2026) re-read Apple's current guide,
  //    iOS 27 and 26 alike (support.apple.com/pt-br/guide/iphone/iphea86e5236/ios):
  //    before "Adicionar" it now says to turn on "Abrir como App da Web" —
  //    without it the icon opens Safari, not the standalone app, and there is
  //    no push. Re-check there before changing a word. ──
  static const String installHintBanner = 'app.installHint.banner';
  static const String installHintHow = 'app.installHint.how';
  static const String installHintDismiss = 'app.installHint.dismiss';
  static const String installHintTitle = 'app.installHint.title';
  static const String installHintSubtitle = 'app.installHint.subtitle';
  static const String installHintStepShare = 'app.installHint.stepShare';
  static const String installHintStepAdd = 'app.installHint.stepAdd';
  static const String installHintNote = 'app.installHint.note';

  // ── T-18 offline strip. Says how OLD what is on screen is, never just
  //    "offline" — an undated old plan reads as the current one. ──
  static const String offlineStrip = 'app.offline.strip';
  static const String offlineStripNoData = 'app.offline.stripNoData';
  static const String offlineMonthNotLoaded = 'app.offline.monthNotLoaded';
  static const String offlineWriteBlocked = 'app.offline.writeBlocked';

  // ── U-35 Família split: the roster's three navigation rows and the pages
  //    behind them. Row TITLES reuse what already names the thing (the
  //    danger zone's `K.famDelReqTitle`); these are the words the split added.
  static const String famPlanRow = 'app.fam.planRow';

  // F-68 — Help & contact.
  static const String helpTitle = 'app.help.title';
  static const String helpProfileRowSub = 'app.help.profileRowSub';
  static const String helpLoginLink = 'app.help.loginLink';
  static const String helpIntro = 'app.help.intro';
  static const String helpCategoryLabel = 'app.help.categoryLabel';
  static const String helpCatQuestion = 'app.help.cat.question';
  static const String helpCatProblem = 'app.help.cat.problem';
  static const String helpCatSuggestion = 'app.help.cat.suggestion';
  static const String helpCatPrivacy = 'app.help.cat.privacy';
  static const String helpCatOther = 'app.help.cat.other';
  static const String helpMessageLabel = 'app.help.messageLabel';
  static const String helpMessageHint = 'app.help.messageHint';
  static const String helpMessageTooShort = 'app.help.messageTooShort';
  static const String helpEmailLabel = 'app.help.emailLabel';
  static const String helpEmailInvalid = 'app.help.emailInvalid';
  static const String helpReplyTo = 'app.help.replyTo';
  static const String helpDiagLabel = 'app.help.diagLabel';
  static const String helpDiagHelper = 'app.help.diagHelper';
  static const String helpDiagPreview = 'app.help.diagPreview';
  static const String helpDiagVersion = 'app.help.diag.version';
  static const String helpDiagChannel = 'app.help.diag.channel';
  static const String helpDiagPlatform = 'app.help.diag.platform';
  static const String helpDiagLanguage = 'app.help.diag.language';
  static const String helpDiagRoute = 'app.help.diag.route';
  static const String helpSend = 'app.help.send';
  static const String helpSentTitle = 'app.help.sentTitle';
  static const String helpSentBody = 'app.help.sentBody';
  static const String helpBack = 'app.help.back';
  static const String helpErrRateLimited = 'app.help.err.rateLimited';
  static const String helpErrSendFailed = 'app.help.err.sendFailed';
  static const String helpErrOffline = 'app.help.err.offline';
  static const String helpErrFailed = 'app.help.err.failed';
  static const String helpMailtoLead = 'app.help.mailtoLead';
  static const String famPlanRowFree = 'app.fam.planRowFree';
  static const String famPlanRowTrialOne = 'app.fam.planRowTrialOne';
  static const String famPlanRowTrialMany = 'app.fam.planRowTrialMany';
  static const String famPlanRowPremiumUntil = 'app.fam.planRowPremiumUntil';
  static const String famPlanRowPremium = 'app.fam.planRowPremium';
  static const String famAdminRow = 'app.fam.adminRow';
  static const String famAdminRowOn = 'app.fam.adminRowOn';
  static const String famAdminRowOff = 'app.fam.adminRowOff';
  static const String famDelReqUnavailable = 'app.fam.delReqUnavailable';

  // ── U-12 appearance: the reader's own theme, beside the language on the
  //    profile page. The three labels are deliberately ONE WORD each — the
  //    card's prose ("sempre claro", "seguir o sistema") does not fit a
  //    segmented control at the 1.3× scale U-48 measures every screen at, and
  //    U-34's defect was exactly a label breaking mid-word there. The hint
  //    carries what the short words drop. ──
  static const String appearanceLabel = 'app.appearance.label';
  static const String appearanceHint = 'app.appearance.hint';
  static const String appearanceAriaLabel = 'app.appearance.ariaLabel';
  static const String appearanceLight = 'app.appearance.light';
  static const String appearanceDark = 'app.appearance.dark';
  static const String appearanceSystem = 'app.appearance.system';

  // ── F-52 aviso de imprevisto ──
  // "Aviso" is the third term beside Observação do dia and Mensagem, and
  // `vocabulary_test` now pins the word to the keys below and nowhere else.
  //
  // **Every choice states its consequence** (owner, 18/09/2026). The three
  // requests do visibly different things — one asks nothing, one asks for help
  // now, and one puts TODAY on offer — and the third can hand the day to
  // whoever answers, with no second confirmation from the sender. A person
  // cannot consent to that by reading a four-word label, so each request
  // carries a sentence saying what will happen, shown beside the choice and
  // not hidden behind a tooltip or a help page.
  static const String noticeAction = 'app.notice.action';
  static const String noticeTitle = 'app.notice.title';
  static const String noticeSubtitle = 'app.notice.subtitle';
  static const String noticeReasonLabel = 'app.notice.reasonLabel';
  static const String noticeReasonDelay = 'app.notice.reason.delay';
  static const String noticeReasonMedical = 'app.notice.reason.medical';
  static const String noticeReasonTraffic = 'app.notice.reason.traffic';
  static const String noticeReasonOther = 'app.notice.reason.other';
  static const String noticeEtaLabel = 'app.notice.etaLabel';
  static const String noticeEtaMinutes = 'app.notice.eta.minutes';
  static const String noticeEtaNone = 'app.notice.eta.none';
  static const String noticeRequestLabel = 'app.notice.requestLabel';
  static const String noticeRequestInfo = 'app.notice.request.info';
  static const String noticeRequestPickup = 'app.notice.request.pickup';
  static const String noticeRequestKeep = 'app.notice.request.keep';
  static const String noticeConsequenceInfo = 'app.notice.consequence.info';
  static const String noticeConsequencePickup = 'app.notice.consequence.pickup';
  static const String noticeConsequenceKeep = 'app.notice.consequence.keep';
  static const String noticeConsequenceKeepClearsEta = 'app.notice.consequence.keepClearsEta';
  static const String noticeConsequenceKeepNotMyDay = 'app.notice.consequence.keepNotMyDay';
  static const String noticeNoteLabel = 'app.notice.noteLabel';
  static const String noticeNoteHint = 'app.notice.noteHint';
  static const String noticeSend = 'app.notice.send';
  static const String noticeCapHint = 'app.notice.capHint';
  static const String noticeCapReached = 'app.notice.capReached';
  static const String noticeSent = 'app.notice.sent';
  static const String noticeErrSend = 'app.notice.errSend';
  static const String noticeCancel = 'app.notice.cancel';
  static const String noticeCancelConfirm = 'app.notice.cancelConfirm';
  static const String noticeCancelKeep = 'app.notice.cancelKeep';
  static const String noticeCancelled = 'app.notice.cancelled';
  static const String noticeErrCancel = 'app.notice.errCancel';

  // ── F-52 PR 2: answering ──
  // The same rule as the requests, from the other side: each answer SAYS what
  // it will do. "Vou ficar com a criança hoje" is the only tap in this product
  // that moves a day with no second confirmation from anyone, so the sentence
  // under it names the swap, says it is already approved, and says where it
  // will be readable afterwards.
  static const String noticeAnswerTitle = 'app.notice.answer.title';
  static const String noticeAnswerHelping = 'app.notice.answer.helping';
  static const String noticeAnswerKeeping = 'app.notice.answer.keeping';
  static const String noticeAnswerHelpingWhat = 'app.notice.answer.helpingWhat';
  static const String noticeAnswerKeepingWhat = 'app.notice.answer.keepingWhat';
  static const String noticeAnswerNoteLabel = 'app.notice.answer.noteLabel';
  static const String noticeAnswerNoteHint = 'app.notice.answer.noteHint';
  static const String noticeAnswerSend = 'app.notice.answer.send';
  static const String noticeAnsweredHelping = 'app.notice.answeredHelping';
  static const String noticeAnsweredKeeping = 'app.notice.answeredKeeping';
  static const String noticeErrAnswer = 'app.notice.errAnswer';

  // ── F-67 Part B: the admin mode offered where it is needed ──
  // One sentence per place an ADMIN with the mode off reaches for something
  // only the mode allows (`AdminModeAction`); each names the action, so the
  // question is never a generic "are you sure". The past-day one also says
  // what the F-61 record will print, so the plan editor is not used to tell a
  // story.
  static const String adminOfferEditPastDay = 'app.adminOffer.editPastDay';
  static const String adminOfferClearDay = 'app.adminOffer.clearDay';
  static const String adminOfferChangePlanned =
      'app.adminOffer.changePlanned';
  static const String adminOfferBulkClear = 'app.adminOffer.bulkClear';
  static const String adminOfferBulkOverwrite =
      'app.adminOffer.bulkOverwrite';
  static const String adminOfferWizardReplace =
      'app.adminOffer.wizardReplace';
  static const String adminOfferClearMonth = 'app.adminOffer.clearMonth';
  static const String adminOfferHow = 'app.adminOffer.how';
  static const String adminOfferCorrectPlan = 'app.adminOffer.correctPlan';
  static const String adminOfferBulkBanner = 'app.adminOffer.bulkBanner';

  // ── F-67 Part A: the relato do dia ──
  // "Relato" is this item's word (owner, 21/09/2026): Histórico is the audit
  // trail, Observação the plan note, Aviso the F-52 notice, Mensagem the swap
  // message. Every sentence about a relato is a dated fact — the F-61 rule.
  static const String dayAccountErrEmpty = 'app.dayAccount.errEmpty';
  static const String dayAccountErrTooLong = 'app.dayAccount.errTooLong';
  static const String dayAccountByline = 'app.dayAccount.byline';
  static const String dayAccountCorrected = 'app.dayAccount.corrected';
  static const String dayAccountSection = 'app.dayAccount.section';
  static const String dayAccountAction = 'app.dayAccount.action';
  static const String dayAccountFieldLabel = 'app.dayAccount.fieldLabel';
  static const String dayAccountFieldHint = 'app.dayAccount.fieldHint';
  static const String dayAccountAppendOnly = 'app.dayAccount.appendOnly';
  static const String dayAccountSave = 'app.dayAccount.save';
  static const String dayAccountCorrect = 'app.dayAccount.correct';
  static const String dayAccountCorrecting = 'app.dayAccount.correcting';
  static const String dayAccountOutOfWindow = 'app.dayAccount.outOfWindow';
  static const String dayAccountCapLeftOne = 'app.dayAccount.capLeftOne';
  static const String dayAccountCapLeftMany = 'app.dayAccount.capLeftMany';
  static const String dayAccountCapReached = 'app.dayAccount.capReached';
  static const String dayAccountSaved = 'app.dayAccount.saved';
  static const String dayAccountErrSave = 'app.dayAccount.errSave';
  static const String dayAccountErrLoad = 'app.dayAccount.errLoad';
  // ── F-76: search the Histórico (the kind labels keep their words'
  //    addresses — relato, aviso, agenda — per vocabulary_test) ──
  static const String historySearchLabel = 'app.history.searchLabel';
  static const String historySearchHint = 'app.history.searchHint';
  static const String historySearchAction = 'app.history.searchAction';
  static const String historySearchClear = 'app.history.searchClear';
  static const String historySearchEmpty = 'app.history.searchEmpty';
  static const String historySearchCountOne = 'app.history.searchCountOne';
  static const String historySearchCountMany = 'app.history.searchCountMany';
  static const String historySearchError = 'app.history.searchError';
  static const String historySearchKindSwapMessage = 'app.history.searchKindSwapMessage';
  static const String historySearchKindSwapNote = 'app.history.searchKindSwapNote';
  static const String historySearchByline = 'app.history.searchByline';
  static const String dayAccountSearchKind = 'app.dayAccount.searchKind';
  static const String dayAccountSearchKindReply = 'app.dayAccount.searchKindReply';
  static const String noticeSearchKind = 'app.notice.searchKind';
  static const String agendaSearchKind = 'app.agenda.searchKind';
  // ── F-75: the reply to a relato (the address stays app.dayAccount.* —
  //    vocabulary_test keeps "relato" inside it) ──
  static const String dayAccountReplyAction = 'app.dayAccount.replyAction';
  static const String dayAccountReplyFieldLabel = 'app.dayAccount.replyFieldLabel';
  static const String dayAccountReplyFieldHint = 'app.dayAccount.replyFieldHint';
  static const String dayAccountReplyAppendOnly = 'app.dayAccount.replyAppendOnly';
  static const String dayAccountReplySave = 'app.dayAccount.replySave';
  static const String dayAccountReplyCorrecting = 'app.dayAccount.replyCorrecting';
  static const String dayAccountReplyByline = 'app.dayAccount.replyByline';
  static const String dayAccountReplySaved = 'app.dayAccount.replySaved';
  static const String dayAccountReplyErrSave = 'app.dayAccount.replyErrSave';
  static const String dayAccountReplyErrEmpty = 'app.dayAccount.replyErrEmpty';
  static const String dayAccountReplyErrTooLong = 'app.dayAccount.replyErrTooLong';
  static const String dayAccountReplyAuditNew = 'app.dayAccount.replyAuditNew';
  static const String dayAccountReplyAuditCorrection = 'app.dayAccount.replyAuditCorrection';
  static const String pdfDayAccountReplyLine = 'app.dayAccount.pdfReplyLine';
  static const String pdfDayAccountReplyCorrectionLine = 'app.dayAccount.pdfReplyCorrectionLine';
  static const String dayAccountAuditNew = 'app.dayAccount.auditNew';
  static const String dayAccountAuditCorrection = 'app.dayAccount.auditCorrection';
  static const String pdfDayAccountsSection = 'app.dayAccount.pdfSection';
  static const String pdfDayAccountsLead = 'app.dayAccount.pdfLead';
  static const String pdfDayAccountsEmpty = 'app.dayAccount.pdfEmpty';
  static const String pdfDayAccountLine = 'app.dayAccount.pdfLine';
  static const String pdfDayAccountCorrectionLine = 'app.dayAccount.pdfCorrectionLine';

  /// See `K.allKeys`.
  // ── F-55 the child entity (PR 1): the Família row and its page; only an
  //    admin writes, every member reads. The name is family data, shown as
  //    typed in both languages. ──
  static const String famChildRow = 'app.fam.childRow';
  static const String famChildRowEmpty = 'app.fam.childRowEmpty';
  static const String childAnd = 'app.child.and';
  static const String childTitle = 'app.child.title';
  static const String childLead = 'app.child.lead';
  static const String childEmpty = 'app.child.empty';
  static const String childAdminOnly = 'app.child.adminOnly';
  static const String childNameLabel = 'app.child.nameLabel';
  static const String childAdd = 'app.child.add';
  // Owner's validation, 25/09/2026: the day sheet's "no swap" chip, short.
  static const String editorNoSwap = 'app.editor.noSwap';
  // The calendar cell's agenda mark, for a screen reader.
  static const String agendaCellAria = 'app.agenda.cellAria';
  static const String agendaCellAriaMore = 'app.agenda.cellAriaMore';
  static const String childRename = 'app.child.rename';
  static const String childRemove = 'app.child.remove';
  static const String childRemoveConfirm = 'app.child.removeConfirm';
  static const String childAdded = 'app.child.added';
  static const String childRenamed = 'app.child.renamed';
  static const String childRemoved = 'app.child.removed';
  static const String childErrLoad = 'app.child.errLoad';
  // F-07: more than one child; from `children.free_max` on, Premium.
  static const String childAddAnother = 'app.child.addAnother';
  static const String childFreeCapOne = 'app.child.freeCapOne';
  static const String childFreeCapMany = 'app.child.freeCapMany';
  static const String childMaxCap = 'app.child.maxCap';
  // F-07 PR 3: the plan's mode, on the Crianças page.
  static const String childPlanTitle = 'app.child.planTitle';
  static const String childPlanSingle = 'app.child.planSingle';
  static const String childPlanPerChild = 'app.child.planPerChild';
  static const String childPlanNeedsTwo = 'app.child.planNeedsTwo';
  static const String childPlanToPerChild = 'app.child.planToPerChild';
  static const String childPlanToPerChildConfirm = 'app.child.planToPerChildConfirm';
  static const String childPlanToSingle = 'app.child.planToSingle';
  static const String childPlanToSingleLead = 'app.child.planToSingleLead';
  static const String childPlanUseChild = 'app.child.planUseChild';
  static const String childPlanSwitched = 'app.child.planSwitched';
  // F-07 PR 4: the calendar's lanes.
  static const String calLaneAll = 'app.cal.laneAll';
  static const String calLaneAllShort = 'app.cal.laneAllShort';

  /// The plan-end strip's action (owner, 29/09/2026): one word, so the
  /// strip is one line above the month.
  static const String calPlanEndAction = 'app.cal.planEndAction';

  /// U-76: a hole in the middle of the plan — `{0}` is the count, `{1}` and
  /// `{2}` the first and last day (`formatDateShort`); the one-day sentence
  /// takes only the day. With a per-child plan the child prefixes it.
  static const String calPlanHoleMany = 'app.cal.planHoleMany';
  static const String calPlanHoleOne = 'app.cal.planHoleOne';
  static const String calPlanHoleChild = 'app.cal.planHoleChild';
  static const String calPlanHoleDismiss = 'app.cal.planHoleDismiss';
  static const String calLanePickFirst = 'app.cal.lanePickFirst';

  // ── F-122: the handoff reminder — one moment per person, off until chosen.
  //    The hours are placeholders: `HandoffReminderRules` holds them. ──
  static const String handoffReminderTitle = 'app.handoffReminder.title';
  static const String handoffReminderIntro = 'app.handoffReminder.intro';
  static const String handoffReminderOff = 'app.handoffReminder.off';
  static const String handoffReminderEve = 'app.handoffReminder.eve';
  static const String handoffReminderMorning = 'app.handoffReminder.morning';
  static const String handoffReminderHoursOne = 'app.handoffReminder.hoursOne';
  static const String handoffReminderHoursMany = 'app.handoffReminder.hoursMany';
  static const String handoffReminderNoTime = 'app.handoffReminder.noTime';
  static const String handoffReminderTurnOn = 'app.handoffReminder.turnOn';
  static const String handoffReminderLater = 'app.handoffReminder.later';
  static const String handoffReminderOnDone = 'app.handoffReminder.onDone';
  static const String handoffReminderOffDone = 'app.handoffReminder.offDone';
  static const String handoffReminderStrip = 'app.handoffReminder.strip';
  static const String handoffReminderStripAction = 'app.handoffReminder.stripAction';
  static const String profNotificationsTitle = 'app.handoffReminder.profileTitle';
  static const String profNotificationsHint = 'app.handoffReminder.profileHint';
  static const String pushPrefsTitle =
      'app.pushPrefs.title';
  static const String pushPrefsIntro =
      'app.pushPrefs.intro';
  static const String pushPrefsSwaps =
      'app.pushPrefs.swaps';
  static const String pushPrefsSwapsOn =
      'app.pushPrefs.swapsOn';
  static const String pushPrefsSwapsOff =
      'app.pushPrefs.swapsOff';
  static const String pushPrefsFamily =
      'app.pushPrefs.family';
  static const String pushPrefsFamilyDetail =
      'app.pushPrefs.familyDetail';
  static const String pushPrefsQuiet =
      'app.pushPrefs.quiet';
  static const String pushPrefsQuietDetail =
      'app.pushPrefs.quietDetail';
  static const String pushPrefsQuietFrom =
      'app.pushPrefs.quietFrom';
  static const String pushPrefsQuietTo =
      'app.pushPrefs.quietTo';
  static const String pushPrefsQuietSame =
      'app.pushPrefs.quietSame';
  static const String pushPrefsQuietOn =
      'app.pushPrefs.quietOn';
  static const String pushPrefsQuietOff =
      'app.pushPrefs.quietOff';
  static const String pushPrefsErrLoad =
      'app.pushPrefs.errLoad';

  static const String calLaneEditDay = 'app.cal.laneEditDay';
  static const String calLanePending = 'app.cal.lanePending';
  static const String calLaneWith = 'app.cal.laneWith';
  static const String editorAlsoFor = 'app.editor.alsoFor';
  static const String frozenApproveAll = 'app.frozen.approveAll';
  static const String quickSwapAlreadyOne = 'app.quickSwap.alreadyOne';
  static const String quickSwapAlreadyMany = 'app.quickSwap.alreadyMany';

  // ── F-55 the day agenda (PR 2). Every key lives under `app.agenda.` — the
  //    ADDRESS vocabulary_test pins the words "agenda" and "nota" to. ──
  static const String agendaSection = 'app.agenda.section';
  static const String agendaKindSchool = 'app.agenda.kind.school';
  static const String agendaKindHealth = 'app.agenda.kind.health';
  static const String agendaKindMedicine = 'app.agenda.kind.medicine';
  static const String agendaKindActivity = 'app.agenda.kind.activity';
  static const String agendaKindFree = 'app.agenda.kind.free';
  static const String agendaKindNote = 'app.agenda.kind.note';
  static const String agendaPushCategory =
      'app.agenda.pushCategory';
  static const String agendaPushCategoryDetail =
      'app.agenda.pushCategoryDetail';
  static const String agendaKindOther = 'app.agenda.kind.other';
  static const String agendaAdd = 'app.agenda.add';
  static const String agendaEmpty = 'app.agenda.empty';
  static const String agendaNewTitle = 'app.agenda.newTitle';
  static const String agendaEditTitle = 'app.agenda.editTitle';
  static const String agendaKindLabel = 'app.agenda.kindLabel';
  static const String agendaChildLabel = 'app.agenda.childLabel';
  static const String agendaStartLabel = 'app.agenda.startLabel';
  static const String agendaEndLabel = 'app.agenda.endLabel';
  static const String agendaNoTime = 'app.agenda.noTime';
  static const String agendaClearTime = 'app.agenda.clearTime';
  static const String agendaBodyLabel = 'app.agenda.bodyLabel';
  static const String agendaNoteBodyLabel = 'app.agenda.noteBodyLabel';
  static const String agendaDelete = 'app.agenda.delete';
  static const String agendaDeleteConfirm = 'app.agenda.deleteConfirm';
  static const String agendaSaved = 'app.agenda.saved';
  static const String agendaDeleted = 'app.agenda.deleted';
  static const String agendaErrLoad = 'app.agenda.errLoad';
  static const String agendaFreeNotesOne = 'app.agenda.freeNotesOne';
  static const String agendaFreeNotesMany = 'app.agenda.freeNotesMany';
  static const String agendaReadOnlyPast = 'app.agenda.readOnlyPast';
  static const String agendaReadOnlyPremium = 'app.agenda.readOnlyPremium';
  // F-124: a lapsed family may take a Premium item away — never change it.
  static const String agendaTakeAwayOpen = 'app.agenda.takeAwayOpen';
  static const String agendaTakeAwayTitle = 'app.agenda.takeAwayTitle';
  static const String agendaTakeAwayLead = 'app.agenda.takeAwayLead';
  static const String agendaReminderOff = 'app.agenda.reminderOff';
  static const String agendaReminderOffDone = 'app.agenda.reminderOffDone';
  static const String agendaFreePlanLine = 'app.agenda.freePlanLine';
  static const String agendaNoChildAdmin = 'app.agenda.noChildAdmin';
  static const String agendaNoChildMember = 'app.agenda.noChildMember';
  static const String agendaBy = 'app.agenda.by';
  static const String agendaFromObservation = 'app.agenda.fromObservation';
  static const String agendaAuditAdded = 'app.agenda.auditAdded';
  static const String agendaAuditDeleted = 'app.agenda.auditDeleted';
  static const String agendaPdfSection = 'app.agenda.pdfSection';
  static const String agendaPdfLead = 'app.agenda.pdfLead';
  static const String agendaPdfEmpty = 'app.agenda.pdfEmpty';

  // ── F-50: the Visualizador ──
  static const String viewerBadge = 'app.viewer.badge';
  static const String viewerSection = 'app.viewer.section';
  static const String viewerInviteButton = 'app.viewer.inviteButton';
  static const String viewerReadOnly = 'app.viewer.readOnly';
  static const String viewerInviteLead = 'app.viewer.inviteLead';
  static const String viewerInviteNeedsEmail = 'app.viewer.inviteNeedsEmail';
  static const String viewerFreeCapOne = 'app.viewer.freeCapOne';
  static const String viewerFreeCapMany = 'app.viewer.freeCapMany';
  static const String viewerMaxCap = 'app.viewer.maxCap';
  static const String viewerInviteSent = 'app.viewer.inviteSent';
  static const String viewerPromote = 'app.viewer.promote';
  static const String viewerPromoteConfirm = 'app.viewer.promoteConfirm';
  static const String viewerPromoted = 'app.viewer.promoted';
  static const String viewerRemove = 'app.viewer.remove';
  static const String viewerRemoveConfirm = 'app.viewer.removeConfirm';
  static const String viewerRemoved = 'app.viewer.removed';
  static const String viewerLeaveBody = 'app.viewer.leaveBody';
  static const String viewerLeaveButton = 'app.viewer.leaveButton';
  static const String viewerInvitedBody = 'app.viewer.invitedBody';
  // ── U-58: the invitee's welcome, right after the claim ──
  static const String welcomeTitle = 'app.welcome.title';
  static const String welcomeLead = 'app.welcome.lead';
  static const String welcomeSees = 'app.welcome.sees';
  static const String welcomeSeen = 'app.welcome.seen';
  static const String welcomeRecord = 'app.welcome.record';
  static const String welcomeAction = 'app.welcome.action';
  static const String viewerWelcomeSees = 'app.viewer.welcomeSees';
  static const String viewerWelcomeLimits = 'app.viewer.welcomeLimits';
  static const String viewerWelcomeSeen = 'app.viewer.welcomeSeen';
  // ── U-69: the invitation's warm page, before the sign-up form ──
  static const String invitePreviewHello = 'app.invitePreview.hello';
  static const String invitePreviewHelloAnon = 'app.invitePreview.helloAnon';
  static const String invitePreviewLeadChild = 'app.invitePreview.leadChild';
  static const String invitePreviewLeadFamily = 'app.invitePreview.leadFamily';
  static const String invitePreviewRole = 'app.invitePreview.role';
  static const String invitePreviewCalendarTitle = 'app.invitePreview.calendarTitle';
  static const String invitePreviewStripChild = 'app.invitePreview.stripChild';
  static const String invitePreviewYourDays = 'app.invitePreview.yourDays';
  static const String invitePreviewChangeTitle = 'app.invitePreview.changeTitle';
  static const String invitePreviewChangeSees = 'app.invitePreview.changeSees';
  static const String invitePreviewChangeSwap = 'app.invitePreview.changeSwap';
  static const String invitePreviewChangeRecord = 'app.invitePreview.changeRecord';
  static const String invitePreviewSeenTitle = 'app.invitePreview.seenTitle';
  static const String invitePreviewSeen = 'app.invitePreview.seen';
  static const String invitePreviewFree = 'app.invitePreview.free';
  static const String invitePreviewLearnMore = 'app.invitePreview.learnMore';
  static const String invitePreviewAccept = 'app.invitePreview.accept';
  static const String invitePreviewLater = 'app.invitePreview.later';
  static const String invitePreviewLaterTitle = 'app.invitePreview.laterTitle';
  static const String invitePreviewLaterBody = 'app.invitePreview.laterBody';
  static const String invitePreviewLaterBack = 'app.invitePreview.laterBack';
  static const String invitePreviewDecline = 'app.invitePreview.decline';
  static const String invitePreviewDeclineAskTitle = 'app.invitePreview.declineAskTitle';
  static const String invitePreviewDeclineAskBody = 'app.invitePreview.declineAskBody';
  static const String invitePreviewDeclineBack = 'app.invitePreview.declineBack';
  static const String invitePreviewDeclineError = 'app.invitePreview.declineError';
  static const String invitePreviewDeclinedBody = 'app.invitePreview.declinedBody';
  static const String invitePreviewDeclinedAgainTitle = 'app.invitePreview.declinedAgainTitle';
  static const String invitePreviewDeclinedAgainBody = 'app.invitePreview.declinedAgainBody';
  static const String invitePreviewDeclineSomeone = 'app.invitePreview.declineSomeone';
  static const String famInviteChildName = 'app.fam.inviteChildName';
  static const String famInviteChildHint = 'app.fam.inviteChildHint';
  static const String famInviteChildHelp = 'app.fam.inviteChildHelp';
  static const String invitePreviewExample = 'app.invitePreview.example';
  static const String invitePreviewSwapExample = 'app.invitePreview.swapExample';
  static const String invitePreviewHistoryExample = 'app.invitePreview.historyExample';
  static const String invitePreviewHistoryWhen = 'app.invitePreview.historyWhen';
  static const String invitePreviewSeenExample = 'app.invitePreview.seenExample';
  // ── F-64: the verifiable report ──
  static const String attestPageTitle = 'app.attest.pageTitle';
  static const String attestValid = 'app.attest.valid';
  static const String attestPending = 'app.attest.pending';
  static const String attestRevoked = 'app.attest.revoked';
  static const String attestExpired = 'app.attest.expired';
  static const String attestUnknown = 'app.attest.unknown';
  static const String attestError = 'app.attest.error';
  static const String attestIssuedAt = 'app.attest.issuedAt';
  static const String attestPeriod = 'app.attest.period';
  static const String attestValidUntil = 'app.attest.validUntil';
  static const String attestFingerprint = 'app.attest.fingerprint';
  static const String attestSummary = 'app.attest.summary';
  static const String attestDaysPlanned = 'app.attest.daysPlanned';
  static const String attestDaysBy = 'app.attest.daysBy';
  static const String attestDaysSwapped = 'app.attest.daysSwapped';
  static const String attestSwaps = 'app.attest.swaps';
  static const String attestDayAccounts = 'app.dayAccount.attestCount';
  static const String attestInitialsNote = 'app.attest.initialsNote';
  static const String attestCompare = 'app.attest.compare';
  static const String attestCompareHint = 'app.attest.compareHint';
  static const String attestMatch = 'app.attest.match';
  static const String attestMismatch = 'app.attest.mismatch';
  static const String attestNoPicker = 'app.attest.noPicker';
  static const String attestSection = 'app.attest.section';
  static const String attestSectionLead = 'app.attest.sectionLead';
  static const String attestRowState = 'app.attest.rowState';
  static const String attestStateValid = 'app.attest.stateValid';
  static const String attestStatePending = 'app.attest.statePending';
  static const String attestStateRevoked = 'app.attest.stateRevoked';
  static const String attestStateExpired = 'app.attest.stateExpired';
  static const String attestRevoke = 'app.attest.revoke';
  static const String attestRevokeConfirm = 'app.attest.revokeConfirm';
  static const String attestRevoked2 = 'app.attest.revokedDone';
  static const String attestHashFailed = 'app.attest.hashFailed';
  static const String agendaNotifyLabel = 'app.agenda.notifyLabel';
  static const String agendaNotifyNone = 'app.agenda.notifyNone';
  static const String agendaNotifySelf = 'app.agenda.notifySelf';
  static const String agendaNotifyResponsible = 'app.agenda.notifyResponsible';
  static const String agendaNotifyFamily = 'app.agenda.notifyFamily';
  static const String agendaNotifyPush = 'app.agenda.notifyPush';
  static const String agendaNotifyInApp = 'app.agenda.notifyInApp';
  static const String agendaNotifyLead = 'app.agenda.notifyLead';
  static const String agendaRemindLabel = 'app.agenda.remindLabel';
  static const String agendaRemindNone = 'app.agenda.remindNone';
  static const String agendaRemindAtStart = 'app.agenda.remindAtStart';
  static const String agendaRemindBefore = 'app.agenda.remindBefore';
  static const String agendaRemindNeedsStart = 'app.agenda.remindNeedsStart';

  /// F-105: the reminders that reach the evening before.
  static const String agendaRemindHoursBefore = 'app.agenda.remindHoursBefore';
  static const String agendaRemindDayBefore = 'app.agenda.remindDayBefore';
  static const String agendaRemindEve = 'app.agenda.remindEve';
  static const String agendaRepeat = 'app.agenda.repeat';
  static const String agendaRepeatLead = 'app.agenda.repeatLead';
  static const String agendaRepeatDays = 'app.agenda.repeatDays';
  static const String agendaRoutineApplied = 'app.agenda.routineApplied';
  static const String agendaRoutinePart = 'app.agenda.routinePart';
  static const String agendaRoutineEdit = 'app.agenda.routineEdit';
  static const String agendaRoutineEditTitle = 'app.agenda.routineEditTitle';
  static const String agendaRoutineEditLead = 'app.agenda.routineEditLead';
  static const String agendaRoutineStop = 'app.agenda.routineStop';
  static const String agendaRoutineStopConfirm = 'app.agenda.routineStopConfirm';
  static const String agendaRoutineStopped = 'app.agenda.routineStopped';
  static const String agendaAuditRoutineAdded = 'app.agenda.auditRoutineAdded';
  static const String agendaAuditRoutineDeleted = 'app.agenda.auditRoutineDeleted';
  // ── F-34: shared expenses ──
  static const String expenseNav = 'app.expense.nav';
  static const String expenseLead = 'app.expense.lead';
  static const String expenseErrLoad = 'app.expense.errLoad';
  static const String expenseOff = 'app.expense.off';
  static const String expenseViewer = 'app.expense.viewer';
  static const String expensePremium = 'app.expense.premium';
  static const String expenseAdd = 'app.expense.add';
  static const String expenseEdit = 'app.expense.edit';
  static const String expenseEmpty = 'app.expense.empty';
  static const String expenseEmptyBody = 'app.expense.emptyBody';
  static const String expenseGroupFamily = 'app.expense.groupFamily';
  static const String expenseGroupLabel = 'app.expense.groupLabel';
  static const String expenseBalanceEven = 'app.expense.balanceEven';
  static const String expensePays = 'app.expense.pays';
  static const String expenseSettle = 'app.expense.settle';
  static const String expenseSettleTitle = 'app.expense.settleTitle';
  static const String expenseSettleLead = 'app.expense.settleLead';
  static const String expenseSettleTo = 'app.expense.settleTo';
  static const String expenseAmount = 'app.expense.amount';
  static const String expenseSettleSent = 'app.expense.settleSent';
  static const String expensePending = 'app.expense.pending';
  static const String expensePendingToMe = 'app.expense.pendingToMe';
  static const String expensePendingFromMe = 'app.expense.pendingFromMe';
  static const String expensePendingOthers = 'app.expense.pendingOthers';
  static const String expenseConfirm = 'app.expense.confirm';
  static const String expenseReject = 'app.expense.reject';
  static const String expenseTakeBack = 'app.expense.takeBack';
  static const String expenseConfirmed = 'app.expense.confirmed';
  static const String expenseRejected = 'app.expense.rejected';
  static const String expenseTakenBack = 'app.expense.takenBack';
  // Owner's validation, 25/09/2026: the balance card and the activity list.
  static const String expenseMyBalance = 'app.expense.myBalance';
  static const String expenseHeadOwe = 'app.expense.headOwe';
  static const String expenseHeadGets = 'app.expense.headGets';
  static const String expenseRowYouOwe = 'app.expense.rowYouOwe';
  static const String expenseRowOwesYou = 'app.expense.rowOwesYou';
  static const String expenseOthers = 'app.expense.others';
  static const String expensePay = 'app.expense.pay';
  static const String expenseRemind = 'app.expense.remind';
  static const String expenseReminded = 'app.expense.reminded';
  static const String expenseSettleOver = 'app.expense.settleOver';
  static const String expenseMovements = 'app.expense.movements';
  static const String expenseFilterAll = 'app.expense.filterAll';
  static const String expenseFilterExpenses = 'app.expense.filterExpenses';
  static const String expenseFilterPayments = 'app.expense.filterPayments';
  static const String expensePaymentRow = 'app.expense.paymentRow';
  static const String expenseYouLent = 'app.expense.youLent';

  /// U-67: the load error of the family pages (Família, Plano, Modo
  /// administrador, Excluir família) — they said "o calendário".
  static const String errFamilyLoad = 'app.err.familyLoad';

  /// U-67: a non-admin who reaches the admin mode page (a typed URL) was told
  /// only admins can SEND INVITATIONS.
  static const String adminModeOnlyAdmins = 'app.adminMode.onlyAdmins';

  /// U-67: the referral link could only be shared; desktop web has no Web
  /// Share, so it could not leave the page.
  static const String famReferralCopy = 'app.fam.referralCopy';

  /// S-27: the Conversa's push hides the text unless the member turns the
  /// preview on — the switch's two tooltips and its two confirmations.
  static const String chatPreviewShow = 'app.chat.previewShow';
  static const String chatPreviewHide = 'app.chat.previewHide';
  static const String chatPreviewShown = 'app.chat.previewShown';
  static const String chatPreviewHidden = 'app.chat.previewHidden';
  static const String chatPushCategory =
      'app.chat.pushCategory';
  static const String chatPushCategoryDetail =
      'app.chat.pushCategoryDetail';

  /// T-105: beside a deadline when the device's clock is not the family's.
  static const String familyTimeSuffix = 'app.familyTime.suffix';

  /// F-103: the confirmation before the S-10 password ask — what an admin can
  /// do (grant) or stops being able to do (revoke), and that the person is told.
  static const String adminConfirmGrantTitle = 'app.adminConfirm.grantTitle';
  static const String adminConfirmRevokeTitle = 'app.adminConfirm.revokeTitle';
  static const String adminConfirmGrantIntro = 'app.adminConfirm.grantIntro';
  static const String adminConfirmRevokeIntro = 'app.adminConfirm.revokeIntro';
  static const String adminPowerInvite = 'app.adminPower.invite';
  static const String adminPowerAdmins = 'app.adminPower.admins';
  static const String adminPowerPastDays = 'app.adminPower.pastDays';
  static const String adminPowerFamily = 'app.adminPower.family';
  static const String adminConfirmGrantWarning = 'app.adminConfirm.grantWarning';
  static const String adminConfirmNotice = 'app.adminConfirm.notice';
  static const String adminConfirmContinue = 'app.adminConfirm.continue';

  /// U-67: the Notificações load error said "o calendário" too.
  static const String errNotificationsLoad = 'app.err.notificationsLoad';
  static const String expenseYourShare = 'app.expense.yourShare';
  static const String expenseNotYours = 'app.expense.notYours';
  static const String expenseYouPaid = 'app.expense.youPaid';
  static const String expenseYouReceived = 'app.expense.youReceived';
  static const String expenseRow = 'app.expense.row';
  static const String expenseDesc = 'app.expense.desc';
  static const String expenseCategory = 'app.expense.category';
  static const String expenseDate = 'app.expense.date';
  static const String expensePaidBy = 'app.expense.paidBy';
  static const String expenseSplit = 'app.expense.split';
  static const String expenseSplitEqual = 'app.expense.splitEqual';
  static const String expenseSplitExact = 'app.expense.splitExact';
  static const String expenseSplitPercent = 'app.expense.splitPercent';
  static const String expenseSplitShares = 'app.expense.splitShares';
  static const String expenseParticipants = 'app.expense.participants';
  static const String expenseValueExact = 'app.expense.valueExact';
  static const String expenseValuePercent = 'app.expense.valuePercent';
  static const String expenseValueShares = 'app.expense.valueShares';
  static const String expenseShareOf = 'app.expense.shareOf';
  static const String expenseErrNoParts = 'app.expense.errNoParts';
  static const String expenseErrExact = 'app.expense.errExact';
  static const String expenseErrPercent = 'app.expense.errPercent';
  static const String expenseErrZero = 'app.expense.errZero';
  static const String expenseErrAmount = 'app.expense.errAmount';
  static const String expenseErrMax = 'app.expense.errMax';
  static const String expenseErrDesc = 'app.expense.errDesc';
  static const String expenseErrDescLong = 'app.expense.errDescLong';
  static const String expenseSaved = 'app.expense.saved';
  static const String expenseDelete = 'app.expense.delete';
  static const String expenseDeleteConfirm = 'app.expense.deleteConfirm';
  static const String expenseDeleted = 'app.expense.deleted';
  static const String expenseDetailSplit = 'app.expense.detailSplit';
  static const String expenseChanges = 'app.expense.changes';
  static const String expenseChangeCreated = 'app.expense.changeCreated';
  static const String expenseChangeUpdated = 'app.expense.changeUpdated';
  static const String expenseChangeDeleted = 'app.expense.changeDeleted';
  static const String expenseOpen = 'app.expense.open';

  /// U-65: Conversa rows left "Todas" (one per text flooded the newest 100);
  /// one line at the top says how many are unread and opens the Conversa.
  static const String notifChatUnreadOne = 'app.notif.chatUnread.one';
  static const String notifChatUnreadMany = 'app.notif.chatUnread.many';
  static const String notifOpenChat = 'app.notif.openChat';

  /// U-65: an agenda row's way into its day.
  static const String notifAgendaSeeDay = 'app.notif.agenda.seeDay';

  /// U-74: a member notice's way into that member's profile, and an admin
  /// change's way into the reader's own.
  static const String notifSeeMemberProfile = 'app.notif.seeMemberProfile';
  static const String notifSeeOwnProfile = 'app.notif.seeOwnProfile';

  /// U-74: a relato row's way into its day, relatos in view. Under the
  /// relato's own address (`vocabulary_test`: "relato" lives in
  /// `app.dayAccount.*`).
  static const String dayAccountNotifSee = 'app.dayAccount.notifSee';

  /// U-65: the Despesas tab's badge, read out — settle-ups waiting for me.
  static const String expenseNavPending = 'app.expense.navPending';
  static const String expenseFormerMember = 'app.expense.formerMember';
  static const String expensePdfSection = 'app.expense.pdfSection';
  static const String expensePdfLead = 'app.expense.pdfLead';
  static const String expensePdfEmpty = 'app.expense.pdfEmpty';
  static const String expensePdfTotals = 'app.expense.pdfTotals';
  static const String expensePdfSettlements = 'app.expense.pdfSettlements';
  static const String expensePdfSettlement = 'app.expense.pdfSettlement';
  static const String expensePdfChanges = 'app.expense.pdfChanges';
  static const String expensePdfChange = 'app.expense.pdfChange';
  static const String expensePdfUpdated = 'app.expense.pdfUpdated';
  static const String expensePdfDeleted = 'app.expense.pdfDeleted';
  // ── U-60: a swap request said in plain words ──
  static const String swapOnDayFem = 'app.swap.onDayFem';
  static const String swapOnDayMasc = 'app.swap.onDayMasc';
  static const String swapOfDayFem = 'app.swap.ofDayFem';
  static const String swapOfDayMasc = 'app.swap.ofDayMasc';
  static const String swapAskKeep = 'app.swap.askKeep';
  static const String swapAskTake = 'app.swap.askTake';
  static const String swapAskRevert = 'app.swap.askRevert';
  static const String swapRowMessage = 'app.swap.rowMessage';
  static const String swapRowDetails = 'app.swap.rowDetails';
  // Owner's QA of 3.1.10: the strip is one line — several requests say how
  // many and open the list; today's request carries the others as "+N".
  static const String cardRequestsSee = 'app.swap.cardRequestsSee';
  static const String cardRequestsMoreOne = 'app.swap.cardRequestsMoreOne';
  static const String cardRequestsMore = 'app.swap.cardRequestsMore';
  static const String cardRequestsMany = 'app.swap.cardRequestsMany';
  static const String cardRequestsAnswer = 'app.swap.cardRequestsAnswer';
  static const String editorAskSwap = 'app.swap.editorAsk';
  static const String editorSendRequest = 'app.swap.editorSend';
  static const String editorClearDayConfirm = 'app.swap.editorClearConfirm';
  static const String calAskSwap = 'app.swap.calAsk';
  static const String calAskSwapPick = 'app.swap.calAskPick';
  // F-115: "como fica se aprovar" — the calendar with every open request
  // applied, as a preview.
  static const String previewEnter = 'app.preview.enter';
  static const String previewExit = 'app.preview.exit';
  // U-73: the preview announces itself without a banner — the month title's
  // prefix and one snack on entering.
  static const String previewTitle = 'app.preview.title';
  static const String previewExitAppliedOne = 'app.preview.exitAppliedOne';
  static const String previewExitAppliedMany = 'app.preview.exitAppliedMany';
  static const String previewTapHint = 'app.preview.tapHint';
  static const String previewFailed = 'app.preview.failed';
  static const String previewCellAria = 'app.preview.cellAria';
  static const String previewCellRemovedAria = 'app.preview.cellRemovedAria';
  static const String previewSeeInCalendar = 'app.preview.seeInCalendar';
  // F-117: the requester's WhatsApp-ready summary of their open requests.
  static const String pendingSummaryTitle = 'app.pendingSummary.title';
  static const String pendingSummaryHelloOne = 'app.pendingSummary.helloOne';
  static const String pendingSummaryHelloMany = 'app.pendingSummary.helloMany';
  static const String pendingSummaryHelloOneAnon = 'app.pendingSummary.helloOneAnon';
  static const String pendingSummaryHelloManyAnon = 'app.pendingSummary.helloManyAnon';
  static const String pendingSummaryLineKeep = 'app.pendingSummary.lineKeep';
  static const String pendingSummaryLineKeepChild = 'app.pendingSummary.lineKeepChild';
  static const String pendingSummaryLineRevert = 'app.pendingSummary.lineRevert';
  static const String pendingSummaryLineRevertChild = 'app.pendingSummary.lineRevertChild';
  static const String pendingSummaryLineCleared = 'app.pendingSummary.lineCleared';
  static const String pendingSummaryLineClearedChild = 'app.pendingSummary.lineClearedChild';
  static const String pendingSummaryLineHandoff = 'app.pendingSummary.lineHandoff';
  static const String pendingSummaryMoreOne = 'app.pendingSummary.moreOne';
  static const String pendingSummaryMoreMany = 'app.pendingSummary.moreMany';
  static const String pendingSummaryDeadlineOne = 'app.pendingSummary.deadlineOne';
  static const String pendingSummaryDeadlineMany = 'app.pendingSummary.deadlineMany';
  static const String pendingSummaryLinkLead = 'app.pendingSummary.linkLead';
  static const String pendingSummarySend = 'app.pendingSummary.send';
  static const String pendingSummarySendTo = 'app.pendingSummary.sendTo';
  static const String pendingSummarySheetTitle = 'app.pendingSummary.sheetTitle';
  static const String pendingSummarySheetIntro = 'app.pendingSummary.sheetIntro';
  static const String pendingSummaryLinkNote = 'app.pendingSummary.linkNote';
  static const String pendingSummaryImageToggle = 'app.pendingSummary.imageToggle';
  static const String pendingSummaryImageTitle = 'app.pendingSummary.imageTitle';
  static const String pendingSummaryImageTitleOne = 'app.pendingSummary.imageTitleOne';
  static const String pendingSummaryImagePending = 'app.pendingSummary.imagePending';
  static const String pendingSummaryImageMoreOne = 'app.pendingSummary.imageMoreOne';
  static const String pendingSummaryImageMoreMany = 'app.pendingSummary.imageMoreMany';
  static const String pendingSummaryImageAria = 'app.pendingSummary.imageAria';
  static const String pendingSummaryPickTitle = 'app.pendingSummary.pickTitle';
  static const String pendingSummaryPickOne = 'app.pendingSummary.pickOne';
  static const String pendingSummaryPickMany = 'app.pendingSummary.pickMany';
  static const String pendingSummaryTodayOne = 'app.pendingSummary.todayOne';
  static const String pendingSummaryTodayMany = 'app.pendingSummary.todayMany';
  static const String pendingSummaryTodayManyPeople = 'app.pendingSummary.todayManyPeople';
  static const String pendingSummaryBarTooltip = 'app.pendingSummary.barTooltip';
  static const String pendingSummaryFailed = 'app.pendingSummary.failed';
  // F-118: "Aprovar os N pedidos" — the target answers every open request
  // with one confirmed action.
  static const String approveAllAction = 'app.approveAll.action';
  static const String approveAllTitle = 'app.approveAll.title';
  static const String approveAllIntro = 'app.approveAll.intro';
  static const String approveAllYou = 'app.approveAll.you';
  static const String approveAllNoteHint = 'app.approveAll.noteHint';
  static const String approveAllDoneOne = 'app.approveAll.doneOne';
  static const String approveAllDoneMany = 'app.approveAll.doneMany';
  static const String approveAllSkippedOne = 'app.approveAll.skippedOne';
  static const String approveAllSkippedMany = 'app.approveAll.skippedMany';
  static const String approveAllNoneLeft = 'app.approveAll.noneLeft';
  static const String cardPendingTodayLine = 'app.swap.pendingTodayLine';
  static const String cardPendingTodayBody = 'app.swap.pendingTodayBody';
  static const String cardPendingTodayYouStay = 'app.swap.pendingTodayYouStay';
  static const String cardPendingTodayUntilYou = 'app.swap.pendingTodayUntilYou';
  static const String cardPendingTodayYouUntilYou = 'app.swap.pendingTodayYouUntilYou';
  static const String cardPendingTodayCancel = 'app.swap.pendingTodayCancel';
  static const String noticeMineInfo = 'app.notice.mineInfo';
  static const String noticeMinePickup = 'app.notice.minePickup';
  static const String noticeMineKeep = 'app.notice.mineKeep';
  static const String noticeQuickAction = 'app.notice.quickAction';
  static const String auditSwapAsked = 'app.report.auditSwapAsked';
  static const String pdfSwapAsked = 'app.report.pdfSwapAsked';
  static const String sumPlannedToDate = 'app.report.sumPlannedToDate';
  static const String sumPlannedRemaining = 'app.report.sumPlannedRemaining';
  static const String sumFutureAccepted = 'app.report.sumFutureAccepted';
  static const String chatPdfNotRead = 'app.report.chatPdfNotRead';
  static const String expensePdfChild = 'app.report.expensePdfChild';
  static const String pdfChangeFromTo = 'app.report.pdfChangeFromTo';
  static const String pdfReadyAnnounce = 'app.report.pdfReadyAnnounce';
  static const String pdfChildrenPick = 'app.report.pdfChildrenPick';
  static const String attestRetry = 'app.report.attestRetry';
  static const String wizPreset311 = 'app.wizard.preset311';
  static const String wizPreset321611 = 'app.wizard.preset321611';
  static const String wizAnchoredStart = 'app.wizard.anchoredStart';
  static const String wizContinues = 'app.wizard.continues';
  static const String wizPhasedStart = 'app.wizard.phasedStart';
  static const String errHandoffParty = 'app.save.errHandoffParty';
  static const String noticeHandoffPartyOnly = 'app.notice.handoffPartyOnly';
  // Owner's QA of 3.1.10: the way out under the read-only time — the aviso
  // (today, for whoever may send one) or the Conversa (another day).
  static const String noticeHandoffPartySend = 'app.notice.handoffPartySend';
  static const String noticeHandoffPartySendLink =
      'app.notice.handoffPartySendLink';
  static const String noticeHandoffPartyChat = 'app.notice.handoffPartyChat';
  static const String noticePushCategory =
      'app.notice.pushCategory';
  static const String noticePushCategoryDetail =
      'app.notice.pushCategoryDetail';
  static const String swapStoryAsked = 'app.swap.storyAsked';
  static const String swapStoryApproved = 'app.swap.storyApproved';
  static const String swapStoryAuto = 'app.swap.storyAuto';
  static const String swapStorySeeHistory = 'app.swap.storySeeHistory';
  static const String frozenViewDay = 'app.swap.frozenViewDay';
  static const String frozenAlreadyResolved = 'app.swap.frozenAlreadyResolved';
  static const String errConflictReloaded = 'app.swap.errConflictReloaded';
  static const String expenseDiffLine = 'app.expense.diffLine';
  static const String expenseDiffAmount = 'app.expense.diffAmount';
  static const String expenseDiffSplit = 'app.expense.diffSplit';
  static const String expenseDiffShare = 'app.expense.diffShare';
  static const String expenseDiffNone = 'app.expense.diffNone';
  static const String expenseAnswerYesTitle = 'app.expense.answerYesTitle';
  static const String expenseAnswerNoTitle = 'app.expense.answerNoTitle';
  static const String expenseAnswerYesAsk = 'app.expense.answerYesAsk';
  static const String expenseAnswerNoAsk = 'app.expense.answerNoAsk';
  static const String expenseAnswerNote = 'app.expense.answerNote';
  static const String expenseAnswerNoteHint = 'app.expense.answerNoteHint';
  static const String expenseReference = 'app.expense.reference';
  static const String expenseReferenceHint = 'app.expense.referenceHint';
  static const String expenseReferenceLine = 'app.expense.referenceLine';
  static const String expenseNoteLine = 'app.expense.noteLine';
  static const String expenseBadgeRejected = 'app.expense.badgeRejected';
  static const String expenseBadgeCancelled = 'app.expense.badgeCancelled';
  static const String expenseOutOfBalance = 'app.expense.outOfBalance';
  static const String expensePdfUnconfirmed = 'app.expense.pdfUnconfirmed';
  static const String expensePdfUnconfirmedLine = 'app.expense.pdfUnconfirmedLine';
  static const String expensePdfStatusPending = 'app.expense.pdfStatusPending';
  static const String expensePdfStatusRejected = 'app.expense.pdfStatusRejected';
  static const String expensePdfStatusCancelled = 'app.expense.pdfStatusCancelled';
  // ── F-35: the family's Conversa ──
  static const String chatNav = 'app.chat.nav';
  static const String chatTabChat = 'app.chat.tabChat';
  static const String chatTabNotifications = 'app.chat.tabNotifications';
  static const String chatTabCount = 'app.chat.tabCount';
  static const String chatNotice = 'app.chat.notice';
  static const String chatEmpty = 'app.chat.empty';
  static const String chatHint = 'app.chat.hint';
  static const String chatSend = 'app.chat.send';
  static const String chatReply = 'app.chat.reply';
  static const String chatQuoting = 'app.chat.quoting';
  static const String chatCancelQuote = 'app.chat.cancelQuote';
  static const String chatCiteDay = 'app.chat.citeDay';
  static const String chatCitedDay = 'app.chat.citedDay';
  static const String chatRemoveDay = 'app.chat.removeDay';
  static const String chatReadBy = 'app.chat.readBy';
  static const String chatNotRead = 'app.chat.notRead';
  static const String chatReadEntry = 'app.chat.readEntry';
  static const String chatSearch = 'app.chat.search';
  static const String chatSearchClose = 'app.chat.searchClose';

  /// U-66: the permanence the opening notice states, said again where the
  /// text is written — the notice scrolls away once the thread has history.
  static const String chatComposerPermanent = 'app.chat.composerPermanent';

  /// U-66: a search result's way back into the thread, around it.
  static const String chatShowInThread = 'app.chat.showInThread';

  /// U-66: a quote's way to the text it quotes (read by a screen reader).
  static const String chatOpenQuoted = 'app.chat.openQuoted';

  /// U-66: "Ir para a data" in the search bar.
  static const String chatGoToDate = 'app.chat.goToDate';
  static const String chatSearchEmpty = 'app.chat.searchEmpty';
  static const String chatLoadOlder = 'app.chat.loadOlder';
  static const String premMethodPlay = 'app.billing.methodPlay';
  static const String viewerDeletionNoVote = 'app.viewer.deletionNoVote';
  static const String leavingLoadFailed = 'app.leaving.loadFailed';
  static const String profLeaveBilling = 'app.profile.leaveBilling';
  static const String profLeaveCancelFirst = 'app.profile.leaveCancelFirst';
  static const String chatUnmute = 'app.chat.unmute';
  static const String chatNewOne = 'app.chat.newOne';
  static const String chatNewMany = 'app.chat.newMany';
  static const String authResendConfirmation = 'app.auth.resendConfirmation';
  static const String authResendSent = 'app.auth.resendSent';
  static const String authResendWait = 'app.auth.resendWait';
  static const String authLinkExpired = 'app.auth.linkExpired';
  /// F-116: the login reached through the `/pendentes` link says why.
  static const String pendingLinkLoginNote = 'app.pendingLink.loginNote';
  static const String registerCheckSpam = 'app.register.checkSpam';
  static const String registerFixEmail = 'app.register.fixEmail';
  static const String registerInviteEmailHelper = 'app.register.inviteEmailHelper';
  static const String registerInviteConfirmJoins = 'app.register.inviteConfirmJoins';
  static const String updatePwdRequestNew = 'app.updatePwd.requestNew';
  static const String authErrSamePassword = 'app.auth.errSamePassword';
  static const String inviteUnreachableTitle = 'app.invite.unreachableTitle';
  static const String inviteUnreachableBody = 'app.invite.unreachableBody';
  static const String inviteRetry = 'app.invite.retry';
  static const String inviteEmailMismatch = 'app.invite.emailMismatch';
  static const String inviteSignedInTitle = 'app.invite.signedInTitle';
  static const String inviteSignedInBody = 'app.invite.signedInBody';
  static const String inviteSignedInTitleLink = 'app.invite.signedInTitleLink';
  static const String inviteSignedInBodyLink = 'app.invite.signedInBodyLink';
  static const String inviteSignOutContinue = 'app.invite.signOutContinue';
  static const String inviteNotNow = 'app.invite.notNow';
  static const String inviteAcceptedTitle = 'app.invite.acceptedTitle';
  static const String inviteAcceptedBody = 'app.invite.acceptedBody';
  static const String inviteOfferTitle = 'app.invite.offerTitle';
  static const String inviteOfferBody = 'app.invite.offerBody';
  static const String inviteOfferJoin = 'app.invite.offerJoin';
  static const String loginInvitedHint = 'app.login.invitedHint';
  static const String chatMute = 'app.chat.mute';
  static const String chatMuteLead = 'app.chat.muteLead';
  static const String chatMuted = 'app.chat.muted';
  static const String chatUnmuted = 'app.chat.unmuted';
  static const String chatReadOnly = 'app.chat.readOnly';
  static const String chatPremium = 'app.chat.premium';
  static const String chatOff = 'app.chat.off';
  static const String chatErrLoad = 'app.chat.errLoad';
  static const String chatTooLong = 'app.chat.tooLong';
  static const String chatYou = 'app.chat.you';
  static const String chatFormerMember = 'app.chat.formerMember';
  static const String chatSendFailed = 'app.chat.sendFailed';
  static const String chatPdfInclude = 'app.chat.pdfInclude';
  // ── U-59: the Conversa's door to the PDF ──
  static const String chatExport = 'app.chat.export';
  static const String chatExportTitle = 'app.chat.exportTitle';
  static const String chatExportLead = 'app.chat.exportLead';
  static const String chatExportQr = 'app.chat.exportQr';
  static const String chatExportPremium = 'app.chat.exportPremium';
  static const String chatPdfSection = 'app.chat.pdfSection';
  static const String chatPdfLead = 'app.chat.pdfLead';
  static const String chatPdfEmpty = 'app.chat.pdfEmpty';
  static const String chatPdfReply = 'app.chat.pdfReply';
  // ── S-22: the phase-6 Premium benefits on /family/plan ──
  static const String agendaPremiumBenefit = 'app.agenda.premiumBenefit';
  static const String attestPremiumBenefit = 'app.attest.premiumBenefit';
  static const String expensePremiumBenefit = 'app.expense.premiumBenefit';
  static const String chatPremiumBenefit = 'app.chat.premiumBenefit';
  // F-125: the plan page's "what changes on the free plan" block.
  static const String freePlanTitle = 'app.freePlan.title';
  static const String freePlanLead = 'app.freePlan.lead';
  static const String freePlanStays = 'app.freePlan.stays';
  static const String freePlanHorizon = 'app.freePlan.horizon';
  static const String expenseFreePlanLine = 'app.expense.freePlanLine';
  static const String expensePushCategory =
      'app.expense.pushCategory';
  static const String expensePushCategoryDetail =
      'app.expense.pushCategoryDetail';
  static const String chatFreePlanLine = 'app.chat.freePlanLine';
  static const String viewerPremiumBenefit = 'app.viewer.premiumBenefit';
  // ── F-80 PR 2: the Família card "Indique uma família" (built dark) ──
  static const String famReferralTitle = 'app.fam.referralTitle';
  static const String famReferralRule = 'app.fam.referralRule';
  static const String famReferralShareText = 'app.fam.referralShareText';

  // ── F-08: export to another calendar (.ics) ──
  static const String calExportAction = 'app.calExport.action';
  static const String calExportLead = 'app.calExport.lead';
  static const String calExportPeriod = 'app.calExport.period';
  static const String calExportPeriodMonth = 'app.calExport.periodMonth';
  static const String calExportPeriodYear = 'app.calExport.periodYear';
  static const String calExportPeriodCustom = 'app.calExport.periodCustom';
  static const String calExportFrom = 'app.calExport.from';
  static const String calExportTo = 'app.calExport.to';
  static const String calExportPeriodInvalid = 'app.calExport.periodInvalid';
  static const String calExportLayers = 'app.calExport.layers';
  static const String calExportHandoffs = 'app.calExport.handoffs';
  static const String calExportHandoffsHint = 'app.calExport.handoffsHint';
  static const String calExportEvents = 'app.calExport.events';
  static const String calExportDays = 'app.calExport.days';
  static const String calExportKinds = 'app.calExport.kinds';
  static const String calExportChildren = 'app.calExport.children';
  static const String calExportScope = 'app.calExport.scope';
  static const String calExportScopeFamily = 'app.calExport.scopeFamily';
  static const String calExportScopeMine = 'app.calExport.scopeMine';
  static const String calExportReminders = 'app.calExport.reminders';
  static const String calExportRemindersHint = 'app.calExport.remindersHint';
  static const String calExportCountOne = 'app.calExport.countOne';
  static const String calExportCountMany = 'app.calExport.countMany';
  static const String calExportEmpty = 'app.calExport.empty';
  static const String calExportSubmit = 'app.calExport.submit';
  static const String calExportTip = 'app.calExport.tip';
  static const String calExportPremium = 'app.calExport.premium';
  static const String calExportDone = 'app.calExport.done';
  static const String calExportError = 'app.calExport.error';
  static const String calExportHandoff = 'app.calExport.handoff';
  static const String calExportHandoffNoTime = 'app.calExport.handoffNoTime';
  static const String calExportWith = 'app.calExport.with';
  static const String calExportCalendarName = 'app.calExport.calendarName';
  static const String calExportPremiumBenefit = 'app.calExport.premiumBenefit';
  // F-119: the F-114 conveniences are Premium.
  static const String swapToolsPremiumMark = 'app.swapTools.premiumMark';
  static const String swapToolsLockedTooltip = 'app.swapTools.lockedTooltip';
  static const String swapToolsPremiumBenefit = 'app.swapTools.premiumBenefit';

  static const List<String> allKeys = [
    sessionRestoredExpired,
    sessionExpired,
    errCalendarLoad,
    sheetNoResponsible,
    sheetPlanned,
    sheetHandoffAt,
    sheetNote,
    sheetWhoQuestion,
    sheetSave,
    errDaySave,
    errSwapPendingExists,
    errConcurrentSaveRetry,
    editorRetroBeyondFree,
    editorRetroBeyondPremium,
    bulkProgressSaving,
    wizErrTooFewBlocks,
    wizErrBlockDays,
    wfProgressProcessing,
    commonShare,
    commonMoreActions,
    sudoErrCooldown,
    sudoErrNoSession,
    sudoErrWrongPassword,
    sudoErrGeneric,
    sudoErrConnection,
    sudoSendCode,
    sudoSendingCode,
    sudoCodeSentTo,
    sudoCodeLabel,
    sudoUsePassword,
    sudoErrCodeShape,
    sudoErrCodeSend,
    profErrNameTooShort,
    profErrPasswordShort,
    rolesCreateTitle,
    rolesEditTitle,
    rolesToastUpdated,
    rolesNoEmoji,
    inviteErrRoleRequired,
    shellUnderConstructionTitle,
    shellUnderConstructionBody,
    storeManage,
    storeRestore,
    storeUnavailable,
    storePending,
    storeErrPurchase,
    storeToastActive,
    authGoogle,
    authGoogleErr,
    onbFounderTitle,
    onbFounderSubtitle,
    onbFounderCta,
    onbClaimCta,
    onbSubmitting,
    onbSwitchAccount,
    onbSignedInAs,
    onbErrGeneric,
    signupStep,
    signupStepAccount,
    signupStepFamily,
    signupContinue,
    signupBack,
    roleOther,
    roleOtherTitle,
    profLoginMethod,
    profLoginMethodGoogle,
    profLoginMethodNote,
    profLoginMethodsIntro,
    profLoginMethodPassword,
    profLoginMethodPasswordNote,
    profLoginMethodGoogleLinkedNote,
    profLoginMethodGoogleNeutralNote,
    profLoginMethodOther,
    profLoginMethodOtherNote,
    profEditData,
    profPasswordSummary,
    profSetPasswordAction,
    profSetPasswordTitle,
    profSetPasswordLead,
    profSetPasswordDone,
    pushTitle,
    pushHintOff,
    pushHintOn,
    pushHintUnsupported,
    pushHintInstallIos,
    pushInstallHow,
    pushHintNeedsSafari,
    pushHintReallowApp,
    pushHintReallowIos,
    pushHintReallowBrowser,
    pushHintUnsupportedHere,
    pushEnable,
    pushTodayMessage,
    pushTodayAction,
    pushTodayDismiss,
    pushDisable,
    pushStatusOnTooltip,
    pushToastOn,
    pushToastOff,
    pushErrEnable,
    cardPlanTitle,
    cardPlanHint,
    cardPlanAction,
    registerChildName,
    registerChildNameHint,
    tourTodayTitleNamed,
    swapAskKeepNamed,
    swapAskTakeNamed,
    noticeRequestPickupNamed,
    noticeRequestKeepNamed,
    noticeMinePickupNamed,
    noticeMineKeepNamed,
    famInviteEmailUnsentBadge,
    famInviteEmailUnsentHint,
    famShareAgain,
    inviteHelpTitle,
    inviteHelpTitleNamed,
    inviteHelpIntro,
    inviteMailedTitle,
    inviteMailedTo,
    inviteMailedAlso,
    inviteMailedShare,
    inviteMailedLater,
    inviteHelpMessageLabel,
    inviteHelpLinkNote,
    inviteHelpChipShort,
    inviteHelpChipExplain,
    inviteHelpChipChild,
    inviteHelpChipSteps,
    inviteHelpHello,
    inviteHelpHelloAnon,
    inviteHelpWhatsApp,
    inviteHelpCopy,
    inviteHelpCopied,
    inviteHelpMsgShort,
    inviteHelpMsgShortNoChild,
    inviteHelpMsgExplain,
    inviteHelpMsgExplainNoChild,
    inviteHelpMsgChild,
    inviteHelpMsgChildNoChild,
    inviteHelpMsgSteps,
    inviteHelpMsgStepsNoChild,
    inviteHelpImageToggle,
    shareWithImage,
    shareTextOnlyWhatsApp,
    shareImageDropped,
    inviteHelpImageNote,
    inviteHelpImageTitle,
    inviteHelpImageTitleNoChild,
    inviteHelpImageRange,
    inviteHelpImageUnplanned,
    inviteHelpImageFooter,
    inviteTipsTitle,
    inviteTipPlanFirst,
    inviteTipTalkFirst,
    inviteTipChild,
    inviteTipChildNoName,
    inviteTipFree,
    inviteTipTime,
    inviteTipIfNot,
    famInviteHelpMenu,
    notifInviteHelpAction,
    notifSendInviteAction,
    famShareInvite,
    famInviteByEmail,
    famInviteLinkLabel,
    famInviteLinkBadge,
    famInviteLinkHint,
    famNoInviteBadge,
    famNoInviteHint,
    famAddAndShare,
    famInviteEmailOptionalLink,
    famInviteEmailTaken,
    registerMigrationOtherEmail,
    premAdminNamedOne,
    premAdminNamedMany,
    premAskAdmin,
    premAskAdmins,
    premAskAdminSent,
    frozenDayStarted,
    calDayStartedAwaitingYou,
    notifTagDayStartedShort,
    famPendingBadge,
    famPendingHint,
    famInviteName,
    famInviteNameHint,
    famInviteEmailOptional,
    famAddWithoutInvite,
    famPendingAdded,
    famPendingInvite,
    famPendingInviteTitle,
    famPendingRemove,
    famPendingRemoveConfirm,
    famPendingRemoved,
    famPendingRemoveTitle,
    famRevokeTitle,
    famRevokeConfirm,
    famAttachInvite,
    famAttachTitle,
    famAttachHint,
    famAttached,
    inviteErrNameRequired,
    soloCarerLabel,
    soloCarerHint,
    soloMarkSwapped,
    soloMarkSwappedHint,
    soloBulkCarerLabel,
    soloBulkKeep,
    soloBulkMarkSwapped,
    soloBulkMarkSwappedHint,
    soloWizReplaceHint,
    soloClearMonthBodyOne,
    soloClearMonthBodyMany,
    sheetSwapUnavailablePending,
    calMemberPending,
    onbStepInviteHintPending,
    auditActionPendingAdded,
    auditActionPendingRemoved,
    auditActionPendingClaimed,
    handoffBanner,
    handoffOpen,
    handoffDismiss,
    playInviteBanner,
    playInviteOpen,
    playInviteDismiss,
    installHintBanner,
    installHintHow,
    installHintDismiss,
    installHintTitle,
    installHintSubtitle,
    installHintStepShare,
    installHintStepAdd,
    installHintNote,
    offlineStrip,
    offlineStripNoData,
    offlineMonthNotLoaded,
    offlineWriteBlocked,
    famPlanRow,
    helpTitle,
    helpProfileRowSub,
    helpLoginLink,
    helpIntro,
    helpCategoryLabel,
    helpCatQuestion,
    helpCatProblem,
    helpCatSuggestion,
    helpCatPrivacy,
    helpCatOther,
    helpMessageLabel,
    helpMessageHint,
    helpMessageTooShort,
    helpEmailLabel,
    helpEmailInvalid,
    helpReplyTo,
    helpDiagLabel,
    helpDiagHelper,
    helpDiagPreview,
    helpDiagVersion,
    helpDiagChannel,
    helpDiagPlatform,
    helpDiagLanguage,
    helpDiagRoute,
    helpSend,
    helpSentTitle,
    helpSentBody,
    helpBack,
    helpErrRateLimited,
    helpErrSendFailed,
    helpErrOffline,
    helpErrFailed,
    helpMailtoLead,
    famPlanRowFree,
    famPlanRowTrialOne,
    famPlanRowTrialMany,
    famPlanRowPremiumUntil,
    famPlanRowPremium,
    famAdminRow,
    famAdminRowOn,
    famAdminRowOff,
    famDelReqUnavailable,
    appearanceLabel,
    appearanceHint,
    appearanceAriaLabel,
    appearanceLight,
    appearanceDark,
    appearanceSystem,
    noticeAction,
    noticeTitle,
    noticeSubtitle,
    noticeReasonLabel,
    noticeReasonDelay,
    noticeReasonMedical,
    noticeReasonTraffic,
    noticeReasonOther,
    noticeEtaLabel,
    noticeEtaMinutes,
    noticeEtaNone,
    noticeRequestLabel,
    noticeRequestInfo,
    noticeRequestPickup,
    noticeRequestKeep,
    noticeConsequenceInfo,
    noticeConsequencePickup,
    noticeConsequenceKeep,
    noticeConsequenceKeepClearsEta,
    noticeConsequenceKeepNotMyDay,
    noticeNoteLabel,
    noticeNoteHint,
    noticeSend,
    noticeCapHint,
    noticeCapReached,
    noticeSent,
    noticeErrSend,
    noticeCancel,
    noticeCancelConfirm,
    noticeCancelKeep,
    noticeCancelled,
    noticeErrCancel,
    noticeAnswerTitle,
    noticeAnswerHelping,
    noticeAnswerKeeping,
    noticeAnswerHelpingWhat,
    noticeAnswerKeepingWhat,
    noticeAnswerNoteLabel,
    noticeAnswerNoteHint,
    noticeAnswerSend,
    noticeAnsweredHelping,
    noticeAnsweredKeeping,
    noticeErrAnswer,
    adminOfferEditPastDay,
    adminOfferClearDay,
    adminOfferChangePlanned,
    adminOfferBulkClear,
    adminOfferBulkOverwrite,
    adminOfferWizardReplace,
    adminOfferClearMonth,
    adminOfferHow,
    adminOfferCorrectPlan,
    adminOfferBulkBanner,
    dayAccountErrEmpty,
    dayAccountErrTooLong,
    dayAccountByline,
    dayAccountCorrected,
    dayAccountSection,
    dayAccountAction,
    dayAccountFieldLabel,
    dayAccountFieldHint,
    dayAccountAppendOnly,
    dayAccountSave,
    dayAccountCorrect,
    dayAccountCorrecting,
    dayAccountOutOfWindow,
    dayAccountCapLeftOne,
    dayAccountCapLeftMany,
    dayAccountCapReached,
    dayAccountSaved,
    dayAccountErrSave,
    dayAccountErrLoad,
    historySearchLabel,
    historySearchHint,
    historySearchAction,
    historySearchClear,
    historySearchEmpty,
    historySearchCountOne,
    historySearchCountMany,
    historySearchError,
    historySearchKindSwapMessage,
    historySearchKindSwapNote,
    historySearchByline,
    dayAccountSearchKind,
    dayAccountSearchKindReply,
    noticeSearchKind,
    agendaSearchKind,
    dayAccountReplyAction,
    dayAccountReplyFieldLabel,
    dayAccountReplyFieldHint,
    dayAccountReplyAppendOnly,
    dayAccountReplySave,
    dayAccountReplyCorrecting,
    dayAccountReplyByline,
    dayAccountReplySaved,
    dayAccountReplyErrSave,
    dayAccountReplyErrEmpty,
    dayAccountReplyErrTooLong,
    dayAccountReplyAuditNew,
    dayAccountReplyAuditCorrection,
    pdfDayAccountReplyLine,
    pdfDayAccountReplyCorrectionLine,
    dayAccountAuditNew,
    dayAccountAuditCorrection,
    pdfDayAccountsSection,
    pdfDayAccountsLead,
    pdfDayAccountsEmpty,
    pdfDayAccountLine,
    pdfDayAccountCorrectionLine,
    famChildRow,
    famChildRowEmpty,
    childAnd,
    childTitle,
    childLead,
    childEmpty,
    childAdminOnly,
    childNameLabel,
    childAdd,
    editorNoSwap,
    agendaCellAria,
    agendaCellAriaMore,
    childRename,
    childRemove,
    childRemoveConfirm,
    childAdded,
    childRenamed,
    childRemoved,
    childErrLoad,
    childAddAnother,
    childFreeCapOne,
    childFreeCapMany,
    childMaxCap,
    childPlanTitle,
    childPlanSingle,
    childPlanPerChild,
    childPlanNeedsTwo,
    childPlanToPerChild,
    childPlanToPerChildConfirm,
    childPlanToSingle,
    childPlanToSingleLead,
    childPlanUseChild,
    childPlanSwitched,
    calLaneAll,
    calLaneAllShort,
    calPlanEndAction,
    calPlanHoleMany,
    calPlanHoleOne,
    calPlanHoleChild,
    calPlanHoleDismiss,
    calLanePickFirst,
    handoffReminderTitle,
    handoffReminderIntro,
    handoffReminderOff,
    handoffReminderEve,
    handoffReminderMorning,
    handoffReminderHoursOne,
    handoffReminderHoursMany,
    handoffReminderNoTime,
    handoffReminderTurnOn,
    handoffReminderLater,
    handoffReminderOnDone,
    handoffReminderOffDone,
    handoffReminderStrip,
    handoffReminderStripAction,
    profNotificationsTitle,
    profNotificationsHint,
    pushPrefsTitle,
    pushPrefsIntro,
    pushPrefsSwaps,
    pushPrefsSwapsOn,
    pushPrefsSwapsOff,
    pushPrefsFamily,
    pushPrefsFamilyDetail,
    pushPrefsQuiet,
    pushPrefsQuietDetail,
    pushPrefsQuietFrom,
    pushPrefsQuietTo,
    pushPrefsQuietSame,
    pushPrefsQuietOn,
    pushPrefsQuietOff,
    pushPrefsErrLoad,
    calLaneEditDay,
    calLanePending,
    calLaneWith,
    editorAlsoFor,
    frozenApproveAll,
    quickSwapAlreadyOne,
    quickSwapAlreadyMany,
    agendaSection,
    agendaKindSchool,
    agendaKindHealth,
    agendaKindMedicine,
    agendaKindActivity,
    agendaKindFree,
    agendaKindNote,
    agendaPushCategory,
    agendaPushCategoryDetail,
    agendaKindOther,
    agendaAdd,
    agendaEmpty,
    agendaNewTitle,
    agendaEditTitle,
    agendaKindLabel,
    agendaChildLabel,
    agendaStartLabel,
    agendaEndLabel,
    agendaNoTime,
    agendaClearTime,
    agendaBodyLabel,
    agendaNoteBodyLabel,
    agendaDelete,
    agendaDeleteConfirm,
    agendaSaved,
    agendaDeleted,
    agendaErrLoad,
    agendaFreeNotesOne,
    agendaFreeNotesMany,
    agendaReadOnlyPast,
    agendaReadOnlyPremium,
    agendaTakeAwayOpen,
    agendaTakeAwayTitle,
    agendaTakeAwayLead,
    agendaReminderOff,
    agendaReminderOffDone,
    agendaFreePlanLine,
    agendaNoChildAdmin,
    agendaNoChildMember,
    agendaBy,
    agendaFromObservation,
    agendaAuditAdded,
    agendaAuditDeleted,
    agendaPdfSection,
    agendaPdfLead,
    agendaPdfEmpty,
    viewerBadge,
    viewerSection,
    viewerInviteButton,
    viewerReadOnly,
    viewerInviteLead,
    viewerInviteNeedsEmail,
    viewerFreeCapOne,
    viewerFreeCapMany,
    viewerMaxCap,
    viewerInviteSent,
    viewerPromote,
    viewerPromoteConfirm,
    viewerPromoted,
    viewerRemove,
    viewerRemoveConfirm,
    viewerRemoved,
    viewerLeaveBody,
    viewerLeaveButton,
    viewerInvitedBody,
    welcomeTitle,
    welcomeLead,
    welcomeSees,
    welcomeSeen,
    welcomeRecord,
    welcomeAction,
    viewerWelcomeSees,
    viewerWelcomeLimits,
    viewerWelcomeSeen,
    invitePreviewHello,
    invitePreviewHelloAnon,
    invitePreviewLeadChild,
    invitePreviewLeadFamily,
    invitePreviewRole,
    invitePreviewCalendarTitle,
    invitePreviewStripChild,
    invitePreviewYourDays,
    invitePreviewChangeTitle,
    invitePreviewChangeSees,
    invitePreviewChangeSwap,
    invitePreviewChangeRecord,
    invitePreviewSeenTitle,
    invitePreviewSeen,
    invitePreviewFree,
    invitePreviewLearnMore,
    invitePreviewAccept,
    invitePreviewLater,
    invitePreviewLaterTitle,
    invitePreviewLaterBody,
    invitePreviewLaterBack,
    invitePreviewDecline,
    invitePreviewDeclineAskTitle,
    invitePreviewDeclineAskBody,
    invitePreviewDeclineBack,
    invitePreviewDeclineError,
    invitePreviewDeclinedBody,
    invitePreviewDeclinedAgainTitle,
    invitePreviewDeclinedAgainBody,
    invitePreviewDeclineSomeone,
    famInviteChildName,
    famInviteChildHint,
    famInviteChildHelp,
    invitePreviewExample,
    invitePreviewSwapExample,
    invitePreviewHistoryExample,
    invitePreviewHistoryWhen,
    invitePreviewSeenExample,
    attestPageTitle,
    attestValid,
    attestPending,
    attestRevoked,
    attestExpired,
    attestUnknown,
    attestError,
    attestIssuedAt,
    attestPeriod,
    attestValidUntil,
    attestFingerprint,
    attestSummary,
    attestDaysPlanned,
    attestDaysBy,
    attestDaysSwapped,
    attestSwaps,
    attestDayAccounts,
    attestInitialsNote,
    attestCompare,
    attestCompareHint,
    attestMatch,
    attestMismatch,
    attestNoPicker,
    attestSection,
    attestSectionLead,
    attestRowState,
    attestStateValid,
    attestStatePending,
    attestStateRevoked,
    attestStateExpired,
    attestRevoke,
    attestRevokeConfirm,
    attestRevoked2,
    attestHashFailed,
    agendaNotifyLabel,
    agendaNotifyNone,
    agendaNotifySelf,
    agendaNotifyResponsible,
    agendaNotifyFamily,
    agendaNotifyPush,
    agendaNotifyInApp,
    agendaNotifyLead,
    agendaRemindLabel,
    agendaRemindNone,
    agendaRemindAtStart,
    agendaRemindBefore,
    agendaRemindNeedsStart,
    agendaRemindHoursBefore,
    agendaRemindDayBefore,
    agendaRemindEve,
    agendaRepeat,
    agendaRepeatLead,
    agendaRepeatDays,
    agendaRoutineApplied,
    agendaRoutinePart,
    agendaRoutineEdit,
    agendaRoutineEditTitle,
    agendaRoutineEditLead,
    agendaRoutineStop,
    agendaRoutineStopConfirm,
    agendaRoutineStopped,
    agendaAuditRoutineAdded,
    agendaAuditRoutineDeleted,
    expenseNav,
    expenseLead,
    expenseErrLoad,
    expenseOff,
    expenseViewer,
    expensePremium,
    expenseAdd,
    expenseEdit,
    expenseEmpty,
    expenseEmptyBody,
    expenseGroupFamily,
    expenseGroupLabel,
    expenseBalanceEven,
    expensePays,
    expenseSettle,
    expenseSettleTitle,
    expenseSettleLead,
    expenseSettleTo,
    expenseAmount,
    expenseSettleSent,
    expensePending,
    expensePendingToMe,
    expensePendingFromMe,
    expensePendingOthers,
    expenseConfirm,
    expenseReject,
    expenseTakeBack,
    expenseConfirmed,
    expenseRejected,
    expenseTakenBack,
    expenseMyBalance,
    expenseHeadOwe,
    expenseHeadGets,
    expenseRowYouOwe,
    expenseRowOwesYou,
    expenseOthers,
    expensePay,
    expenseRemind,
    expenseReminded,
    expenseSettleOver,
    expenseMovements,
    expenseFilterAll,
    expenseFilterExpenses,
    expenseFilterPayments,
    expensePaymentRow,
    expenseYouLent,
    errFamilyLoad,
    adminModeOnlyAdmins,
    famReferralCopy,
    chatPreviewShow,
    chatPreviewHide,
    chatPreviewShown,
    chatPreviewHidden,
    chatPushCategory,
    chatPushCategoryDetail,
    familyTimeSuffix,
    adminConfirmGrantTitle,
    adminConfirmRevokeTitle,
    adminConfirmGrantIntro,
    adminConfirmRevokeIntro,
    adminPowerInvite,
    adminPowerAdmins,
    adminPowerPastDays,
    adminPowerFamily,
    adminConfirmGrantWarning,
    adminConfirmNotice,
    adminConfirmContinue,
    errNotificationsLoad,
    expenseYourShare,
    expenseNotYours,
    expenseYouPaid,
    expenseYouReceived,
    expenseRow,
    expenseDesc,
    expenseCategory,
    expenseDate,
    expensePaidBy,
    expenseSplit,
    expenseSplitEqual,
    expenseSplitExact,
    expenseSplitPercent,
    expenseSplitShares,
    expenseParticipants,
    expenseValueExact,
    expenseValuePercent,
    expenseValueShares,
    expenseShareOf,
    expenseErrNoParts,
    expenseErrExact,
    expenseErrPercent,
    expenseErrZero,
    expenseErrAmount,
    expenseErrMax,
    expenseErrDesc,
    expenseErrDescLong,
    expenseSaved,
    expenseDelete,
    expenseDeleteConfirm,
    expenseDeleted,
    expenseDetailSplit,
    expenseChanges,
    expenseChangeCreated,
    expenseChangeUpdated,
    expenseChangeDeleted,
    expenseOpen,
    notifChatUnreadOne,
    notifChatUnreadMany,
    notifOpenChat,
    notifAgendaSeeDay,
    notifSeeMemberProfile,
    notifSeeOwnProfile,
    dayAccountNotifSee,
    expenseNavPending,
    expenseFormerMember,
    expensePdfSection,
    expensePdfLead,
    expensePdfEmpty,
    expensePdfTotals,
    expensePdfSettlements,
    expensePdfSettlement,
    expensePdfChanges,
    expensePdfChange,
    expensePdfUpdated,
    expensePdfDeleted,
    swapOnDayFem,
    swapOnDayMasc,
    swapOfDayFem,
    swapOfDayMasc,
    swapAskKeep,
    swapAskTake,
    swapAskRevert,
    swapRowMessage,
    swapRowDetails,
    cardRequestsSee,
    cardRequestsMoreOne,
    cardRequestsMore,
    cardRequestsMany,
    cardRequestsAnswer,
    editorAskSwap,
    editorSendRequest,
    editorClearDayConfirm,
    calAskSwap,
    calAskSwapPick,
    previewEnter,
    previewExit,
    previewTitle,
    previewExitAppliedOne,
    previewExitAppliedMany,
    previewTapHint,
    previewFailed,
    previewCellAria,
    previewCellRemovedAria,
    previewSeeInCalendar,
    pendingSummaryTitle,
    pendingSummaryHelloOne,
    pendingSummaryHelloMany,
    pendingSummaryHelloOneAnon,
    pendingSummaryHelloManyAnon,
    pendingSummaryLineKeep,
    pendingSummaryLineKeepChild,
    pendingSummaryLineRevert,
    pendingSummaryLineRevertChild,
    pendingSummaryLineCleared,
    pendingSummaryLineClearedChild,
    pendingSummaryLineHandoff,
    pendingSummaryMoreOne,
    pendingSummaryMoreMany,
    pendingSummaryDeadlineOne,
    pendingSummaryDeadlineMany,
    pendingSummaryLinkLead,
    pendingSummarySend,
    pendingSummarySendTo,
    pendingSummarySheetTitle,
    pendingSummarySheetIntro,
    pendingSummaryLinkNote,
    pendingSummaryImageToggle,
    pendingSummaryImageTitle,
    pendingSummaryImageTitleOne,
    pendingSummaryImagePending,
    pendingSummaryImageMoreOne,
    pendingSummaryImageMoreMany,
    pendingSummaryImageAria,
    pendingSummaryPickTitle,
    pendingSummaryPickOne,
    pendingSummaryPickMany,
    pendingSummaryTodayOne,
    pendingSummaryTodayMany,
    pendingSummaryTodayManyPeople,
    pendingSummaryBarTooltip,
    pendingSummaryFailed,
    approveAllAction,
    approveAllTitle,
    approveAllIntro,
    approveAllYou,
    approveAllNoteHint,
    approveAllDoneOne,
    approveAllDoneMany,
    approveAllSkippedOne,
    approveAllSkippedMany,
    approveAllNoneLeft,
    cardPendingTodayLine,
    cardPendingTodayBody,
    cardPendingTodayYouStay,
    cardPendingTodayUntilYou,
    cardPendingTodayYouUntilYou,
    cardPendingTodayCancel,
    noticeMineInfo,
    noticeMinePickup,
    noticeMineKeep,
    noticeQuickAction,
    auditSwapAsked,
    pdfSwapAsked,
    sumPlannedToDate,
    sumPlannedRemaining,
    sumFutureAccepted,
    chatPdfNotRead,
    expensePdfChild,
    pdfChangeFromTo,
    pdfReadyAnnounce,
    pdfChildrenPick,
    attestRetry,
    wizPreset311,
    wizPreset321611,
    wizAnchoredStart,
    wizContinues,
    wizPhasedStart,
    errHandoffParty,
    noticeHandoffPartyOnly,
    noticeHandoffPartySend,
    noticeHandoffPartySendLink,
    noticeHandoffPartyChat,
    noticePushCategory,
    noticePushCategoryDetail,
    swapStoryAsked,
    swapStoryApproved,
    swapStoryAuto,
    swapStorySeeHistory,
    frozenViewDay,
    frozenAlreadyResolved,
    errConflictReloaded,
    expenseDiffLine,
    expenseDiffAmount,
    expenseDiffSplit,
    expenseDiffShare,
    expenseDiffNone,
    expenseAnswerYesTitle,
    expenseAnswerNoTitle,
    expenseAnswerYesAsk,
    expenseAnswerNoAsk,
    expenseAnswerNote,
    expenseAnswerNoteHint,
    expenseReference,
    expenseReferenceHint,
    expenseReferenceLine,
    expenseNoteLine,
    expenseBadgeRejected,
    expenseBadgeCancelled,
    expenseOutOfBalance,
    expensePdfUnconfirmed,
    expensePdfUnconfirmedLine,
    expensePdfStatusPending,
    expensePdfStatusRejected,
    expensePdfStatusCancelled,
    chatNav,
    chatTabChat,
    chatTabNotifications,
    chatTabCount,
    chatNotice,
    chatEmpty,
    chatHint,
    chatSend,
    chatReply,
    chatQuoting,
    chatCancelQuote,
    chatCiteDay,
    chatCitedDay,
    chatRemoveDay,
    chatReadBy,
    chatNotRead,
    chatReadEntry,
    chatSearch,
    chatSearchClose,
    chatComposerPermanent,
    chatShowInThread,
    chatOpenQuoted,
    chatGoToDate,
    chatSearchEmpty,
    chatLoadOlder,
    premMethodPlay,
    viewerDeletionNoVote,
    leavingLoadFailed,
    profLeaveBilling,
    profLeaveCancelFirst,
    chatUnmute,
    chatNewOne,
    chatNewMany,
    authResendConfirmation,
    authResendSent,
    authResendWait,
    authLinkExpired,
    pendingLinkLoginNote,
    registerCheckSpam,
    registerFixEmail,
    registerInviteEmailHelper,
    registerInviteConfirmJoins,
    updatePwdRequestNew,
    authErrSamePassword,
    inviteUnreachableTitle,
    inviteUnreachableBody,
    inviteRetry,
    inviteEmailMismatch,
    inviteSignedInTitle,
    inviteSignedInBody,
    inviteSignedInTitleLink,
    inviteSignedInBodyLink,
    inviteSignOutContinue,
    inviteNotNow,
    inviteAcceptedTitle,
    inviteAcceptedBody,
    inviteOfferTitle,
    inviteOfferBody,
    inviteOfferJoin,
    loginInvitedHint,
    chatMute,
    chatMuteLead,
    chatMuted,
    chatUnmuted,
    chatReadOnly,
    chatPremium,
    chatOff,
    chatErrLoad,
    chatTooLong,
    chatYou,
    chatFormerMember,
    chatSendFailed,
    chatPdfInclude,
    chatExport,
    chatExportTitle,
    chatExportLead,
    chatExportQr,
    chatExportPremium,
    chatPdfSection,
    chatPdfLead,
    chatPdfEmpty,
    chatPdfReply,
    agendaPremiumBenefit,
    attestPremiumBenefit,
    expensePremiumBenefit,
    chatPremiumBenefit,
    freePlanTitle,
    freePlanLead,
    freePlanStays,
    freePlanHorizon,
    expenseFreePlanLine,
    expensePushCategory,
    expensePushCategoryDetail,
    chatFreePlanLine,
    viewerPremiumBenefit,
    famReferralTitle,
    famReferralRule,
    famReferralShareText,
    calExportAction,
    calExportLead,
    calExportPeriod,
    calExportPeriodMonth,
    calExportPeriodYear,
    calExportPeriodCustom,
    calExportFrom,
    calExportTo,
    calExportPeriodInvalid,
    calExportLayers,
    calExportHandoffs,
    calExportHandoffsHint,
    calExportEvents,
    calExportDays,
    calExportKinds,
    calExportChildren,
    calExportScope,
    calExportScopeFamily,
    calExportScopeMine,
    calExportReminders,
    calExportRemindersHint,
    calExportCountOne,
    calExportCountMany,
    calExportEmpty,
    calExportSubmit,
    calExportTip,
    calExportPremium,
    calExportDone,
    calExportError,
    calExportHandoff,
    calExportHandoffNoTime,
    calExportWith,
    calExportCalendarName,
    calExportPremiumBenefit,
    swapToolsPremiumMark,
    swapToolsLockedTooltip,
    swapToolsPremiumBenefit,
  ];
}

/// PT-BR — the original text of this client, verbatim from the stage-1 spike.
abstract final class StringsAppPtBr {
  static const Map<String, String> values = {
    KApp.sessionRestoredExpired: 'Sua sessão anterior expirou.',
    KApp.sessionExpired: 'Sessão expirada — saia e entre novamente.',
    KApp.errCalendarLoad: 'Não foi possível carregar o calendário.',
    KApp.sheetNoResponsible: 'Dia sem responsável definido.',
    KApp.sheetPlanned: 'Planejado: {0}',
    KApp.sheetHandoffAt: 'Entrega às {0}',
    KApp.sheetNote: 'Observação: {0}',
    KApp.sheetWhoQuestion: 'Quem fica com a criança neste dia?',
    KApp.sheetSave: 'Salvar',
    KApp.errDaySave: 'Não foi possível salvar o dia.',
    KApp.errSwapPendingExists:
        'Já existe uma solicitação pendente para este dia — o calendário foi '
            'atualizado.',
    KApp.errConcurrentSaveRetry:
        'Outro responsável salvou este dia primeiro — atualize o calendário e '
            'tente novamente.',
    KApp.editorRetroBeyondFree:
        'O plano gratuito corrige apenas os últimos {0} dias. Ative o Premium '
            'para corrigir dias mais antigos (até {1} meses).',
    KApp.editorRetroBeyondPremium:
        'Correções retroativas vão até {0} meses atrás.',
    KApp.bulkProgressSaving: 'Salvando {0}/{1}...',
    KApp.wizErrTooFewBlocks: 'O ciclo deve ter pelo menos 1 bloco.',
    KApp.wizErrBlockDays: 'Cada bloco deve ter pelo menos 1 dia.',
    KApp.wfProgressProcessing: 'Processando {0}/{1}...',
    KApp.commonShare: 'Compartilhar',
    KApp.commonMoreActions: 'Mais ações',
    KApp.sudoErrCooldown: 'Muitas tentativas. Aguarde {0} segundos.',
    KApp.sudoErrNoSession: 'Sessão inválida. Entre novamente.',
    KApp.sudoErrWrongPassword: 'Senha incorreta.',
    KApp.sudoErrGeneric: 'Não foi possível confirmar. Tente novamente.',
    KApp.sudoErrConnection:
        'Falha na conexão com o servidor. Verifique sua internet e tente '
            'novamente.',
    KApp.sudoSendCode: 'Receber um código por e-mail',
    KApp.sudoSendingCode: 'Enviando...',
    KApp.sudoCodeSentTo:
        'Enviamos um código para {0}. Ele vale por {1} minutos.',
    KApp.sudoCodeLabel: 'Código de 6 dígitos',
    KApp.sudoUsePassword: 'Confirmar com a senha',
    KApp.sudoErrCodeShape: 'O código tem 6 dígitos.',
    KApp.sudoErrCodeSend:
        'Não foi possível enviar o código. Tente novamente.',
    KApp.profErrNameTooShort: 'Informe um nome com pelo menos 2 caracteres.',
    KApp.profErrPasswordShort: 'A senha precisa ter pelo menos 8 caracteres.',
    KApp.rolesCreateTitle: 'Criar papel',
    KApp.rolesEditTitle: 'Editar papel',
    KApp.rolesToastUpdated: 'Papel atualizado!',
    KApp.rolesNoEmoji: 'Sem emoji',
    KApp.inviteErrRoleRequired: 'Selecione o papel da pessoa convidada.',
    KApp.shellUnderConstructionTitle: 'Em construção',
    KApp.shellUnderConstructionBody:
        'Esta tela chega em uma próxima atualização.',
    KApp.storeManage: 'Gerenciar assinatura no Google Play',
    KApp.storeRestore: 'Já assinei — restaurar compra',
    KApp.storeUnavailable:
        'A loja não respondeu agora. Tente de novo em instantes — se você já '
            'assinou, seu Premium continua valendo.',
    KApp.storePending:
        'Estamos confirmando sua compra com o Google. Isso costuma levar '
            'alguns segundos.',
    KApp.storeErrPurchase:
        'Não foi possível concluir a compra. Nada foi cobrado sem confirmação '
            'do Google.',
    KApp.storeToastActive: 'Premium ativo!',
    KApp.authGoogle: 'Continuar com Google',
    KApp.authGoogleErr:
        'Não foi possível abrir o login do Google. Tente novamente.',
    KApp.onbFounderTitle: 'Complete seu cadastro',
    KApp.onbFounderSubtitle:
        'Sua conta Google está pronta. Agora conte quem você é para criar a '
            'sua família.',
    KApp.onbFounderCta: 'Criar minha família',
    KApp.onbClaimCta: 'Entrar na família',
    KApp.onbSubmitting: 'Enviando...',
    KApp.onbSwitchAccount: 'Entrar com outra conta',
    KApp.onbSignedInAs: 'Conectado como {0}',
    KApp.onbErrGeneric: 'Não foi possível concluir o cadastro. Tente novamente.',
    KApp.signupStep: 'Passo {0} de {1} · {2}',
    KApp.signupStepAccount: 'Sua conta',
    KApp.signupStepFamily: 'Sua família',
    KApp.signupContinue: 'Continuar',
    KApp.signupBack: 'Voltar',
    KApp.roleOther: 'Outro…',
    KApp.roleOtherTitle: 'Qual é o seu papel na família?',
    KApp.profLoginMethod: 'Como você entra',
    KApp.profLoginMethodGoogle: 'Conta Google',
    KApp.profLoginMethodNote:
        'Você entra com sua conta Google e ainda não tem uma senha.',
    KApp.profLoginMethodsIntro:
        'Esta conta tem mais de uma porta de entrada. Qualquer uma delas abre '
            'o login sozinha.',
    KApp.profLoginMethodPassword: 'E-mail e senha',
    KApp.profLoginMethodPasswordNote:
        'Seu e-mail e a senha que você define na seção Senha, abaixo.',
    KApp.profLoginMethodGoogleLinkedNote:
        'Abre este login sozinha — mesmo depois de você trocar a senha ou o '
            'e-mail nesta tela.',
    KApp.profLoginMethodGoogleNeutralNote: 'Abre este login sozinha.',
    KApp.profLoginMethodOther: 'Outro provedor: {0}',
    KApp.profLoginMethodOtherNote: 'Abre este login sozinho.',
    KApp.profEditData: 'Editar dados',
    KApp.profSetPasswordAction: 'Definir uma senha',
    KApp.profSetPasswordTitle: 'Definir uma senha',
    KApp.profSetPasswordLead: 'Uma segunda porta de entrada: o seu e-mail e esta senha. A conta Google continua abrindo o login. Para confirmar que é você, peça o código que enviamos ao seu e-mail.',
    KApp.profSetPasswordDone: 'Senha definida. Agora você também entra com o seu e-mail e esta senha.',
    KApp.profPasswordSummary:
        'Senha definida. Altere aqui ou redefina por e-mail.',
    KApp.pushTitle: 'Notificações no celular',
    KApp.pushHintOff:
        'Receba uma notificação quando alguém pedir uma troca ou responder a sua — '
            'mesmo com o app fechado.',
    KApp.pushHintOn: 'Este aparelho recebe notificações de trocas e prazos.',
    KApp.pushHintUnsupported:
        'Notificações no celular funcionam no aplicativo instalado. Aqui no '
            'navegador, você vê tudo nesta tela.',
    KApp.pushHintInstallIos:
        'No iPhone, as notificações só funcionam com o Entrelares na Tela de '
            'Início.',
    KApp.pushInstallHow: 'Como instalar',
    KApp.pushHintNeedsSafari:
        'No iPhone, as notificações só funcionam com o Entrelares na Tela de '
            'Início. Para instalar, abra este endereço no Safari — os passos '
            'que mostramos são os dele.',
    KApp.pushHintReallowApp:
        'As notificações do Entrelares estão bloqueadas neste aparelho. Para '
            'liberar: abra Configurações > Notificações > Notificações de apps, '
            'toque em Entrelares e ative as notificações. Os nomes podem variar '
            'conforme o fabricante.',
    KApp.pushHintReallowIos:
        'As notificações do Entrelares estão bloqueadas neste iPhone. Para '
            'liberar: abra Ajustes > Notificações, toque em Entrelares e ative '
            'Permitir Notificações.',
    KApp.pushHintReallowBrowser:
        'As notificações do Entrelares estão bloqueadas neste navegador. Para '
            'liberar: toque no ícone à esquerda do endereço, ative Notificações '
            'e recarregue a página.',
    KApp.pushHintUnsupportedHere:
        'Este aparelho não recebe notificações do Entrelares. Você continua '
            'vendo tudo nesta tela e por e-mail.',
    KApp.pushEnable: 'Ativar notificações',
    KApp.pushTodayMessage:
        'Ative as notificações: trocas não vêm por e-mail.',
    KApp.pushTodayAction: 'Ativar',
    KApp.pushTodayDismiss: 'Agora não',
    KApp.pushDisable: 'Desativar',
    KApp.pushStatusOnTooltip: 'Notificações no celular: ativadas',
    KApp.pushToastOn: 'Notificações ativadas neste aparelho.',
    KApp.pushToastOff: 'Notificações desativadas neste aparelho.',
    KApp.pushErrEnable:
        'Não foi possível ativar as notificações agora. Você continua recebendo '
            'tudo nesta tela e por e-mail.',
    KApp.cardPlanTitle: 'Nenhum dia planejado ainda',
    KApp.cardPlanHint:
        'O assistente preenche um mês inteiro a partir de um padrão.',
    KApp.cardPlanAction: 'Planejar',
    KApp.registerChildName: 'Primeiro nome da criança (opcional)',
    KApp.registerChildNameHint:
        'Só o primeiro nome. O app passa a dizer o nome no lugar de '
            '"a criança"; dá para cadastrar depois, em Família.',
    KApp.tourTodayTitleNamed: 'Quem está com {0} hoje',
    KApp.swapAskKeepNamed: '{0} pede que você fique com {2} {1}.',
    KApp.swapAskTakeNamed: '{0} pede para ficar com {2} {1}, que é seu dia.',
    KApp.noticeRequestPickupNamed: 'Alguém pode buscar {0}?',
    KApp.noticeRequestKeepNamed: 'Alguém pode ficar com {0} hoje?',
    KApp.noticeMinePickupNamed:
        'Você avisou que {0}{1} e precisa que alguém busque {3}.{2}',
    KApp.noticeMineKeepNamed:
        'Você avisou que {0}{1} e precisa que alguém fique com {3} hoje.{2}',
    KApp.famInviteEmailUnsentBadge: 'E-mail não enviado',
    KApp.famInviteEmailUnsentHint:
        'O e-mail não saiu. Compartilhe o link — pelo WhatsApp costuma '
            'funcionar melhor.',
    KApp.famShareAgain: 'Compartilhar de novo',
    KApp.inviteHelpTitle: 'Enviar o convite',
    KApp.inviteHelpTitleNamed: 'Convite para {0}',
    KApp.inviteHelpIntro: 'Escolha uma mensagem e, se quiser, ajuste do seu jeito. Explicar para que serve o convite e o calendário compartilhado ajuda quem recebe a entender o objetivo.',
    KApp.inviteMailedTitle: 'Convite enviado por e-mail',
    KApp.inviteMailedTo: 'O convite foi para {0}.',
    KApp.inviteMailedAlso: 'Se quiser, você também pode mandar o link pelo WhatsApp ou outro app, com uma mensagem sua.',
    KApp.inviteMailedShare: 'Mandar também',
    KApp.inviteMailedLater: 'Agora não',
    KApp.inviteHelpMessageLabel: 'Sua mensagem',
    KApp.inviteHelpLinkNote: 'O link do convite vai sozinho na última linha: {0}',
    KApp.inviteHelpChipShort: 'Curta',
    KApp.inviteHelpChipExplain: 'Explicativa',
    KApp.inviteHelpChipChild: 'Pela criança',
    KApp.inviteHelpChipSteps: 'Como entrar',
    KApp.inviteHelpHello: 'Oi, {0}.',
    KApp.inviteHelpHelloAnon: 'Oi!',
    KApp.inviteHelpWhatsApp: 'Enviar pelo WhatsApp',
    KApp.inviteHelpCopy: 'Copiar',
    KApp.inviteHelpCopied: 'Mensagem copiada',
    KApp.inviteHelpMsgShort: 'Organizei o calendário de {0} no Entrelares. Se quiser ver os dias e combinar as trocas por lá, é por este link:',
    KApp.inviteHelpMsgShortNoChild: 'Organizei o calendário da criança no Entrelares. Se quiser ver os dias e combinar as trocas por lá, é por este link:',
    KApp.inviteHelpMsgExplain: 'Estou usando o Entrelares para organizar o calendário de {0}: quem fica em cada dia, os horários de entrega e as trocas combinadas, tudo num lugar só. Entrar não tem custo para você, e você vê o mesmo calendário que eu. O convite é este:',
    KApp.inviteHelpMsgExplainNoChild: 'Estou usando o Entrelares para organizar o calendário da criança: quem fica em cada dia, os horários de entrega e as trocas combinadas, tudo num lugar só. Entrar não tem custo para você, e você vê o mesmo calendário que eu. O convite é este:',
    KApp.inviteHelpMsgChild: 'Para a rotina de {0} ficar mais tranquila, montei os próximos dias no Entrelares. Assim fica claro quem fica com {0} em cada dia, e as entregas acontecem sem desencontro. Quando puder, dá uma olhada:',
    KApp.inviteHelpMsgChildNoChild: 'Para a rotina da criança ficar mais tranquila, montei os próximos dias no Entrelares. Assim fica claro quem fica com a criança em cada dia, e as entregas acontecem sem desencontro. Quando puder, dá uma olhada:',
    KApp.inviteHelpMsgSteps: 'Para entrar no calendário de {0} é rápido: 1) abra o link abaixo; 2) crie sua conta — entrar não tem custo para você; 3) pronto, os dias já aparecem para você. Se travar em algum passo, me avise que eu ajudo.',
    KApp.inviteHelpMsgStepsNoChild: 'Para entrar no calendário da criança é rápido: 1) abra o link abaixo; 2) crie sua conta — entrar não tem custo para você; 3) pronto, os dias já aparecem para você. Se travar em algum passo, me avise que eu ajudo.',
    KApp.inviteHelpImageToggle: 'Enviar junto a imagem dos próximos dias',
    KApp.shareWithImage: 'Enviar com a imagem',
    KApp.shareTextOnlyWhatsApp: 'Só o texto no WhatsApp',
    KApp.shareImageDropped: 'A imagem não pôde ir junto: o compartilhar levou só o texto.',
    KApp.inviteHelpImageNote: 'Escolha o WhatsApp no menu de compartilhar: a imagem vai com o texto de legenda.',
    KApp.inviteHelpImageTitle: 'Os próximos dias de {0}',
    KApp.inviteHelpImageTitleNoChild: 'Os próximos dias',
    KApp.inviteHelpImageRange: 'De {0} a {1}',
    KApp.inviteHelpImageUnplanned: 'Ainda sem responsável',
    KApp.inviteHelpImageFooter: 'Organizado no Entrelares',
    KApp.inviteTipsTitle: 'Dicas de como convidar com tranquilidade',
    KApp.inviteTipPlanFirst: 'Planeje os dias antes de convidar: um calendário pronto mostra para que o app serve melhor do que qualquer explicação.',
    KApp.inviteTipTalkFirst: 'Se puder, fale antes. Uma mensagem sua dizendo por que está usando o app chega melhor do que um link sozinho.',
    KApp.inviteTipChild: 'Fale da rotina de {0}, não de vocês dois.',
    KApp.inviteTipChildNoName: 'Fale da rotina da criança, não de vocês dois.',
    KApp.inviteTipFree: 'Conte que entrar não tem custo e que a pessoa vê o mesmo calendário que você.',
    KApp.inviteTipTime: 'Dê tempo, sem insistir. Se o convite expirar, você recebe uma notificação e pode compartilhar de novo.',
    KApp.inviteTipIfNot: 'Se a pessoa não quiser entrar, tudo bem: o calendário continua funcionando com você, os dias planejados para ela ficam como estão, e o convite pode ser enviado de novo mais tarde.',
    KApp.famInviteHelpMenu: 'Ajudar a entender o convite',
    KApp.notifInviteHelpAction: 'Ver mensagens prontas',
    KApp.notifSendInviteAction: 'Mandar o convite',
    KApp.famShareInvite: 'Compartilhar convite',
    KApp.famInviteByEmail: 'Convidar por e-mail',
    KApp.famInviteLinkLabel: 'Convite por link',
    KApp.famInviteLinkBadge: 'Link ativo',
    KApp.famInviteLinkHint: 'Qualquer pessoa com o link pode entrar, uma vez, até {0}.',
    KApp.famNoInviteBadge: 'Sem convite',
    KApp.famNoInviteHint: 'Compartilhe o convite para esta pessoa entrar no aplicativo.',
    KApp.famAddAndShare: 'Adicionar e compartilhar convite',
    KApp.famInviteEmailOptionalLink: 'Opcional: o convite sai como link, para você mandar no WhatsApp. Com o e-mail, ele também vai por e-mail.',
    KApp.famInviteEmailTaken:
        'Este e-mail já tem conta em outra família do Entrelares. Cada e-mail '
            'entra em uma família só: para participar das duas, essa pessoa '
            'usa outro e-mail neste convite.',
    KApp.registerMigrationOtherEmail:
        'Para manter as duas famílias, peça um convite para outro e-mail em '
            'vez de apagar este cadastro.',
    KApp.premAdminNamedOne: '{0} pode assinar o Premium pela família.',
    KApp.premAdminNamedMany: '{0} podem assinar o Premium pela família.',
    KApp.premAskAdmin: 'Pedir ao administrador',
    KApp.premAskAdmins: 'Pedir aos administradores',
    KApp.premAskAdminSent: 'Pedido enviado para {0}.',
    KApp.frozenDayStarted:
        'O DIA JÁ COMEÇOU — sem horário de entrega, o prazo conta da meia-noite',
    KApp.calDayStartedAwaitingYou: 'O dia já começou. Aguardando sua resposta',
    KApp.notifTagDayStartedShort: 'DIA INICIADO',
    KApp.famPendingBadge: 'Ainda não entrou',
    KApp.famPendingHint:
        'Sem conta ainda: você planeja os dias dessa pessoa, e as trocas '
            'ficam disponíveis quando ela entrar.',
    KApp.famInviteName: 'Nome',
    KApp.famInviteNameHint: 'Nome no calendário',
    KApp.famInviteEmailOptional:
        'Opcional: com o e-mail, o convite sai agora. Sem ele, você planeja '
            'os dias e convida depois.',
    KApp.famAddWithoutInvite: 'Adicionar ao calendário',
    KApp.famPendingAdded:
        '{0} já aparece no calendário. Convide quando fizer sentido.',
    KApp.famPendingInvite: 'Convidar',
    KApp.famPendingInviteTitle: 'Convidar {0}',
    KApp.famPendingRemove: 'Remover',
    KApp.famPendingRemoveConfirm:
        'Remover {0} do calendário? Os dias futuros planejados para essa '
            'pessoa serão liberados; os passados ficam no histórico.',
    KApp.famPendingRemoved: '{0} foi removido do calendário.',
    KApp.famPendingRemoveTitle: 'Remover {0}',
    KApp.famRevokeTitle: 'Revogar convite',
    KApp.famRevokeConfirm:
        'Revogar o convite de {0}? O link que essa pessoa recebeu deixa de '
            'funcionar.',
    KApp.famAttachInvite: 'Adicionar ao calendário',
    KApp.famAttachTitle: 'Adicionar {0} ao calendário',
    KApp.famAttachHint:
        'Você já pode planejar os dias dessa pessoa. O convite enviado '
            'continua valendo — é o mesmo link.',
    KApp.famAttached:
        '{0} já aparece no calendário. O convite enviado continua valendo.',
    KApp.inviteErrNameRequired:
        'Informe o nome de quem você está adicionando.',
    KApp.soloWizReplaceHint:
        'Apaga os dias já planejados no período gerado, inclusive os marcados como trocados, e cria o novo plano numa única operação.',
    KApp.soloClearMonthBodyOne:
        '{0} dia planejado de {1} a {2} será apagado, mesmo se marcado como trocado. O histórico não é apagado.',
    KApp.soloClearMonthBodyMany:
        '{0} dias planejados de {1} a {2} serão apagados, inclusive os marcados como trocados. O histórico não é apagado.',
    KApp.soloCarerLabel:
        'Quem fica com este dia',
    KApp.soloCarerHint:
        'Você é a única pessoa com conta nesta família, então a mudança vale na hora, sem pedido. Quando outro responsável entrar, mudar quem fica com um dia volta a precisar da resposta dele.',
    KApp.soloMarkSwapped:
        'Marcar como dia trocado',
    KApp.soloMarkSwappedHint:
        'O plano continua com {0} e o calendário mostra a troca. Desmarcado, o plano do dia muda.',
    KApp.soloBulkCarerLabel:
        'Quem fica com estes dias',
    KApp.soloBulkKeep:
        'Manter como está',
    KApp.soloBulkMarkSwapped:
        'Marcar como dias trocados',
    KApp.soloBulkMarkSwappedHint:
        'O plano de cada dia continua guardado e o calendário mostra a troca. Desmarcado, o plano dos dias muda.',
    KApp.sheetSwapUnavailablePending:
        '{0} ainda não entrou no aplicativo. Você pode mudar o responsável '
            'planejado; a troca fica disponível quando a conta for criada.',
    KApp.calMemberPending: '(pendente)',
    KApp.onbStepInviteHintPending:
        'O outro responsável já está no calendário. Compartilhe o convite '
            'para a outra pessoa entrar no aplicativo.',
    KApp.auditActionPendingAdded: 'Responsável adicionado ao calendário',
    KApp.auditActionPendingRemoved: 'Responsável removido do calendário',
    KApp.auditActionPendingClaimed: 'Responsável entrou pelo convite',
    KApp.handoffBanner: 'Você já tem o app neste aparelho.',
    KApp.handoffOpen: 'Abrir no app',
    KApp.handoffDismiss: 'Agora não',
    KApp.playInviteBanner: 'O Entrelares também tem app Android, na Google Play.',
    KApp.playInviteOpen: 'Instalar',
    KApp.playInviteDismiss: 'Agora não',
    KApp.installHintBanner: 'Coloque o Entrelares na sua Tela de Início.',
    KApp.installHintHow: 'Como fazer',
    KApp.installHintDismiss: 'Agora não',
    KApp.installHintTitle: 'Instalar no iPhone ou iPad',
    KApp.installHintSubtitle:
        'O Entrelares abre como um app, com ícone na sua tela, sem loja. '
            'Dois toques no Safari:',
    KApp.installHintStepShare:
        'Toque no botão <strong>Compartilhar</strong> (quadrado com seta '
            'para cima). Se ele não estiver à vista, toque em '
            '<strong>⋯</strong> e escolha <strong>Compartilhar</strong>.',
    KApp.installHintStepAdd:
        '<strong>Role a lista</strong> até <strong>Adicionar à Tela de '
            'Início</strong>, ative <strong>Abrir como App da Web</strong> (se '
            'aparecer) e toque em <strong>Adicionar</strong>.',
    KApp.installHintNote:
        'Os nomes dos botões podem variar um pouco conforme a versão do iOS.',
    KApp.offlineStrip: 'Sem conexão · dados de {0}',
    KApp.offlineStripNoData: 'Sem conexão · nada carregado ainda',
    KApp.offlineMonthNotLoaded:
        'Sem conexão — este mês ainda não foi carregado neste aparelho.',
    KApp.offlineWriteBlocked:
        'Sem conexão — conecte-se para fazer alterações. Nada foi enviado.',
    // ── U-35 Família split ──
    KApp.famPlanRow: 'Plano e pagamento',
    KApp.helpTitle: 'Ajuda e contato',
    KApp.helpProfileRowSub: 'Tire uma dúvida ou conte um problema',
    KApp.helpLoginLink: 'Precisa de ajuda?',
    KApp.helpIntro: 'Escreva para a equipe do Entrelares — uma dúvida, um problema, uma sugestão. A resposta chega por e-mail.',
    KApp.helpCategoryLabel: 'Sobre o quê?',
    KApp.helpCatQuestion: 'Dúvida',
    KApp.helpCatProblem: 'Problema ou erro',
    KApp.helpCatSuggestion: 'Sugestão',
    KApp.helpCatPrivacy: 'Privacidade e dados',
    KApp.helpCatOther: 'Outro',
    KApp.helpMessageLabel: 'Mensagem',
    KApp.helpMessageHint: 'Conte o que aconteceu ou o que você quer saber.',
    KApp.helpMessageTooShort: 'Escreva pelo menos {0} caracteres.',
    KApp.helpEmailLabel: 'Seu e-mail, para a resposta',
    KApp.helpEmailInvalid: 'Informe um e-mail válido.',
    KApp.helpReplyTo: 'A resposta vai para {0}.',
    KApp.helpDiagLabel: 'Incluir informações técnicas',
    KApp.helpDiagHelper: 'Ajuda a entender um problema. Nunca inclui o seu calendário nem dados da família.',
    KApp.helpDiagPreview: 'Ver o que será enviado',
    KApp.helpDiagVersion: 'Versão',
    KApp.helpDiagChannel: 'Canal',
    KApp.helpDiagPlatform: 'Sistema',
    KApp.helpDiagLanguage: 'Idioma',
    KApp.helpDiagRoute: 'Tela',
    KApp.helpSend: 'Enviar',
    KApp.helpSentTitle: 'Mensagem enviada',
    KApp.helpSentBody: 'Pedido #{0}. Respondemos em até 2 dias úteis, no e-mail {1}.',
    KApp.helpBack: 'Voltar',
    KApp.helpErrRateLimited: 'Você enviou várias mensagens em pouco tempo. Tente de novo mais tarde, ou escreva direto para {0}.',
    KApp.helpErrSendFailed: 'Não conseguimos entregar sua mensagem agora. Escreva direto para {0}.',
    KApp.helpErrOffline: 'Sem conexão. A mensagem não foi enviada — tente de novo quando tiver sinal.',
    KApp.helpErrFailed: 'Não foi possível enviar. Tente de novo, ou escreva para {0}.',
    KApp.helpMailtoLead: 'Prefere escrever por e-mail?',
    KApp.famPlanRowFree: 'Gratuito',
    KApp.famPlanRowTrialOne: 'Avaliação Premium — {0} dia restante',
    KApp.famPlanRowTrialMany: 'Avaliação Premium — {0} dias restantes',
    KApp.famPlanRowPremiumUntil: 'Premium até {0}',
    KApp.famPlanRowPremium: 'Premium',
    KApp.famAdminRow: 'Modo administrador',
    KApp.famAdminRowOn: 'Ativo',
    KApp.famAdminRowOff: 'Desativado',
    KApp.famDelReqUnavailable:
        'Não há pedido de exclusão para abrir aqui. Só um administrador com outros responsáveis na família pode abrir um — e um pedido já aberto aparece na tela Família.',
    // ── U-12 ──
    KApp.appearanceLabel: 'Aparência',
    KApp.appearanceHint:
        'Guardada só neste aparelho. "Sistema" segue o tema que o aparelho '
            'já usa.',
    KApp.appearanceAriaLabel: 'Escolher tema',
    KApp.appearanceLight: 'Claro',
    KApp.appearanceDark: 'Escuro',
    KApp.appearanceSystem: 'Sistema',
    // ── F-52 ──
    KApp.noticeAction: 'Enviar um aviso',
    KApp.noticeTitle: 'Aviso de imprevisto',
    KApp.noticeSubtitle:
        'Para o dia de hoje. Um aviso sozinho não muda quem está com a '
            'criança.',
    KApp.noticeReasonLabel: 'O que aconteceu',
    KApp.noticeReasonDelay: 'Vou atrasar',
    KApp.noticeReasonMedical: 'Imprevisto médico',
    KApp.noticeReasonTraffic: 'Trânsito',
    KApp.noticeReasonOther: 'Outro',
    KApp.noticeEtaLabel: 'Previsão',
    KApp.noticeEtaMinutes: '{0} min',
    KApp.noticeEtaNone: 'Sem previsão',
    KApp.noticeRequestLabel: 'O que você precisa',
    KApp.noticeRequestInfo: 'Só avisando',
    KApp.noticeRequestPickup: 'Alguém pode buscar a criança?',
    KApp.noticeRequestKeep: 'Alguém pode ficar com a criança hoje?',
    KApp.noticeConsequenceInfo:
        'Ninguém precisa responder e o calendário não muda.',
    KApp.noticeConsequencePickup:
        'Quem puder buscar responde. O dia continua seu no calendário.',
    KApp.noticeConsequenceKeep:
        'Se alguém aceitar, essa pessoa fica com a criança pelo resto de hoje '
            'e o calendário já muda para ela. Você não precisa confirmar de '
            'novo.',
    KApp.noticeConsequenceKeepClearsEta:
        'Se alguém aceitar, essa pessoa fica com a criança pelo resto de hoje '
            'e o calendário já muda para ela. Você não precisa confirmar de '
            'novo. A previsão de atraso sai do aviso.',
    KApp.noticeConsequenceKeepNotMyDay:
        'Só quem está com o dia de hoje pode oferecê-lo. Hoje o dia é de '
            'outra pessoa.',
    KApp.noticeNoteLabel: 'Detalhe (opcional)',
    KApp.noticeNoteHint: 'Onde você está, o que ajuda quem for responder',
    KApp.noticeSend: 'Enviar aviso',
    KApp.noticeCapHint: 'Você pode enviar até {0} avisos por dia.',
    KApp.noticeCapReached:
        'Você já enviou {0} avisos hoje. O limite volta amanhã.',
    KApp.noticeSent: 'Aviso enviado.',
    KApp.noticeErrSend: 'Não foi possível enviar o aviso.',
    KApp.noticeCancel: 'Cancelar aviso',
    KApp.noticeCancelConfirm:
        'Cancelar este aviso? Quem recebeu será informado de que não é mais '
            'necessário. Ele continua contando no seu limite do dia.',
    KApp.noticeCancelKeep: 'Manter',
    KApp.noticeCancelled: 'Aviso cancelado.',
    KApp.noticeErrCancel: 'Não foi possível cancelar o aviso.',
    KApp.noticeAnswerTitle: 'Responder ao aviso',
    KApp.noticeAnswerHelping: 'Vou ajudar agora',
    KApp.noticeAnswerKeeping: 'Vou ficar com a criança hoje',
    KApp.noticeAnswerHelpingWhat:
        'Quem enviou o aviso é informado de que você vai ajudar. O calendário '
            'não muda: o dia de hoje continua com quem já está.',
    KApp.noticeAnswerKeepingWhat:
        'Uma troca já aprovada passa o dia de hoje para você, agora — foi o '
            'que quem enviou o aviso pediu. Ela fica no histórico, com a data '
            'e quem fez, e pode ser revertida como qualquer outra troca.',
    KApp.noticeAnswerNoteLabel: 'Detalhe (opcional)',
    KApp.noticeAnswerNoteHint: 'Onde você vai estar, a que horas você chega',
    KApp.noticeAnswerSend: 'Enviar resposta',
    KApp.noticeAnsweredHelping: 'Resposta enviada.',
    KApp.noticeAnsweredKeeping: 'O dia de hoje passou para você.',
    KApp.noticeErrAnswer: 'Não foi possível responder ao aviso.',
    KApp.adminOfferEditPastDay:
        'Corrigir um dia que já passou exige o modo administrador. A correção '
            'fica registrada como feita pelo administrador, no histórico e no '
            'relatório.',
    KApp.adminOfferClearDay:
        'Limpar um dia já planejado exige o modo administrador.',
    KApp.adminOfferChangePlanned:
        'Mudar quem está planejado num dia já atribuído exige o modo '
            'administrador.',
    KApp.adminOfferBulkClear:
        'Limpar dias planejados exige o modo administrador.',
    KApp.adminOfferBulkOverwrite:
        'Aplicar esta edição aos dias que já passaram e a quem está planejado '
            'nos dias já atribuídos exige o modo administrador.',
    KApp.adminOfferWizardReplace:
        'Substituir os dias já planejados exige o modo administrador.',
    KApp.adminOfferClearMonth:
        'Limpar o mês exige o modo administrador.',
    KApp.adminOfferHow:
        'Ativar agora? Enquanto ele estiver ligado, uma faixa no topo da tela '
            'mostra isso, com o botão Sair.',
    KApp.adminOfferCorrectPlan: 'Corrigir o planejamento',
    KApp.adminOfferBulkBanner:
        'Sem o modo administrador, esta edição pula os dias que já passaram e '
            'mantém quem está planejado nos dias já atribuídos.',
    KApp.dayAccountErrEmpty: 'Escreva o que aconteceu.',
    KApp.dayAccountErrTooLong: 'O relato é limitado a {0} caracteres.',
    KApp.dayAccountByline: 'Registrado por {0} em {1} às {2}',
    KApp.dayAccountCorrected: 'Corrigido em {0} às {1}',
    KApp.dayAccountSection:
        'Relatos do dia',
    KApp.dayAccountAction:
        'Relatar o que aconteceu',
    KApp.dayAccountFieldLabel:
        'O que aconteceu',
    KApp.dayAccountFieldHint:
        'Quem buscou, a que horas, onde deixou',
    KApp.dayAccountAppendOnly:
        'Um relato não pode ser editado nem apagado depois de registrado. Para corrigir, registre uma correção: o texto anterior continua no registro, marcado como corrigido.',
    KApp.dayAccountSave:
        'Registrar relato',
    KApp.dayAccountCorrect:
        'Corrigir',
    KApp.dayAccountCorrecting:
        'Correção do relato registrado em {0}',
    KApp.dayAccountOutOfWindow:
        'Relatos podem ser registrados até {0} dias depois do dia.',
    KApp.dayAccountCapLeftOne:
        'Você ainda pode registrar 1 relato hoje.',
    KApp.dayAccountCapLeftMany:
        'Você ainda pode registrar {0} relatos hoje.',
    KApp.dayAccountCapReached:
        'Você já registrou {0} relatos hoje. O limite volta amanhã.',
    KApp.dayAccountSaved:
        'Relato registrado.',
    KApp.dayAccountErrSave:
        'Não foi possível registrar o relato.',
    KApp.dayAccountReplyAction: 'Responder',
    KApp.dayAccountReplyFieldLabel: 'Sua resposta',
    KApp.dayAccountReplyFieldHint: 'O que foi diferente, e quando',
    KApp.dayAccountReplyAppendOnly: 'Uma resposta não pode ser editada nem apagada depois de registrada. Para corrigir, registre uma correção: o texto anterior continua no registro, marcado como corrigido.',
    KApp.dayAccountReplySave: 'Registrar resposta',
    KApp.dayAccountReplyCorrecting: 'Correção da resposta registrada em {0}',
    KApp.dayAccountReplyByline: 'Resposta de {0} em {1} às {2}',
    KApp.dayAccountReplySaved: 'Resposta registrada.',
    KApp.dayAccountReplyErrSave: 'Não foi possível registrar a resposta.',
    KApp.dayAccountReplyErrEmpty: 'Escreva a sua resposta.',
    KApp.dayAccountReplyErrTooLong: 'A resposta é limitada a {0} caracteres.',
    KApp.dayAccountReplyAuditNew: '{0} respondeu a um relato',
    KApp.dayAccountReplyAuditCorrection: '{0} corrigiu uma resposta a um relato',
    KApp.pdfDayAccountReplyLine: 'Resposta de {0}, registrada em {1}:',
    KApp.pdfDayAccountReplyCorrectionLine: 'Correção da resposta de {0}, registrada em {1}:',
    KApp.historySearchLabel: 'Buscar no Histórico',
    KApp.historySearchHint: 'Uma ou mais palavras, com ou sem acento',
    KApp.historySearchAction: 'Buscar',
    KApp.historySearchClear: 'Limpar a busca',
    KApp.historySearchEmpty: 'Nada encontrado para "{0}".',
    KApp.historySearchCountOne: '1 resultado. Toque para abrir o dia no calendário.',
    KApp.historySearchCountMany: '{0} resultados. Toque num deles para abrir o dia no calendário.',
    KApp.historySearchError: 'Não foi possível buscar agora. Tente de novo.',
    KApp.historySearchKindSwapMessage: 'Mensagem de quem pediu a troca',
    KApp.historySearchKindSwapNote: 'Mensagem de quem aprovou a troca',
    KApp.historySearchByline: '{0} · escrito em {1}',
    KApp.dayAccountSearchKind: 'Relato do dia',
    KApp.dayAccountSearchKindReply: 'Resposta a um relato',
    KApp.noticeSearchKind: 'Aviso',
    KApp.agendaSearchKind: 'Agenda',
    KApp.dayAccountErrLoad:
        'Não foi possível carregar os relatos deste dia.',
    KApp.dayAccountAuditNew:
        '{0} registrou um relato',
    KApp.dayAccountAuditCorrection:
        '{0} corrigiu um relato',
    KApp.pdfDayAccountsSection:
        '4. Relatos do dia',
    KApp.pdfDayAccountsLead:
        'Relatos registrados pelos responsáveis depois do dia a que se referem. Um relato não altera o planejamento. Uma correção é um novo relato, e o texto corrigido continua neste documento.',
    KApp.pdfDayAccountsEmpty:
        'Nenhum relato do dia no período.',
    KApp.pdfDayAccountLine:
        'Sobre {0} — registrado por {1} em {2}.',
    KApp.pdfDayAccountCorrectionLine:
        'Sobre {0} — correção registrada por {1} em {2}.',
    // ── F-55 the child entity ──
    KApp.famChildRow: 'Crianças',
    KApp.famChildRowEmpty: 'Nenhuma criança cadastrada',
    KApp.childAnd: 'e',
    KApp.childTitle: 'Crianças',
    KApp.childLead: 'Só o primeiro nome de cada criança. O relatório, a agenda do dia e as despesas usam esses nomes.',
    KApp.childEmpty: 'Nenhuma criança cadastrada ainda.',
    KApp.childAdminOnly: 'Só um administrador da família cadastra ou muda as crianças.',
    KApp.childNameLabel: 'Primeiro nome',
    KApp.childAdd: 'Cadastrar a criança',
    KApp.editorNoSwap: 'Sem troca',
    KApp.agendaCellAria: 'agenda: {0}',
    KApp.agendaCellAriaMore: 'agenda: {0} e mais {1}',
    KApp.childRename: 'Mudar o nome',
    KApp.childRemove: 'Remover',
    KApp.childRemoveConfirm: 'Remover {0} da família? A agenda de {0} sai junto.',
    KApp.childAdded: 'Criança cadastrada.',
    KApp.childRenamed: 'Nome atualizado.',
    KApp.childRemoved: 'Criança removida.',
    KApp.childErrLoad: 'Não foi possível carregar as crianças.',
    KApp.childAddAnother: 'Cadastrar outra criança',
    KApp.childFreeCapOne: 'No plano gratuito, a família cadastra até {0} criança. Para cadastrar mais, ative o Premium.',
    KApp.childFreeCapMany: 'No plano gratuito, a família cadastra até {0} crianças. Para cadastrar mais, ative o Premium.',
    KApp.childMaxCap: 'A família já tem {0} crianças, o limite.',
    KApp.childPlanTitle: 'Plano de guarda',
    KApp.childPlanSingle: 'O plano é o mesmo para todas as crianças.',
    KApp.childPlanPerChild: 'Cada criança tem o próprio plano.',
    KApp.childPlanNeedsTwo: 'Com duas crianças ou mais, cada uma pode ter o próprio plano.',
    KApp.childPlanToPerChild: 'Ter um plano para cada criança',
    KApp.childPlanToPerChildConfirm: 'A partir de hoje, cada criança passa a ter o próprio plano, começando igual ao plano atual. Os dias que já passaram não mudam.',
    KApp.childPlanToSingle: 'Voltar a um plano para todas',
    KApp.childPlanToSingleLead: 'A partir de hoje, o plano da criança escolhida vira o plano de todas. Os planos das outras crianças de hoje em diante são apagados; os dias que já passaram não mudam.',
    KApp.childPlanUseChild: 'Usar o plano de {0}',
    KApp.childPlanSwitched: 'Plano de guarda atualizado.',
    KApp.calLaneAll: 'Todas as crianças',
    KApp.calLaneAllShort: 'Todas',
    KApp.calPlanEndAction: 'Planejar',
    KApp.calPlanHoleMany: '{0} dias sem responsável entre {1} e {2}',
    KApp.calPlanHoleOne: 'Dia {0} sem responsável',
    KApp.calPlanHoleChild: '{0}: {1}',
    KApp.calPlanHoleDismiss: 'Lembrar depois',
    KApp.handoffReminderTitle:
        'Lembrete de entrega',
    KApp.handoffReminderIntro:
        'Uma notificação antes de a criança mudar de casa. Escolha quando ela chega.',
    KApp.handoffReminderOff:
        'Desligado',
    KApp.handoffReminderEve:
        'Na véspera, às {0}',
    KApp.handoffReminderMorning:
        'No dia, às {0}',
    KApp.handoffReminderHoursOne:
        '{0} hora antes',
    KApp.handoffReminderHoursMany:
        '{0} horas antes',
    KApp.handoffReminderNoTime:
        'Em dia sem horário de entrega, o lembrete por horas chega às {0}. Se a entrega for muito cedo, ele chega na véspera.',
    KApp.handoffReminderTurnOn:
        'Ativar lembrete',
    KApp.handoffReminderLater:
        'Agora não',
    KApp.handoffReminderOnDone:
        'Lembrete de entrega ativado.',
    KApp.handoffReminderOffDone:
        'Lembrete de entrega desligado.',
    KApp.handoffReminderStrip:
        'Quer um lembrete antes da entrega?',
    KApp.handoffReminderStripAction:
        'Escolher',
    KApp.profNotificationsTitle:
        'Notificações',
    KApp.profNotificationsHint:
        'Vale para a sua conta e chega aos aparelhos em que você ativou as notificações.',
    KApp.pushPrefsTitle:
        'O que toca no celular',
    KApp.pushPrefsIntro:
        'Vale para todos os seus aparelhos. O que não toca continua na lista de notificações.',
    KApp.pushPrefsSwaps:
        'Trocas e mudanças no calendário',
    KApp.pushPrefsSwapsOn:
        'Pedidos, respostas e prazos.',
    KApp.pushPrefsSwapsOff:
        'O pedido continua no app. Sem resposta, ele é aprovado sozinho.',
    KApp.pushPrefsFamily:
        'Plano e família',
    KApp.pushPrefsFamilyDetail:
        'Fim do planejamento, convites e membros. Um pedido para excluir a família toca mesmo com isto desligado.',
    KApp.pushPrefsQuiet:
        'Horário de silêncio',
    KApp.pushPrefsQuietDetail:
        'Só toca o que é para hoje ou amanhã e espera você, como um pedido de troca. O resto chega no fim do horário.',
    KApp.pushPrefsQuietFrom:
        'Início',
    KApp.pushPrefsQuietTo:
        'Fim',
    KApp.pushPrefsQuietSame:
        'Escolha um início e um fim diferentes.',
    KApp.pushPrefsQuietOn:
        'Silêncio das {0} às {1}',
    KApp.pushPrefsQuietOff:
        'Sem horário de silêncio',
    KApp.pushPrefsErrLoad:
        'Não foi possível abrir as preferências agora. Tente de novo.',
    KApp.calLanePickFirst: 'Escolha uma criança acima para editar.',
    KApp.calLaneEditDay: 'Editar o dia de {0}',
    KApp.calLanePending: 'Pedido de troca pendente neste dia.',
    KApp.calLaneWith: '{0} com {1}',
    KApp.editorAlsoFor: 'Também para',
    KApp.frozenApproveAll: 'Aprovar os {0} pedidos deste dia',
    KApp.quickSwapAlreadyOne: ' · {0} dia já tinha pedido em aberto',
    KApp.quickSwapAlreadyMany: ' · {0} dias já tinham pedido em aberto',
    // ── F-55 the day agenda ──
    KApp.agendaSection: 'Agenda',
    KApp.agendaKindSchool: 'Escola',
    KApp.agendaKindHealth: 'Saúde',
    KApp.agendaKindMedicine: 'Remédio',
    KApp.agendaKindActivity: 'Atividade',
    KApp.agendaKindFree: 'Livre',
    KApp.agendaKindNote: 'Nota',
    KApp.agendaPushCategory:
        'Agenda da criança',
    KApp.agendaPushCategoryDetail:
        'Itens novos e lembretes.',
    KApp.agendaKindOther: 'Outro',
    KApp.agendaAdd: 'Adicionar à agenda',
    KApp.agendaEmpty: 'Nada na agenda deste dia.',
    KApp.agendaNewTitle: 'Novo na agenda',
    KApp.agendaEditTitle: 'Editar na agenda',
    KApp.agendaKindLabel: 'Tipo',
    KApp.agendaChildLabel: 'Criança',
    KApp.agendaStartLabel: 'Início',
    KApp.agendaEndLabel: 'Fim',
    KApp.agendaNoTime: 'Sem horário',
    KApp.agendaClearTime: 'Tirar o horário',
    KApp.agendaBodyLabel: 'Texto (opcional)',
    KApp.agendaNoteBodyLabel: 'Texto da nota',
    KApp.agendaDelete: 'Apagar da agenda',
    KApp.agendaDeleteConfirm: 'Apagar este item da agenda? O Histórico guarda quem apagou.',
    KApp.agendaSaved: 'Agenda atualizada.',
    KApp.agendaDeleted: 'Item apagado da agenda.',
    KApp.agendaErrLoad: 'Não foi possível carregar a agenda deste dia.',
    KApp.agendaFreeNotesOne: 'No plano gratuito, a agenda tem {0} nota por dia. Escola, saúde, remédio e atividades são Premium.',
    KApp.agendaFreeNotesMany: 'No plano gratuito, a agenda tem {0} notas por dia. Escola, saúde, remédio e atividades são Premium.',
    KApp.agendaReadOnlyPast: 'Um dia que já passou é só leitura na agenda.',
    KApp.agendaReadOnlyPremium: 'Este item é da agenda Premium e fica só para leitura no plano gratuito. O lembrete marcado continua valendo, e o item pode ser apagado.',
    KApp.agendaTakeAwayOpen: 'Lembrete ou apagar',
    KApp.agendaTakeAwayTitle: 'Item da agenda Premium',
    KApp.agendaTakeAwayLead: 'No plano gratuito este item não pode ser alterado, mas pode ser retirado: desligar o lembrete, apagar o item ou parar a rotina.',
    KApp.agendaReminderOff: 'Desligar o lembrete',
    KApp.agendaReminderOffDone: 'Lembrete desligado.',
    KApp.agendaFreePlanLine: 'Agenda: os itens Premium ficam só para leitura e podem ser apagados. Os lembretes já marcados continuam, e podem ser desligados.',
    KApp.agendaNoChildAdmin: 'Cadastre a criança em Família para usar a agenda completa.',
    KApp.agendaNoChildMember: 'Para a agenda completa, o administrador cadastra a criança em Família.',
    KApp.agendaBy: 'por {0}',
    KApp.agendaFromObservation: 'da antiga observação do dia',
    KApp.agendaAuditAdded: '{0} adicionou à agenda',
    KApp.agendaAuditDeleted: '{0} apagou da agenda',
    KApp.agendaPdfSection: '5. Agenda da criança',
    KApp.agendaPdfLead: 'O que a família registrou na agenda para os dias do período. A agenda não muda o planejamento: não troca quem fica com a criança em nenhum dia.',
    KApp.agendaPdfEmpty: 'Nenhum item na agenda no período.',
    KApp.viewerBadge: 'Visualizador',
    KApp.viewerSection: 'Visualizadores',
    KApp.viewerInviteButton: 'Convidar visualizador',
    KApp.viewerReadOnly: 'Você é visualizador: acompanha o plano da família sem alterar nada.',
    KApp.welcomeTitle: 'Bem-vindo(a) à família {0}',
    KApp.welcomeLead: '{0} convidou você. A partir de agora, todos da família veem o mesmo calendário.',
    KApp.welcomeSees: 'O que você vê: de quem é cada dia, os pedidos de troca e o Histórico, com tudo o que foi feito e por quem.',
    KApp.welcomeSeen: 'O que os outros veem: seu nome e sua cor no calendário, e o que você fizer no app — pedir ou responder uma troca, alterar um dia.',
    KApp.welcomeRecord: 'O que já está no Histórico foi feito antes de você entrar, e cada linha diz quem fez. A partir de agora, o que você fizer entra nele também.',
    KApp.welcomeAction: 'Ver o calendário',
    KApp.viewerWelcomeSees: 'Você acompanha o plano como visualizador: vê o calendário, a agenda e os relatórios, e recebe as notificações informativas.',
    KApp.viewerWelcomeLimits: 'Você não altera nada, não entra em trocas e não vê as mensagens das trocas.',
    KApp.viewerWelcomeSeen: 'Os outros veem seu nome na lista da família, como quem acompanha o plano.',
    KApp.invitePreviewHello: 'Oi, {0}.',
    KApp.invitePreviewHelloAnon: 'Oi.',
    KApp.invitePreviewLeadChild: '{0} preparou o calendário de {1} e convidou você para acompanhar junto.',
    KApp.invitePreviewLeadFamily: '{0} preparou o calendário da família e convidou você para acompanhar junto.',
    KApp.invitePreviewRole: 'Você entra como {0} na família {1}.',
    KApp.invitePreviewCalendarTitle: 'Os próximos dias',
    KApp.invitePreviewStripChild: 'Com quem {0} fica',
    KApp.invitePreviewYourDays: 'Os dias de {0} são os seus.',
    KApp.invitePreviewChangeTitle: 'O que muda para você',
    KApp.invitePreviewChangeSees: 'Você vê de quem é cada dia, sem precisar perguntar.',
    KApp.invitePreviewChangeSwap: 'Uma troca é pedida e respondida no app, e as duas pessoas veem o mesmo registro.',
    KApp.invitePreviewChangeRecord: 'O Histórico mostra quem fez o quê, igual para todos.',
    KApp.invitePreviewSeenTitle: 'O que a outra pessoa vê sobre você',
    KApp.invitePreviewSeen: 'Seu nome e sua cor no calendário, e o que você fizer no app — pedir ou responder uma troca, alterar um dia.',
    KApp.invitePreviewFree: 'Você não paga nada para entrar.',
    KApp.invitePreviewLearnMore: 'Conhecer o Entrelares',
    KApp.invitePreviewAccept: 'Aceitar e entrar',
    KApp.invitePreviewLater: 'Agora não',
    KApp.invitePreviewLaterTitle: 'Tudo bem',
    KApp.invitePreviewLaterBody: 'O convite continua valendo até {0}. Quando quiser, é só abrir este mesmo link.',
    KApp.invitePreviewLaterBack: 'Ver o convite de novo',
    KApp.invitePreviewDecline: 'Não quero participar',
    KApp.invitePreviewDeclineAskTitle: 'Prefere não participar?',
    KApp.invitePreviewDeclineAskBody: 'O convite se encerra e {0} vai saber que você preferiu não entrar, sem nenhum detalhe. Nenhum outro e-mail sobre este convite chega a você.',
    KApp.invitePreviewDeclineBack: 'Voltar ao convite',
    KApp.invitePreviewDeclineError: 'Não deu para concluir agora. Confira a conexão e tente de novo.',
    KApp.invitePreviewDeclinedBody: 'Pronto: {0} vai saber, sem detalhes. Se um dia mudar de ideia, é só pedir um novo convite.',
    KApp.invitePreviewDeclinedAgainTitle: 'Você preferiu não entrar',
    KApp.invitePreviewDeclinedAgainBody: 'Este convite foi encerrado a seu pedido. Se mudar de ideia, peça um novo convite a {0}.',
    KApp.invitePreviewDeclineSomeone: 'quem convidou você',
    KApp.famInviteChildName: 'Primeiro nome da criança (opcional)',
    KApp.famInviteChildHint: 'Ex.: Lia',
    KApp.famInviteChildHelp: 'A criança fica cadastrada na família, e o convite diz de quem é o calendário — "o calendário de Lia". Pode deixar em branco.',
    KApp.invitePreviewExample: 'Exemplo',
    KApp.invitePreviewSwapExample: '{0} pede para trocar um dia com você',
    KApp.invitePreviewHistoryExample: '{0} alterou um dia',
    KApp.invitePreviewHistoryWhen: 'hoje',
    KApp.invitePreviewSeenExample: 'Seu nome e sua cor no calendário',
    KApp.viewerInviteLead: 'O visualizador vê o calendário, a agenda e os relatórios, e recebe no app e no celular as notificações informativas. Não altera nada, não entra em trocas, não vê as mensagens das trocas e não recebe e-mail.',
    KApp.viewerInviteNeedsEmail: 'Para convidar um visualizador, informe o e-mail.',
    KApp.viewerFreeCapOne: 'No plano gratuito, a família inclui {0} visualizador. Para convidar mais, ative o Premium.',
    KApp.viewerFreeCapMany: 'No plano gratuito, a família inclui {0} visualizadores. Para convidar mais, ative o Premium.',
    KApp.viewerMaxCap: 'A família já tem {0} visualizadores, o limite.',
    KApp.viewerInviteSent: 'Convite de visualizador enviado.',
    KApp.viewerPromote: 'Promover a responsável',
    KApp.viewerPromoteConfirm: 'Promover {0} a responsável? {0} passa a poder cuidar de dias, pedir e aprovar trocas, e ganha uma cor. Um responsável não volta a ser visualizador.',
    KApp.viewerPromoted: '{0} agora é responsável.',
    KApp.viewerRemove: 'Remover visualizador',
    KApp.viewerRemoveConfirm: 'Remover {0}? A conta de {0} é apagada na hora, com tudo o que era dela.',
    KApp.viewerRemoved: '{0} foi removido da família.',
    KApp.viewerLeaveBody: 'Como visualizador, ao sair você é apagado na hora: sua conta e seus dados. Nada no histórico da família depende de você.',
    KApp.viewerLeaveButton: 'Sair e apagar minha conta',
    KApp.viewerInvitedBody: '{0} convidou você para acompanhar o calendário da família {1} como visualizador: você vê o plano, a agenda e as notificações informativas, sem alterar nada.',
    KApp.attestPageTitle: 'Conferir relatório',
    KApp.attestValid: 'Este relatório foi emitido pelo Entrelares e está válido.',
    KApp.attestPending: 'Este relatório foi iniciado, mas o PDF não foi concluído: não há impressão digital para conferir.',
    KApp.attestRevoked: 'Este relatório foi revogado pela família em {0}. Ele não vale mais como conferência.',
    KApp.attestExpired: 'Este relatório venceu em {0}. A conferência vale por um prazo; depois dele, o resumo é apagado.',
    KApp.attestUnknown: 'Não encontramos este relatório. Confira se o endereço está completo.',
    KApp.attestError: 'Não foi possível consultar agora. Tente de novo em instantes.',
    KApp.attestIssuedAt: 'Emitido em',
    KApp.attestPeriod: 'Período',
    KApp.attestValidUntil: 'Conferível até',
    KApp.attestFingerprint: 'Impressão digital (SHA-256) do PDF',
    KApp.attestSummary: 'O que o Entrelares registrou no período',
    KApp.attestDaysPlanned: 'Dias planejados: {0}',
    KApp.attestDaysBy: '{0}: {1} dia(s)',
    KApp.attestDaysSwapped: 'Dias mudados por troca: {0}',
    KApp.attestSwaps: 'Pedidos de troca: {0}',
    KApp.attestDayAccounts: 'Relatos: {0}',
    KApp.attestInitialsNote: 'Os responsáveis aparecem por iniciais: esta página é pública e não mostra nomes.',
    KApp.attestCompare: 'Conferir um PDF',
    KApp.attestCompareHint: 'Escolha o arquivo (ou arraste-o para esta página). Ele é lido só no seu aparelho: nada é enviado.',
    KApp.attestMatch: 'Confere: este PDF é o documento emitido.',
    KApp.attestMismatch: 'Não confere: este PDF não é o documento emitido, ou foi alterado.',
    KApp.attestNoPicker: 'Para conferir o arquivo, abra esta página num navegador de computador ou compare a impressão digital acima com a do arquivo.',
    KApp.attestSection: 'Relatórios verificáveis emitidos',
    KApp.attestSectionLead: 'Cada PDF gerado sai com um QR que abre a página de conferência. O administrador pode revogar um relatório que não deve mais valer.',
    KApp.attestRowState: '{0} · {1}',
    KApp.attestStateValid: 'Válido',
    KApp.attestStatePending: 'Não concluído',
    KApp.attestStateRevoked: 'Revogado',
    KApp.attestStateExpired: 'Vencido',
    KApp.attestRevoke: 'Revogar',
    KApp.attestRevokeConfirm: 'Revogar o relatório de {0}? Quem conferir o QR verá que ele foi revogado.',
    KApp.attestRevoked2: 'Relatório revogado.',
    KApp.attestHashFailed: 'O PDF foi gerado, mas a impressão digital não foi gravada: a página de conferência dirá "não concluído". Gere de novo para um PDF conferível.',
    KApp.agendaNotifyLabel: 'Notificar',
    KApp.agendaNotifyNone: 'Ninguém',
    KApp.agendaNotifySelf: 'Só eu',
    KApp.agendaNotifyResponsible: 'Responsável do dia',
    KApp.agendaNotifyFamily: 'Família toda',
    KApp.agendaNotifyPush: 'No celular',
    KApp.agendaNotifyInApp: 'No app',
    KApp.agendaNotifyLead: 'Ao salvar um item novo, quem você escolheu recebe uma notificação (você não recebe a sua). O lembrete vai para todos os escolhidos. Nunca por e-mail.',
    KApp.agendaRemindLabel: 'Lembrete',
    KApp.agendaRemindNone: 'Sem lembrete',
    KApp.agendaRemindAtStart: 'Na hora',
    KApp.agendaRemindBefore: '{0} min antes',
    KApp.agendaRemindHoursBefore: '{0} h antes',
    KApp.agendaRemindDayBefore: '1 dia antes',
    KApp.agendaRemindEve: 'Na véspera, 19h',
    KApp.agendaRemindNeedsStart: 'Para ter lembrete, escolha o horário de início.',
    KApp.agendaRepeat: 'Repetir toda semana',
    KApp.agendaRepeatLead: 'De {0} até o último dia planejado do calendário, nos dias marcados.',
    KApp.agendaRepeatDays: 'Dias da semana',
    KApp.agendaRoutineApplied: 'Rotina aplicada: {0} dia(s), até {1}.',
    KApp.agendaRoutinePart: 'Parte de uma rotina ({0}).',
    KApp.agendaRoutineEdit: 'Editar a rotina',
    KApp.agendaRoutineEditTitle: 'Rotina da agenda',
    KApp.agendaRoutineEditLead: 'A mudança vale de {0} em diante; os dias antes ficam como estão. Um item mudado à mão já saiu da rotina.',
    KApp.agendaRoutineStop: 'Parar a rotina',
    KApp.agendaRoutineStopConfirm: 'Parar a rotina? Os itens dela a partir de {0} saem da agenda.',
    KApp.agendaRoutineStopped: 'Rotina parada: {0} item(ns) saíram da agenda.',
    KApp.agendaAuditRoutineAdded: '{0} aplicou uma rotina à agenda',
    KApp.agendaAuditRoutineDeleted: '{0} tirou uma rotina da agenda',
    KApp.expenseNav: 'Despesas',
    KApp.expenseLead: 'O que foi gasto com a criança, quem pagou e como dividir. O saldo diz quem paga quanto a quem, com o menor número de pagamentos.',
    KApp.expenseErrLoad: 'Não foi possível carregar as despesas.',
    KApp.expenseOff: 'As despesas ainda não estão disponíveis.',
    KApp.expenseViewer: 'As despesas da família não aparecem para quem só acompanha o plano.',
    KApp.expensePremium: 'Lançar despesas é um recurso Premium. Sem o Premium, as despesas lançadas ficam só para leitura, e o que ficou em aberto ainda pode ser acertado: um pagamento até o saldo, a confirmação de quem recebe ou o cancelamento.',
    KApp.expenseAdd: 'Lançar despesa',
    KApp.expenseEdit: 'Editar despesa',
    KApp.expenseEmpty: 'Nenhuma despesa lançada ainda.',
    KApp.expenseEmptyBody: 'Lance o que foi gasto com a criança — escola, saúde, roupas — e escolha como dividir.',
    KApp.expenseGroupFamily: 'Família',
    KApp.expenseGroupLabel: 'Grupo de despesas',
    KApp.expenseBalanceEven: 'Tudo acertado: ninguém deve nada.',
    KApp.expensePays: '{0} paga {1} a {2}',
    KApp.expenseSettle: 'Registrar pagamento',
    KApp.expenseSettleTitle: 'Acertar contas',
    KApp.expenseSettleLead: 'Registre um pagamento que você fez. Ele só entra no saldo quando quem recebeu confirmar.',
    KApp.expenseSettleTo: 'Pago a',
    KApp.expenseAmount: 'Valor (R\$)',
    KApp.expenseSettleSent: 'Pagamento registrado. Falta a confirmação de quem recebeu.',
    KApp.expensePending: 'Pagamentos esperando confirmação',
    KApp.expensePendingToMe: '{0} diz que pagou {1} a você.',
    KApp.expensePendingFromMe: 'Você registrou {0} pagos a {1}. Falta a confirmação.',
    KApp.expensePendingOthers: '{0} registrou {1} pagos a {2}.',
    KApp.expenseConfirm: 'Recebi',
    KApp.expenseReject: 'Não recebi',
    KApp.expenseTakeBack: 'Desfazer registro',
    KApp.expenseConfirmed: 'Pagamento confirmado.',
    KApp.expenseRejected: 'Pagamento marcado como não recebido.',
    KApp.expenseTakenBack: 'Registro desfeito.',
    KApp.expenseMyBalance: 'Seu saldo',
    KApp.expenseHeadOwe: 'Você deve {0}',
    KApp.expenseHeadGets: 'Você tem a receber {0}',
    KApp.expenseRowYouOwe: 'você deve {0}',
    KApp.expenseRowOwesYou: 'deve a você {0}',
    KApp.expenseOthers: 'Entre os outros',
    KApp.expensePay: 'Pagar',
    KApp.expenseRemind: 'Lembrar',
    KApp.expenseReminded: 'Lembrete enviado.',
    KApp.expenseSettleOver: 'O valor passa do que você deve a {0} ({1}).',
    KApp.expenseMovements: 'Movimentações',
    KApp.expenseFilterAll: 'Tudo',
    KApp.expenseFilterExpenses: 'Despesas',
    KApp.expenseFilterPayments: 'Pagamentos',
    KApp.expensePaymentRow: 'Pagamento: {0} → {1}',
    KApp.expenseYouLent: 'a receber: {0}',
    KApp.errFamilyLoad: 'Não foi possível carregar os dados da família.',
    KApp.adminModeOnlyAdmins: 'Somente administradores da família usam o modo administrador.',
    KApp.famReferralCopy: 'Copiar link',
    KApp.chatPreviewShow: 'Mostrar o texto nas notificações',
    KApp.chatPreviewHide: 'Esconder o texto nas notificações',
    KApp.chatPreviewShown: 'As notificações da Conversa mostram o texto neste perfil.',
    KApp.chatPreviewHidden: 'As notificações da Conversa mostram só quem escreveu.',
    KApp.chatPushCategory:
        'Conversa',
    KApp.chatPushCategoryDetail:
        'Quando alguém escreve.',
    KApp.familyTimeSuffix: '(horário de Brasília)',
    KApp.adminConfirmGrantTitle: 'Tornar {0} administrador(a)?',
    KApp.adminConfirmRevokeTitle: 'Remover a permissão de administrador(a) de {0}?',
    KApp.adminConfirmGrantIntro: 'Como administrador(a), {0} poderá:',
    KApp.adminConfirmRevokeIntro: '{0} deixará de poder:',
    KApp.adminPowerInvite: 'convidar pessoas para a família',
    KApp.adminPowerAdmins: 'dar e tirar a permissão de administrador(a) de outras pessoas',
    KApp.adminPowerPastDays: 'alterar dias que já passaram, pelo modo administrador',
    KApp.adminPowerFamily: 'renomear a família e pedir a exclusão dela',
    KApp.adminConfirmGrantWarning: 'Isso inclui tirar a sua permissão de administrador(a).',
    KApp.adminConfirmNotice: '{0} recebe uma notificação no aplicativo.',
    KApp.adminConfirmContinue: 'Continuar',
    KApp.errNotificationsLoad: 'Não foi possível carregar as notificações.',
    KApp.expenseYourShare: 'sua parte {0}',
    KApp.expenseNotYours: 'não envolve você',
    KApp.expenseYouPaid: 'você pagou',
    KApp.expenseYouReceived: 'você recebeu',
    KApp.expenseRow: '{0} · {1} · pago por {2}',
    KApp.expenseDesc: 'Descrição',
    KApp.expenseCategory: 'Categoria',
    KApp.expenseDate: 'Data',
    KApp.expensePaidBy: 'Quem pagou',
    KApp.expenseSplit: 'Como dividir',
    KApp.expenseSplitEqual: 'Igual',
    KApp.expenseSplitExact: 'Valor',
    KApp.expenseSplitPercent: '%',
    KApp.expenseSplitShares: 'Cotas',
    KApp.expenseParticipants: 'Quem divide',
    KApp.expenseValueExact: 'Valor de {0}',
    KApp.expenseValuePercent: '% de {0}',
    KApp.expenseValueShares: 'Cotas de {0}',
    KApp.expenseShareOf: 'Parte: {0}',
    KApp.expenseErrNoParts: 'Escolha quem participa da despesa.',
    KApp.expenseErrExact: 'Os valores da divisão somam {0}, e a despesa é de {1}.',
    KApp.expenseErrPercent: 'Os percentuais da divisão precisam somar 100%.',
    KApp.expenseErrZero: 'A divisão precisa de pelo menos uma parte maior que zero.',
    KApp.expenseErrAmount: 'Informe o valor.',
    KApp.expenseErrMax: 'O valor passa do limite de {0}.',
    KApp.expenseErrDesc: 'Descreva a despesa.',
    KApp.expenseErrDescLong: 'A descrição da despesa é limitada a {0} caracteres.',
    KApp.expenseSaved: 'Despesa salva.',
    KApp.expenseDelete: 'Apagar despesa',
    KApp.expenseDeleteConfirm: 'Apagar "{0}"? Ela sai do saldo, e as alterações guardam quem apagou e quando.',
    KApp.expenseDeleted: 'Despesa apagada.',
    KApp.expenseDetailSplit: 'Divisão',
    KApp.expenseChanges: 'Alterações',
    KApp.expenseChangeCreated: '{0} lançou em {1}',
    KApp.expenseChangeUpdated: '{0} alterou em {1}',
    KApp.expenseChangeDeleted: '{0} apagou em {1}',
    KApp.expenseOpen: 'Abrir Despesas',
    KApp.notifChatUnreadOne: '1 mensagem nova na Conversa',
    KApp.notifChatUnreadMany: '{0} mensagens novas na Conversa',
    KApp.notifOpenChat: 'Abrir a Conversa',
    KApp.notifAgendaSeeDay: 'Ver o dia',
    KApp.notifSeeMemberProfile: 'Ver o perfil',
    KApp.notifSeeOwnProfile: 'Ver meu perfil',
    KApp.dayAccountNotifSee: 'Ver o relato',
    KApp.expenseNavPending: '{0}, pagamentos para confirmar: {1}',
    KApp.expenseFormerMember: 'Ex-membro',
    KApp.expensePdfSection: '{0}. Despesas',
    KApp.expensePdfLead: 'O que a família lançou como despesa da criança no período, quem pagou e a parte de cada um. Um pagamento entre responsáveis só entra no saldo depois que quem recebeu confirmou; os não confirmados ficam listados à parte.',
    KApp.expensePdfEmpty: 'Nenhuma despesa no período.',
    KApp.expensePdfTotals: '{0}: pagou {1} · parte {2}',
    KApp.expensePdfSettlements: 'Pagamentos confirmados',
    KApp.expensePdfSettlement: '{0} — {1} pagou {2} a {3}',
    KApp.expensePdfChanges: 'Alterações e exclusões',
    KApp.expensePdfChange: '{0} — {1}: {2}',
    KApp.expensePdfUpdated: 'alterou "{0}": {1}',
    KApp.expensePdfDeleted: 'apagou "{0}" ({1})',
    KApp.swapOnDayFem: 'na {0}',
    KApp.swapOnDayMasc: 'no {0}',
    KApp.swapOfDayFem: 'da {0}',
    KApp.swapOfDayMasc: 'do {0}',
    KApp.swapAskKeep: '{0} pede que você fique com a criança {1}.',
    KApp.swapAskTake: '{0} pede para ficar com a criança {1}, que é seu dia.',
    KApp.swapAskRevert: '{0} pede para desfazer a troca {1}.',
    KApp.swapRowMessage: 'Mensagem de {0}: {1}',
    KApp.swapRowDetails: 'Detalhes',
    KApp.cardRequestsSee: 'Ver',
    KApp.cardRequestsMoreOne: '+1 pedido',
    KApp.cardRequestsMore: '+{0} pedidos',
    KApp.cardRequestsMany: '{0} pedidos esperam a sua resposta',
    KApp.cardRequestsAnswer: 'Responder',
    KApp.editorAskSwap: 'Pedir para outra pessoa ficar com este dia',
    KApp.editorSendRequest: 'Enviar pedido',
    KApp.editorClearDayConfirm: 'Limpar este dia? O que estava planejado nele é apagado, e o Histórico guarda o registro.',
    KApp.calAskSwap: 'Pedir troca de um dia',
    KApp.calAskSwapPick: 'Qual dia?',
    KApp.previewEnter: 'Ver como fica se aprovar',
    KApp.previewExit: 'Sair da prévia',
    KApp.previewTitle: 'Prévia · {0}',
    KApp.previewExitAppliedOne: 'Sair da prévia (1 pedido aplicado)',
    KApp.previewExitAppliedMany: 'Sair da prévia ({0} pedidos aplicados)',
    KApp.previewTapHint: 'Na prévia, só os dias com pedido abrem.',
    KApp.previewFailed: 'Não foi possível montar a prévia. Tente de novo.',
    KApp.previewCellAria: 'Prévia: ficaria com {0}, pedido pendente',
    KApp.previewCellRemovedAria: 'Prévia: o dia ficaria sem planejamento, pedido pendente',
    KApp.previewSeeInCalendar: 'Ver no calendário como fica',
    KApp.pendingSummaryTitle: 'Pedidos de troca aguardando sua resposta',
    KApp.pendingSummaryHelloOne: 'Oi, {0}. Abri um pedido de troca no Entrelares:',
    KApp.pendingSummaryHelloMany: 'Oi, {0}. Abri {1} pedidos de troca no Entrelares:',
    KApp.pendingSummaryHelloOneAnon: 'Oi! Abri um pedido de troca no Entrelares:',
    KApp.pendingSummaryHelloManyAnon: 'Oi! Abri {0} pedidos de troca no Entrelares:',
    KApp.pendingSummaryLineKeep: '{0} — fica com {1}',
    KApp.pendingSummaryLineKeepChild: '{0} — {1} fica com {2}',
    KApp.pendingSummaryLineRevert: '{0} — volta para {1}, como planejado',
    KApp.pendingSummaryLineRevertChild: '{0} — {1} volta para {2}, como planejado',
    KApp.pendingSummaryLineCleared: '{0} — volta a ser como era antes da troca',
    KApp.pendingSummaryLineClearedChild: '{0} — {1}: volta a ser como era antes da troca',
    KApp.pendingSummaryLineHandoff: ', entrega às {0}',
    KApp.pendingSummaryMoreOne: 'e mais um dia',
    KApp.pendingSummaryMoreMany: 'e mais {0} dias',
    KApp.pendingSummaryDeadlineOne: 'Sem resposta, o app aprova o pedido automaticamente em {0}.',
    KApp.pendingSummaryDeadlineMany: 'Sem resposta, o app aprova cada um automaticamente; o primeiro em {0}.',
    KApp.pendingSummaryLinkLead: 'Para ver e responder:',
    KApp.pendingSummarySend: 'Enviar resumo',
    KApp.pendingSummarySendTo: 'Enviar resumo para {0}',
    KApp.pendingSummarySheetTitle: 'Resumo para {0}',
    KApp.pendingSummarySheetIntro: 'Os pedidos que esperam a resposta de {0}, com o link para responder. Edite se quiser.',
    KApp.pendingSummaryLinkNote: 'O link para responder vai sozinho na última linha: {0}',
    KApp.pendingSummaryImageToggle: 'Enviar junto a imagem das semanas',
    KApp.pendingSummaryImageTitle: 'Como fica se os pedidos forem aprovados',
    KApp.pendingSummaryImageTitleOne: 'Como fica se o pedido for aprovado',
    KApp.pendingSummaryImagePending: 'pendente de aprovação',
    KApp.pendingSummaryImageMoreOne: 'E mais um dia pendente depois destas semanas.',
    KApp.pendingSummaryImageMoreMany: 'E mais {0} dias pendentes depois destas semanas.',
    KApp.pendingSummaryImageAria: 'Imagem das semanas como ficariam: {0}',
    KApp.pendingSummaryPickTitle: 'Enviar resumo para quem?',
    KApp.pendingSummaryPickOne: 'um pedido aguardando',
    KApp.pendingSummaryPickMany: '{0} pedidos aguardando',
    KApp.pendingSummaryTodayOne: 'Um pedido seu aguarda a resposta de {0}.',
    KApp.pendingSummaryTodayMany: '{0} pedidos seus aguardam a resposta de {1}.',
    KApp.pendingSummaryTodayManyPeople: '{0} pedidos seus aguardam resposta.',
    KApp.pendingSummaryBarTooltip: 'Enviar resumo · {0}',
    KApp.pendingSummaryFailed: 'Não foi possível montar o resumo. Tente de novo.',
    KApp.approveAllAction: 'Aprovar os {0} pedidos',
    KApp.approveAllTitle: 'Aprovar os {0} pedidos?',
    KApp.approveAllIntro: 'Depois de aprovar, cada dia fica assim:',
    KApp.approveAllYou: 'você',
    KApp.approveAllNoteHint: 'A mensagem vai uma vez só, junto com a aprovação de todos.',
    KApp.approveAllDoneOne: 'Pedido aprovado.',
    KApp.approveAllDoneMany: '{0} pedidos aprovados.',
    KApp.approveAllSkippedOne: 'Outro já tinha sido respondido ou cancelado.',
    KApp.approveAllSkippedMany: 'Outros {0} já tinham sido respondidos ou cancelados.',
    KApp.approveAllNoneLeft: 'Esses pedidos já tinham sido respondidos ou cancelados.',
    KApp.cardPendingTodayLine: 'Pedido de hoje sem resposta: {0}',
    KApp.cardPendingTodayBody: '{0} segue responsável até {1} responder.',
    KApp.cardPendingTodayYouStay: 'Você segue responsável até {0} responder.',
    KApp.cardPendingTodayUntilYou: '{0} segue responsável até você responder.',
    KApp.cardPendingTodayYouUntilYou: 'Você segue responsável até responder ao pedido.',
    KApp.cardPendingTodayCancel: 'Cancelar pedido',
    KApp.noticeMineInfo: 'Você avisou que {0}{1}.{2}',
    KApp.noticeMinePickup: 'Você avisou que {0}{1} e precisa que alguém busque a criança.{2}',
    KApp.noticeMineKeep: 'Você avisou que {0}{1} e precisa que alguém fique com a criança hoje.{2}',
    KApp.noticeQuickAction: 'Avisar',
    KApp.auditSwapAsked: 'pediu uma troca para este dia',
    KApp.pdfSwapAsked: 'Pediu uma troca para o dia',
    KApp.sumPlannedToDate: 'Planejado até hoje',
    KApp.sumPlannedRemaining: 'Planejado restante',
    KApp.sumFutureAccepted: 'Trocas futuras já aceitas: {0}',
    KApp.chatPdfNotRead: 'Não lida até a emissão',
    KApp.expensePdfChild: 'Criança',
    KApp.pdfChangeFromTo: 'de {0} para {1}',
    KApp.pdfReadyAnnounce: 'Relatório gerado.',
    KApp.pdfChildrenPick: 'Crianças no cabeçalho',
    KApp.attestRetry: 'Tentar de novo',
    KApp.wizPreset311: 'Fins de semana alternados (sex–dom)',
    KApp.wizPreset321611: 'Fins de semana alternados + pernoite de quarta',
    KApp.wizAnchoredStart: 'Este modelo começa numa sexta: o início passou para {0}.',
    KApp.wizContinues: 'Continua o plano: no dia anterior a criança estava com {0}.',
    KApp.wizPhasedStart: 'O plano começa em {0} e já entra no ritmo deste modelo, sem deixar dias vazios.',
    KApp.errHandoffParty: 'Só quem entrega ou recebe a criança neste dia pode mudar o horário da entrega.',
    KApp.noticeHandoffPartyOnly: 'O horário é de quem entrega e de quem recebe a criança.',
    KApp.noticeHandoffPartySend: 'Para avisar de um imprevisto, envie um {0}.',
    KApp.noticeHandoffPartySendLink: 'aviso',
    KApp.noticeHandoffPartyChat: 'Para combinar outro horário, fale na {0}.',
    KApp.noticePushCategory:
        'Avisos do dia',
    KApp.noticePushCategoryDetail:
        'Atrasos e imprevistos de hoje.',
    KApp.swapStoryAsked: 'Troca pedida por {0} em {1}',
    KApp.swapStoryApproved: 'aprovada por {0} em {1}',
    KApp.swapStoryAuto: 'aprovada automaticamente em {0}',
    KApp.swapStorySeeHistory: 'Ver no Histórico',
    KApp.frozenViewDay: 'Ver o dia',
    KApp.frozenAlreadyResolved: 'Esta solicitação já foi resolvida.',
    KApp.errConflictReloaded: 'Outro responsável salvou este dia primeiro. O dia foi recarregado: confira e salve de novo.',
    KApp.expenseDiffLine: '{0}: de {1} para {2}',
    KApp.expenseDiffAmount: 'Valor',
    KApp.expenseDiffSplit: 'Divisão: {0}',
    KApp.expenseDiffShare: '{0} de {1} para {2}',
    KApp.expenseDiffNone: 'nenhum campo mudou',
    KApp.expenseAnswerYesTitle: 'Confirmar que recebeu',
    KApp.expenseAnswerNoTitle: 'Dizer que não recebeu',
    KApp.expenseAnswerYesAsk: 'Você recebeu {0} de {1}? O pagamento entra no saldo, e esta resposta não pode ser desfeita.',
    KApp.expenseAnswerNoAsk: 'Você não recebeu {0} de {1}? O pagamento fica fora do saldo, guardado no registro, e esta resposta não pode ser desfeita.',
    KApp.expenseAnswerNote: 'Comentário (opcional)',
    KApp.expenseAnswerNoteHint: 'Ex.: chegou só uma parte',
    KApp.expenseReference: 'Referência (opcional)',
    KApp.expenseReferenceHint: 'Ex.: o identificador do Pix',
    KApp.expenseReferenceLine: 'Referência: {0}',
    KApp.expenseNoteLine: 'Comentário de {0}: {1}',
    KApp.expenseBadgeRejected: 'Não confirmado',
    KApp.expenseBadgeCancelled: 'Desfeito',
    KApp.expenseOutOfBalance: 'fora do saldo',
    KApp.expensePdfUnconfirmed: 'Pagamentos registrados e não confirmados',
    KApp.expensePdfUnconfirmedLine: '{0} — {1} registrou {2} pagos a {3}: {4}',
    KApp.expensePdfStatusPending: 'aguardando a confirmação',
    KApp.expensePdfStatusRejected: '{0} disse que não recebeu, em {1}',
    KApp.expensePdfStatusCancelled: 'desfeito por quem registrou, em {0}',
    KApp.chatNav: 'Comunicação',
    KApp.chatTabChat: 'Conversa',
    KApp.chatTabNotifications: 'Notificações',
    KApp.chatTabCount: '{0} ({1})',
    KApp.chatNotice: 'O que se escreve aqui é permanente: não se edita nem se apaga, toda a família lê, e pode ir ao PDF ou a um processo.',
    KApp.chatEmpty: 'A conversa da família começa aqui.',
    KApp.chatHint: 'Escreva para a família',
    KApp.chatSend: 'Enviar',
    KApp.chatReply: 'Responder citando',
    KApp.chatQuoting: 'Respondendo a {0}',
    KApp.chatCancelQuote: 'Tirar a citação',
    KApp.chatCiteDay: 'Citar um dia',
    KApp.chatCitedDay: 'Dia citado: {0}',
    KApp.chatRemoveDay: 'Tirar o dia citado',
    KApp.chatReadBy: 'Lida por {0}',
    KApp.chatNotRead: 'Ainda não lida',
    KApp.chatReadEntry: '{0} ({1})',
    KApp.chatSearch: 'Buscar na conversa',
    KApp.chatSearchClose: 'Fechar a busca',
    KApp.chatComposerPermanent: 'Permanente: não se edita nem se apaga.',
    KApp.chatShowInThread: 'Ver na conversa',
    KApp.chatOpenQuoted: 'Ir para a mensagem citada',
    KApp.chatGoToDate: 'Ir para a data',
    KApp.chatSearchEmpty: 'Nada encontrado para "{0}".',
    KApp.chatLoadOlder: 'Mostrar mensagens anteriores',
    KApp.premMethodPlay: 'Google Play',
    KApp.viewerDeletionNoVote: 'Você acompanha o plano como visualizador: a decisão de excluir a família é dos responsáveis.',
    KApp.leavingLoadFailed: 'Não conseguimos carregar sua saída agora. Confira a internet e tente de novo.',
    KApp.profLeaveBilling: 'A assinatura Premium da família continua cobrando depois que você sair. Se quiser interrompê-la, cancele antes.',
    KApp.profLeaveCancelFirst: 'Cancelar a assinatura antes de sair',
    KApp.chatUnmute: 'Ligar o push da Conversa',
    KApp.chatNewOne: '1 mensagem nova',
    KApp.chatNewMany: '{0} mensagens novas',
    KApp.authResendConfirmation: 'Reenviar e-mail de confirmação',
    KApp.authResendSent: 'Enviamos de novo. Confira também a caixa de spam e a de promoções.',
    KApp.authResendWait: 'Reenviar em {0} s',
    KApp.pendingLinkLoginNote: 'Entre para ver os pedidos que esperam sua resposta.',
    KApp.authLinkExpired: 'Este link expirou ou já foi usado. Entre com seu e-mail e senha — se o e-mail ainda não foi confirmado, você poderá pedir um novo link aqui.',
    KApp.registerCheckSpam: 'Não chegou? Confira a caixa de spam e a de promoções.',
    KApp.registerFixEmail: 'Corrigir o e-mail',
    KApp.registerInviteEmailHelper: 'Pode ser outro e-mail. Se for diferente do convite, enviaremos um link de confirmação.',
    KApp.registerInviteConfirmJoins: 'Ao confirmar, você entra na família {0}.',
    KApp.updatePwdRequestNew: 'Pedir novo link',
    KApp.authErrSamePassword: 'A nova senha precisa ser diferente da atual.',
    KApp.inviteUnreachableTitle: 'Não conseguimos conferir o convite',
    KApp.inviteUnreachableBody: 'Parece que a conexão caiu. O convite continua guardado — confira a internet e tente de novo.',
    KApp.inviteRetry: 'Tentar de novo',
    KApp.inviteEmailMismatch: 'Este convite foi enviado para {0}, e você entrou como {1}. Se o convite é seu, use "Entrar com outra conta" — ele fica guardado.',
    KApp.inviteSignedInTitle: 'Este convite é para outra conta',
    KApp.inviteSignedInBody: 'Este aparelho está conectado como {0}. O convite de {1} para a família {2} é para {3}. Para aceitá-lo, saia desta conta e continue.',
    KApp.inviteSignedInTitleLink: 'Entrar com outra conta?',
    KApp.inviteSignedInBodyLink: 'Este aparelho está conectado como {0}. Para aceitar o convite de {1} para a família {2} com outra conta, saia desta conta e continue.',
    KApp.inviteSignOutContinue: 'Sair e continuar',
    KApp.inviteNotNow: 'Agora não',
    KApp.inviteAcceptedTitle: 'Este convite já foi aceito',
    KApp.inviteAcceptedBody: 'É só entrar com a conta que aceitou o convite.',
    KApp.inviteOfferTitle: 'Você tem um convite',
    KApp.inviteOfferBody: '{0} convidou você para a família {1} — entrar nela? A família que você criou ainda está vazia (sem outros membros nem dias planejados) e será descartada.',
    KApp.inviteOfferJoin: 'Entrar na família',
    KApp.loginInvitedHint: 'Recebeu um convite? Abra o link do convite que chegou para você — é ele que liga a sua conta à família.',
    KApp.chatMute: 'Silenciar o push da Conversa',
    KApp.chatMuteLead: 'A notificação continua no app; só o celular deixa de tocar.',
    KApp.chatMuted: 'Push da Conversa silenciado.',
    KApp.chatUnmuted: 'Push da Conversa ligado.',
    KApp.chatReadOnly: 'Você acompanha o plano: lê a Conversa, mas não escreve nela.',
    KApp.chatPremium: 'Escrever na Conversa é um recurso Premium. Sem o Premium, o que já foi dito fica para leitura.',
    KApp.chatOff: 'A Conversa ainda não está disponível.',
    KApp.chatErrLoad: 'Não foi possível carregar a Conversa.',
    KApp.chatTooLong: 'Um envio é limitado a {0} caracteres.',
    KApp.chatYou: 'Você',
    KApp.chatFormerMember: 'Ex-membro',
    KApp.chatSendFailed: 'Não foi possível enviar. Tente de novo.',
    KApp.chatPdfInclude: 'Incluir a Conversa do período',
    KApp.chatExport: 'Exportar conversa',
    KApp.chatExportTitle: 'Exportar a Conversa em PDF',
    KApp.chatExportLead: 'O relatório começa nos últimos {0} dias, com a Conversa incluída. Dá para mudar o período e as opções antes de gerar.',
    KApp.chatExportQr: 'O PDF sai verificável por QR code: quem recebe confere que o arquivo não foi alterado.',
    KApp.chatExportPremium: 'Exportar a Conversa em PDF faz parte do Premium.',
    KApp.chatPdfSection: '{0}. Conversa da família',
    KApp.chatPdfLead: 'O que a família escreveu na Conversa no período, na ordem, como foi escrito. Nada na Conversa se edita ou se apaga.',
    KApp.chatPdfEmpty: 'Nada foi escrito na Conversa no período.',
    KApp.chatPdfReply: 'em resposta a {0}',
    KApp.agendaPremiumBenefit: 'Agenda completa da criança: escola, saúde, remédios e atividades, com rotinas e lembretes',
    KApp.attestPremiumBenefit: 'Relatório em PDF verificável por QR code',
    KApp.expensePremiumBenefit: 'Despesas compartilhadas, com o acerto confirmado por quem recebe',
    KApp.chatPremiumBenefit: 'Conversa da família, permanente e com leitura confirmada',
    KApp.freePlanTitle: 'O que muda no plano gratuito',
    KApp.freePlanLead: 'Quando o Premium termina, nada é apagado.',
    KApp.freePlanStays: 'O calendário e os pedidos de troca continuam como estão.',
    KApp.freePlanHorizon: 'O calendário volta a planejar até {0} meses à frente.',
    KApp.expenseFreePlanLine: 'Despesas: as lançadas ficam só para leitura. Um acerto em aberto ainda pode ser registrado até o saldo, confirmado ou cancelado.',
    KApp.expensePushCategory:
        'Despesas',
    KApp.expensePushCategoryDetail:
        'Lançamentos e acertos.',
    KApp.chatFreePlanLine: 'Conversa: o que já foi dito fica para leitura.',
    KApp.viewerPremiumBenefit: 'Até {0} visualizadores, que acompanham o plano sem editar',
    KApp.famReferralTitle: 'Indique uma família',
    KApp.famReferralRule: 'Quando uma família que vocês indicaram assinar o Premium e o primeiro pagamento dela passar um período sem estorno, a sua família ganha um mês de Premium, até um limite por ano.',
    KApp.famReferralShareText: 'Usamos o Entrelares para organizar o calendário da guarda compartilhada. Para criar o da sua família, comece por este link:',
    KApp.calExportAction: 'Exportar para outro calendário',
    KApp.calExportLead: 'Gera um arquivo .ics para o Google Agenda, o Outlook ou o Calendário do iPhone. É uma cópia de agora: depois de uma troca, exporte de novo.',
    KApp.calExportPeriod: 'Período',
    KApp.calExportPeriodMonth: 'Mês',
    KApp.calExportPeriodYear: 'Ano',
    KApp.calExportPeriodCustom: 'Personalizado',
    KApp.calExportFrom: 'De',
    KApp.calExportTo: 'Até',
    KApp.calExportPeriodInvalid: 'A data final vem antes da inicial.',
    KApp.calExportLayers: 'O que exportar',
    KApp.calExportHandoffs: 'Entregas',
    KApp.calExportHandoffsHint: 'Quem entrega para quem, no horário da entrega',
    KApp.calExportEvents: 'Eventos das crianças',
    KApp.calExportDays: 'Dias de cada responsável',
    KApp.calExportKinds: 'Tipos de evento',
    KApp.calExportChildren: 'Crianças',
    KApp.calExportScope: 'Para quem',
    KApp.calExportScopeFamily: 'Toda a família',
    KApp.calExportScopeMine: 'Só o que envolve você',
    KApp.calExportReminders: 'Incluir lembretes',
    KApp.calExportRemindersHint: 'O lembrete de cada evento e 60 minutos antes de cada entrega. O app já manda notificação: ligue só se quiser as duas.',
    KApp.calExportCountOne: '1 evento',
    KApp.calExportCountMany: '{0} eventos',
    KApp.calExportEmpty: 'Nada para exportar com essas escolhas.',
    KApp.calExportSubmit: 'Exportar',
    KApp.calExportTip: 'No Google Agenda, importe pelo computador, em Configurações > Importar e exportar. Dica: importe num calendário só do Entrelares, que se apaga de uma vez.',
    KApp.calExportPremium: 'Exportar para outro calendário é um recurso Premium.',
    KApp.calExportDone: 'Arquivo do calendário pronto.',
    KApp.calExportError: 'Não foi possível exportar o calendário. Tente de novo.',
    KApp.calExportHandoff: 'Entrega: {0} → {1}',
    KApp.calExportHandoffNoTime: 'Entrega: {0} → {1} (sem horário definido)',
    KApp.calExportWith: 'Com {0}',
    KApp.calExportCalendarName: 'Entrelares — {0}',
    KApp.calExportPremiumBenefit: 'Entregas e eventos das crianças exportados para o Google Agenda, o Outlook ou o iPhone',
    KApp.swapToolsPremiumMark: 'Recurso Premium',
    KApp.swapToolsLockedTooltip: '{0} (recurso Premium)',
    KApp.swapToolsPremiumBenefit: 'Pedidos de troca respondidos mais rápido: a prévia de como fica o calendário, o resumo para enviar e aprovar vários de uma vez',
  };
}

/// EN — same rules as the main catalog: placeholder SETS match PT-BR.
abstract final class StringsAppEn {
  static const Map<String, String> values = {
    KApp.sessionRestoredExpired: 'Your previous session expired.',
    KApp.sessionExpired: 'Session expired — sign out and sign in again.',
    KApp.errCalendarLoad: 'Could not load the calendar.',
    KApp.sheetNoResponsible: 'No caregiver assigned to this day.',
    KApp.sheetPlanned: 'Planned: {0}',
    KApp.sheetHandoffAt: 'Handover at {0}',
    KApp.sheetNote: 'Note: {0}',
    KApp.sheetWhoQuestion: 'Who has the child on this day?',
    KApp.sheetSave: 'Save',
    KApp.errDaySave: 'Could not save the day.',
    KApp.errSwapPendingExists:
        'There is already a pending request for this day — the calendar has '
            'been refreshed.',
    KApp.errConcurrentSaveRetry:
        'The other caregiver saved this day first — refresh the calendar and '
            'try again.',
    KApp.editorRetroBeyondFree:
        'The free plan corrects only the last {0} days. Activate Premium to '
            'correct older days (up to {1} months).',
    KApp.editorRetroBeyondPremium:
        'Retroactive corrections reach up to {0} months back.',
    KApp.bulkProgressSaving: 'Saving {0}/{1}...',
    KApp.wizErrTooFewBlocks: 'The cycle needs at least 1 block.',
    KApp.wizErrBlockDays: 'Each block needs at least 1 day.',
    KApp.wfProgressProcessing: 'Processing {0}/{1}...',
    KApp.commonShare: 'Share',
    KApp.commonMoreActions: 'More actions',
    KApp.sudoErrCooldown: 'Too many attempts. Wait {0} seconds.',
    KApp.sudoErrNoSession: 'Invalid session. Sign in again.',
    KApp.sudoErrWrongPassword: 'Wrong password.',
    KApp.sudoErrGeneric: 'Could not confirm. Try again.',
    KApp.sudoErrConnection:
        'Connection to the server failed. Check your internet and try again.',
    KApp.sudoSendCode: 'Get a code by e-mail',
    KApp.sudoSendingCode: 'Sending...',
    KApp.sudoCodeSentTo: 'We sent a code to {0}. It is valid for {1} minutes.',
    KApp.sudoCodeLabel: '6-digit code',
    KApp.sudoUsePassword: 'Confirm with your password',
    KApp.sudoErrCodeShape: 'The code has 6 digits.',
    KApp.sudoErrCodeSend: 'Could not send the code. Try again.',
    KApp.profErrNameTooShort: 'Enter a name with at least 2 characters.',
    KApp.profErrPasswordShort: 'The password needs at least 8 characters.',
    KApp.rolesCreateTitle: 'Create role',
    KApp.rolesEditTitle: 'Edit role',
    KApp.rolesToastUpdated: 'Role updated!',
    KApp.rolesNoEmoji: 'No emoji',
    KApp.inviteErrRoleRequired: 'Select the role of the person you are inviting.',
    KApp.shellUnderConstructionTitle: 'Under construction',
    KApp.shellUnderConstructionBody:
        'This screen arrives in an upcoming update.',
    KApp.storeManage: 'Manage subscription on Google Play',
    KApp.storeRestore: 'Already subscribed — restore purchase',
    KApp.storeUnavailable:
        'The store did not answer just now. Try again in a moment — if you '
            'already subscribed, your Premium is still valid.',
    KApp.storePending:
        'We are confirming your purchase with Google. This usually takes a few '
            'seconds.',
    KApp.storeErrPurchase:
        'Could not complete the purchase. Nothing is charged without Google '
            'confirming it.',
    KApp.storeToastActive: 'Premium active!',
    KApp.authGoogle: 'Continue with Google',
    KApp.authGoogleErr: 'Could not open Google sign-in. Try again.',
    KApp.onbFounderTitle: 'Complete your sign-up',
    KApp.onbFounderSubtitle:
        'Your Google account is ready. Now tell us who you are to create '
            'your family.',
    KApp.onbFounderCta: 'Create my family',
    KApp.onbClaimCta: 'Join the family',
    KApp.onbSubmitting: 'Sending...',
    KApp.onbSwitchAccount: 'Sign in with another account',
    KApp.onbSignedInAs: 'Signed in as {0}',
    KApp.onbErrGeneric: 'Could not finish the sign-up. Try again.',
    KApp.signupStep: 'Step {0} of {1} · {2}',
    KApp.signupStepAccount: 'Your account',
    KApp.signupStepFamily: 'Your family',
    KApp.signupContinue: 'Continue',
    KApp.signupBack: 'Back',
    KApp.roleOther: 'Other…',
    KApp.roleOtherTitle: 'What is your role in the family?',
    KApp.profLoginMethod: 'How you sign in',
    KApp.profLoginMethodGoogle: 'Google account',
    KApp.profLoginMethodNote:
        'You sign in with your Google account and have no password yet.',
    KApp.profLoginMethodsIntro:
        'This account has more than one way in. Any one of them opens it on '
            'its own.',
    KApp.profLoginMethodPassword: 'E-mail and password',
    KApp.profLoginMethodPasswordNote:
        'Your e-mail and the password you set in the Password section below.',
    KApp.profLoginMethodGoogleLinkedNote:
        'Opens this login on its own — even after you change the password or '
            'the e-mail on this screen.',
    KApp.profLoginMethodGoogleNeutralNote: 'Opens this login on its own.',
    KApp.profLoginMethodOther: 'Another provider: {0}',
    KApp.profLoginMethodOtherNote: 'Opens this login on its own.',
    KApp.profEditData: 'Edit details',
    KApp.profSetPasswordAction: 'Set a password',
    KApp.profSetPasswordTitle: 'Set a password',
    KApp.profSetPasswordLead: 'A second way in: your e-mail and this password. The Google account keeps opening your login. To confirm it is you, ask for the code we send to your e-mail.',
    KApp.profSetPasswordDone: 'Password set. You can now also sign in with your e-mail and this password.',
    KApp.profPasswordSummary:
        'Password set. Change it here or reset it by e-mail.',
    KApp.pushTitle: 'Phone notifications',
    KApp.pushHintOff:
        'Get a notification when someone asks for a swap, or answers yours — even '
            'with the app closed.',
    KApp.pushHintOn: 'This device receives swap and deadline notifications.',
    KApp.pushHintUnsupported:
        'Phone notifications work in the installed app. Here in the browser you '
            'see everything on this screen.',
    KApp.pushHintInstallIos:
        'On iPhone, notifications only work with Entrelares on your Home '
            'Screen.',
    KApp.pushInstallHow: 'How to install',
    KApp.pushHintNeedsSafari:
        'On iPhone, notifications only work with Entrelares on your Home '
            'Screen. To install it, open this address in Safari — the steps we '
            "show are Safari's.",
    KApp.pushHintReallowApp:
        'Notifications from Entrelares are blocked on this device. To allow '
            'them: open Settings > Notifications > App notifications, tap '
            'Entrelares and turn notifications on. Names may vary by '
            'manufacturer.',
    KApp.pushHintReallowIos:
        'Notifications from Entrelares are blocked on this iPhone. To allow '
            'them: open Settings > Notifications, tap Entrelares and turn on '
            'Allow Notifications.',
    KApp.pushHintReallowBrowser:
        'Notifications from Entrelares are blocked in this browser. To allow '
            'them: tap the icon to the left of the address, turn Notifications '
            'on and reload the page.',
    KApp.pushHintUnsupportedHere:
        'This device does not receive notifications from Entrelares. You still '
            'see everything on this screen and by e-mail.',
    KApp.pushEnable: 'Turn notifications on',
    KApp.pushTodayMessage:
        'Turn notifications on: no more swap e-mails.',
    KApp.pushTodayAction: 'Turn on',
    KApp.pushTodayDismiss: 'Not now',
    KApp.pushDisable: 'Turn off',
    KApp.pushStatusOnTooltip: 'Phone notifications: on',
    KApp.pushToastOn: 'Notifications are on for this device.',
    KApp.pushToastOff: 'Notifications are off for this device.',
    KApp.pushErrEnable:
        'Could not turn notifications on right now. You still get everything on this '
            'screen and by e-mail.',
    KApp.cardPlanTitle: 'No day planned yet',
    KApp.cardPlanHint: 'The wizard fills a whole month from a pattern.',
    KApp.cardPlanAction: 'Plan',
    KApp.registerChildName: 'Child\'s first name (optional)',
    KApp.registerChildNameHint:
        'First name only. The app will say the name instead of "the child"; '
            'you can add it later, under Family.',
    KApp.tourTodayTitleNamed: 'Who has {0} today',
    KApp.swapAskKeepNamed: '{0} asks you to keep {2} {1}.',
    KApp.swapAskTakeNamed: '{0} asks to keep {2} {1}, which is your day.',
    KApp.noticeRequestPickupNamed: 'Can someone collect {0}?',
    KApp.noticeRequestKeepNamed: 'Can someone keep {0} today?',
    KApp.noticeMinePickupNamed:
        'You said you {0}{1} and need someone to collect {3}.{2}',
    KApp.noticeMineKeepNamed:
        'You said you {0}{1} and need someone to keep {3} today.{2}',
    KApp.famInviteEmailUnsentBadge: 'E-mail not sent',
    KApp.famInviteEmailUnsentHint:
        'The e-mail did not go out. Share the link — WhatsApp usually works '
            'best.',
    KApp.famShareAgain: 'Share again',
    KApp.inviteHelpTitle: 'Send the invitation',
    KApp.inviteHelpTitleNamed: 'Invitation for {0}',
    KApp.inviteHelpIntro: 'Pick a message and, if you like, adjust it your way. Explaining what the invitation and the shared calendar are for helps the person who receives it understand the goal.',
    KApp.inviteMailedTitle: 'Invitation sent by e-mail',
    KApp.inviteMailedTo: 'The invitation went to {0}.',
    KApp.inviteMailedAlso: 'If you like, you can also send the link on WhatsApp or another app, with a message of your own.',
    KApp.inviteMailedShare: 'Send it too',
    KApp.inviteMailedLater: 'Not now',
    KApp.inviteHelpMessageLabel: 'Your message',
    KApp.inviteHelpLinkNote: 'The invitation link goes alone on the last line: {0}',
    KApp.inviteHelpChipShort: 'Short',
    KApp.inviteHelpChipExplain: 'Explanatory',
    KApp.inviteHelpChipChild: 'About the child',
    KApp.inviteHelpChipSteps: 'How to join',
    KApp.inviteHelpHello: 'Hi {0}.',
    KApp.inviteHelpHelloAnon: 'Hi!',
    KApp.inviteHelpWhatsApp: 'Send on WhatsApp',
    KApp.inviteHelpCopy: 'Copy',
    KApp.inviteHelpCopied: 'Message copied',
    KApp.inviteHelpMsgShort: "I've organized {0}'s calendar on Entrelares. If you'd like to see the days and arrange swaps there, it's through this link:",
    KApp.inviteHelpMsgShortNoChild: "I've organized the child's calendar on Entrelares. If you'd like to see the days and arrange swaps there, it's through this link:",
    KApp.inviteHelpMsgExplain: "I'm using Entrelares to organize {0}'s calendar: who is with them on each day, the handoff times and the swaps agreed on, all in one place. Joining costs you nothing, and you see the same calendar I do. Here is the invitation:",
    KApp.inviteHelpMsgExplainNoChild: "I'm using Entrelares to organize the child's calendar: who is with them on each day, the handoff times and the swaps agreed on, all in one place. Joining costs you nothing, and you see the same calendar I do. Here is the invitation:",
    KApp.inviteHelpMsgChild: "To make {0}'s routine calmer, I've planned the next days on Entrelares. That way it's clear who is with {0} on each day, and handoffs happen without mix-ups. Take a look when you can:",
    KApp.inviteHelpMsgChildNoChild: "To make the child's routine calmer, I've planned the next days on Entrelares. That way it's clear who is with the child on each day, and handoffs happen without mix-ups. Take a look when you can:",
    KApp.inviteHelpMsgSteps: "Joining {0}'s calendar is quick: 1) open the link below; 2) create your account — joining costs you nothing; 3) that's it, the days show up for you. If you get stuck on any step, tell me and I'll help.",
    KApp.inviteHelpMsgStepsNoChild: "Joining the child's calendar is quick: 1) open the link below; 2) create your account — joining costs you nothing; 3) that's it, the days show up for you. If you get stuck on any step, tell me and I'll help.",
    KApp.inviteHelpImageToggle: 'Attach a picture of the next days',
    KApp.shareWithImage: 'Send with the picture',
    KApp.shareTextOnlyWhatsApp: 'Text only on WhatsApp',
    KApp.shareImageDropped: 'The picture could not be attached: only the text was shared.',
    KApp.inviteHelpImageNote: 'Pick WhatsApp in the share menu: the picture goes with the text as its caption.',
    KApp.inviteHelpImageTitle: "{0}'s next days",
    KApp.inviteHelpImageTitleNoChild: 'The next days',
    KApp.inviteHelpImageRange: '{0} to {1}',
    KApp.inviteHelpImageUnplanned: 'No one planned yet',
    KApp.inviteHelpImageFooter: 'Organized on Entrelares',
    KApp.inviteTipsTitle: 'Tips on how to invite calmly',
    KApp.inviteTipPlanFirst: 'Plan the days before inviting: a calendar that is ready shows what the app is for better than any explanation.',
    KApp.inviteTipTalkFirst: 'If you can, talk first. A message from you saying why you are using the app lands better than a link on its own.',
    KApp.inviteTipChild: "Talk about {0}'s routine, not about the two of you.",
    KApp.inviteTipChildNoName: "Talk about the child's routine, not about the two of you.",
    KApp.inviteTipFree: 'Say that joining costs nothing and that they will see the same calendar you do.',
    KApp.inviteTipTime: 'Give it time, without insisting. If the invitation expires, you get a notification and can share it again.',
    KApp.inviteTipIfNot: 'If they do not want to join, that is fine: the calendar keeps working with you, the days planned for them stay as they are, and the invitation can be sent again later.',
    KApp.famInviteHelpMenu: 'Help them understand the invitation',
    KApp.notifInviteHelpAction: 'See ready-made messages',
    KApp.notifSendInviteAction: 'Send the invitation',
    KApp.famShareInvite: 'Share invitation',
    KApp.famInviteByEmail: 'Invite by e-mail',
    KApp.famInviteLinkLabel: 'Invitation by link',
    KApp.famInviteLinkBadge: 'Link active',
    KApp.famInviteLinkHint: 'Anyone with the link can join, once, until {0}.',
    KApp.famNoInviteBadge: 'Not invited yet',
    KApp.famNoInviteHint: 'Share the invitation so this person can join the app.',
    KApp.famAddAndShare: 'Add and share the invitation',
    KApp.famInviteEmailOptionalLink: 'Optional: the invitation goes out as a link for you to send on WhatsApp. With an e-mail it also goes by e-mail.',
    KApp.famInviteEmailTaken:
        'This e-mail already has an account in another Entrelares family. '
            'One e-mail belongs to one family: to take part in both, that '
            'person uses another e-mail for this invitation.',
    KApp.registerMigrationOtherEmail:
        'To keep both families, ask for an invitation to another e-mail '
            'instead of deleting this registration.',
    KApp.premAdminNamedOne: '{0} can take out Premium for the family.',
    KApp.premAdminNamedMany: '{0} can take out Premium for the family.',
    KApp.premAskAdmin: 'Ask the administrator',
    KApp.premAskAdmins: 'Ask the administrators',
    KApp.premAskAdminSent: 'Request sent to {0}.',
    KApp.frozenDayStarted:
        'THE DAY HAS STARTED — with no handover time, the deadline counts from midnight',
    KApp.calDayStartedAwaitingYou: 'The day has started. Awaiting your reply',
    KApp.notifTagDayStartedShort: 'DAY STARTED',
    KApp.famPendingBadge: 'Not joined yet',
    KApp.famPendingHint:
        'No account yet: you plan this person\'s days, and swaps become '
            'available once they join.',
    KApp.famInviteName: 'Name',
    KApp.famInviteNameHint: 'Name on the calendar',
    KApp.famInviteEmailOptional:
        'Optional: with an e-mail the invitation goes out now. Without it, '
            'you plan the days and invite later.',
    KApp.famAddWithoutInvite: 'Add to the calendar',
    KApp.famPendingAdded:
        '{0} is on the calendar now. Invite them whenever it makes sense.',
    KApp.famPendingInvite: 'Invite',
    KApp.famPendingInviteTitle: 'Invite {0}',
    KApp.famPendingRemove: 'Remove',
    KApp.famPendingRemoveConfirm:
        'Remove {0} from the calendar? Future days planned for them are '
            'freed; past ones stay in the history.',
    KApp.famPendingRemoved: '{0} was removed from the calendar.',
    KApp.famPendingRemoveTitle: 'Remove {0}',
    KApp.famRevokeTitle: 'Revoke invitation',
    KApp.famRevokeConfirm:
        'Revoke the invitation to {0}? The link they received stops working.',
    KApp.famAttachInvite: 'Add to the calendar',
    KApp.famAttachTitle: 'Add {0} to the calendar',
    KApp.famAttachHint:
        'You can plan this person\'s days right away. The invitation already '
            'sent still stands — same link.',
    KApp.famAttached:
        '{0} is on the calendar now. The invitation already sent still stands.',
    KApp.inviteErrNameRequired: 'Enter the name of the person you are adding.',
    KApp.soloWizReplaceHint:
        'Clears the days already planned in the generated period, including the ones marked as swapped, and creates the new plan in one go.',
    KApp.soloClearMonthBodyOne:
        '{0} planned day from {1} to {2} will be cleared, even if marked as swapped. The history is not deleted.',
    KApp.soloClearMonthBodyMany:
        '{0} planned days from {1} to {2} will be cleared, including the ones marked as swapped. The history is not deleted.',
    KApp.soloCarerLabel:
        'Who has this day',
    KApp.soloCarerHint:
        'You are the only person with an account in this family, so the change takes effect at once, with no request. When another caregiver joins, changing who has a day will need their answer again.',
    KApp.soloMarkSwapped:
        'Mark as a swapped day',
    KApp.soloMarkSwappedHint:
        'The plan stays with {0} and the calendar shows the swap. Unmarked, the day\'s plan changes.',
    KApp.soloBulkCarerLabel:
        'Who has these days',
    KApp.soloBulkKeep:
        'Keep as it is',
    KApp.soloBulkMarkSwapped:
        'Mark as swapped days',
    KApp.soloBulkMarkSwappedHint:
        'The plan of each day is kept and the calendar shows the swap. Unmarked, the plan of the days changes.',
    KApp.sheetSwapUnavailablePending:
        '{0} has not joined the app yet. You can change the planned parent; '
            'swaps become available once the account is created.',
    KApp.calMemberPending: '(pending)',
    KApp.onbStepInviteHintPending:
        'The other caregiver is already on the calendar. Share the '
            'invitation so they can join the app.',
    KApp.auditActionPendingAdded: 'Caregiver added to the calendar',
    KApp.auditActionPendingRemoved: 'Caregiver removed from the calendar',
    KApp.auditActionPendingClaimed: 'Caregiver joined through the invitation',
    KApp.handoffBanner: 'You already have the app on this device.',
    KApp.handoffOpen: 'Open in the app',
    KApp.handoffDismiss: 'Not now',
    KApp.playInviteBanner: 'Entrelares also has an Android app on Google Play.',
    KApp.playInviteOpen: 'Install',
    KApp.playInviteDismiss: 'Not now',
    KApp.installHintBanner: 'Put Entrelares on your Home Screen.',
    KApp.installHintHow: 'Show me how',
    KApp.installHintDismiss: 'Not now',
    KApp.installHintTitle: 'Install on iPhone or iPad',
    KApp.installHintSubtitle:
        'Entrelares opens like an app, with an icon on your screen and no '
            'app store. Two taps in Safari:',
    KApp.installHintStepShare:
        'Tap the <strong>Share</strong> button (a square with an arrow '
            'pointing up). If it is not in view, tap <strong>⋯</strong> and '
            'choose <strong>Share</strong>.',
    KApp.installHintStepAdd:
        '<strong>Scroll the list</strong> to <strong>Add to Home '
            'Screen</strong>, turn on <strong>Open as Web App</strong> (if it '
            'shows) and tap <strong>Add</strong>.',
    KApp.installHintNote:
        'Button names may vary slightly with your iOS version.',
    KApp.offlineStrip: 'Offline · data from {0}',
    KApp.offlineStripNoData: 'Offline · nothing loaded yet',
    KApp.offlineMonthNotLoaded:
        'Offline — this month has not been loaded on this device yet.',
    KApp.offlineWriteBlocked:
        'Offline — connect to make changes. Nothing was sent.',
    // ── U-35 Família split ──
    KApp.famPlanRow: 'Plan and payment',
    KApp.helpTitle: 'Help & contact',
    KApp.helpProfileRowSub: 'Ask a question or report a problem',
    KApp.helpLoginLink: 'Need help?',
    KApp.helpIntro: 'Write to the Entrelares team — a question, a problem, a suggestion. The reply arrives by e-mail.',
    KApp.helpCategoryLabel: 'What is it about?',
    KApp.helpCatQuestion: 'Question',
    KApp.helpCatProblem: 'Problem or error',
    KApp.helpCatSuggestion: 'Suggestion',
    KApp.helpCatPrivacy: 'Privacy and data',
    KApp.helpCatOther: 'Other',
    KApp.helpMessageLabel: 'Message',
    KApp.helpMessageHint: 'Tell us what happened or what you want to know.',
    KApp.helpMessageTooShort: 'Write at least {0} characters.',
    KApp.helpEmailLabel: 'Your e-mail, for the reply',
    KApp.helpEmailInvalid: 'Enter a valid e-mail.',
    KApp.helpReplyTo: 'The reply goes to {0}.',
    KApp.helpDiagLabel: 'Include technical information',
    KApp.helpDiagHelper: 'Helps us understand a problem. It never includes your calendar or family data.',
    KApp.helpDiagPreview: 'See what will be sent',
    KApp.helpDiagVersion: 'Version',
    KApp.helpDiagChannel: 'Channel',
    KApp.helpDiagPlatform: 'System',
    KApp.helpDiagLanguage: 'Language',
    KApp.helpDiagRoute: 'Screen',
    KApp.helpSend: 'Send',
    KApp.helpSentTitle: 'Message sent',
    KApp.helpSentBody: 'Request #{0}. We reply within 2 business days, to {1}.',
    KApp.helpBack: 'Back',
    KApp.helpErrRateLimited: 'You sent several messages in a short time. Try again later, or write directly to {0}.',
    KApp.helpErrSendFailed: 'We could not deliver your message right now. Write directly to {0}.',
    KApp.helpErrOffline: 'No connection. The message was not sent — try again when you have signal.',
    KApp.helpErrFailed: 'It could not be sent. Try again, or write to {0}.',
    KApp.helpMailtoLead: 'Prefer to write by e-mail?',
    KApp.famPlanRowFree: 'Free',
    KApp.famPlanRowTrialOne: 'Premium trial — {0} day left',
    KApp.famPlanRowTrialMany: 'Premium trial — {0} days left',
    KApp.famPlanRowPremiumUntil: 'Premium until {0}',
    KApp.famPlanRowPremium: 'Premium',
    KApp.famAdminRow: 'Administrator mode',
    KApp.famAdminRowOn: 'On',
    KApp.famAdminRowOff: 'Off',
    KApp.famDelReqUnavailable:
        'There is no deletion request to open here. Only an administrator with other caregivers in the family can open one — and an open request shows on the Família screen.',
    // ── U-12 ──
    KApp.appearanceLabel: 'Appearance',
    KApp.appearanceHint:
        'Kept on this device only. "System" follows the theme your device '
            'already uses.',
    KApp.appearanceAriaLabel: 'Choose theme',
    KApp.appearanceLight: 'Light',
    KApp.appearanceDark: 'Dark',
    KApp.appearanceSystem: 'System',
    // ── F-52 ──
    KApp.noticeAction: 'Send a notice',
    KApp.noticeTitle: 'Notice about today',
    KApp.noticeSubtitle:
        'For today only. A notice on its own does not change who has the '
            'child.',
    KApp.noticeReasonLabel: 'What happened',
    KApp.noticeReasonDelay: 'I am running late',
    KApp.noticeReasonMedical: 'Medical emergency',
    KApp.noticeReasonTraffic: 'Traffic',
    KApp.noticeReasonOther: 'Something else',
    KApp.noticeEtaLabel: 'Estimate',
    KApp.noticeEtaMinutes: '{0} min',
    KApp.noticeEtaNone: 'No estimate',
    KApp.noticeRequestLabel: 'What you need',
    KApp.noticeRequestInfo: 'Just letting you know',
    KApp.noticeRequestPickup: 'Can someone collect the child?',
    KApp.noticeRequestKeep: 'Can someone keep the child today?',
    KApp.noticeConsequenceInfo:
        'Nobody has to answer, and the calendar does not change.',
    KApp.noticeConsequencePickup:
        'Whoever can collect answers. Today stays yours on the calendar.',
    KApp.noticeConsequenceKeep:
        'If someone accepts, they keep the child for the rest of today and '
            'the calendar moves to them right away. You do not need to '
            'confirm again.',
    KApp.noticeConsequenceKeepClearsEta:
        'If someone accepts, they keep the child for the rest of today and '
            'the calendar moves to them right away. You do not need to '
            'confirm again. The delay estimate comes off the notice.',
    KApp.noticeConsequenceKeepNotMyDay:
        'Only the carer whose day it is can offer it. Today belongs to '
            'someone else.',
    KApp.noticeNoteLabel: 'Detail (optional)',
    KApp.noticeNoteHint: 'Where you are, what helps whoever answers',
    KApp.noticeSend: 'Send notice',
    KApp.noticeCapHint: 'You can send up to {0} notices a day.',
    KApp.noticeCapReached:
        'You have already sent {0} notices today. The limit resets tomorrow.',
    KApp.noticeSent: 'Notice sent.',
    KApp.noticeErrSend: 'The notice could not be sent.',
    KApp.noticeCancel: 'Cancel notice',
    KApp.noticeCancelConfirm:
        'Cancel this notice? Whoever received it will be told it is no '
            'longer needed. It still counts towards your daily limit.',
    KApp.noticeCancelKeep: 'Keep it',
    KApp.noticeCancelled: 'Notice cancelled.',
    KApp.noticeErrCancel: 'The notice could not be cancelled.',
    KApp.noticeAnswerTitle: 'Answer the notice',
    KApp.noticeAnswerHelping: 'I can help now',
    KApp.noticeAnswerKeeping: 'I will keep the child today',
    KApp.noticeAnswerHelpingWhat:
        'Whoever sent the notice is told you are helping. The calendar does '
            'not change: today stays with whoever already has it.',
    KApp.noticeAnswerKeepingWhat:
        'An already-approved swap moves today to you, now — it is what '
            'whoever sent the notice asked for. It stays in the history, with '
            'the date and who did it, and can be reverted like any other swap.',
    KApp.noticeAnswerNoteLabel: 'Detail (optional)',
    KApp.noticeAnswerNoteHint: 'Where you will be, what time you arrive',
    KApp.noticeAnswerSend: 'Send answer',
    KApp.noticeAnsweredHelping: 'Answer sent.',
    KApp.noticeAnsweredKeeping: 'Today has moved to you.',
    KApp.noticeErrAnswer: 'The notice could not be answered.',
    KApp.adminOfferEditPastDay:
        'Correcting a day that has passed needs administrator mode. The '
            'correction is recorded as made by the administrator, in the '
            'history and in the report.',
    KApp.adminOfferClearDay:
        'Clearing a day that is already planned needs administrator mode.',
    KApp.adminOfferChangePlanned:
        'Changing who is planned on a day already assigned needs '
            'administrator mode.',
    KApp.adminOfferBulkClear:
        'Clearing planned days needs administrator mode.',
    KApp.adminOfferBulkOverwrite:
        'Applying this edit to days that have passed, and to who is planned '
            'on days already assigned, needs administrator mode.',
    KApp.adminOfferWizardReplace:
        'Replacing the days already planned needs administrator mode.',
    KApp.adminOfferClearMonth:
        'Clearing the month needs administrator mode.',
    KApp.adminOfferHow:
        'Turn it on now? While it is on, a strip at the top of the screen '
            'says so, with the Exit button.',
    KApp.adminOfferCorrectPlan: 'Correct the plan',
    KApp.adminOfferBulkBanner:
        'Without administrator mode, this edit skips the days that have '
            'passed and keeps who is planned on days already assigned.',
    KApp.dayAccountErrEmpty: 'Write what happened.',
    KApp.dayAccountErrTooLong: 'A day account is limited to {0} characters.',
    KApp.dayAccountByline: 'Recorded by {0} on {1} at {2}',
    KApp.dayAccountCorrected: 'Corrected on {0} at {1}',
    KApp.dayAccountSection:
        'Day accounts',
    KApp.dayAccountAction:
        'Report what happened',
    KApp.dayAccountFieldLabel:
        'What happened',
    KApp.dayAccountFieldHint:
        'Who picked up, at what time, where they left',
    KApp.dayAccountAppendOnly:
        'A day account cannot be edited or deleted once recorded. To correct it, record a correction: the earlier text stays on the record, marked as corrected.',
    KApp.dayAccountSave:
        'Record account',
    KApp.dayAccountCorrect:
        'Correct',
    KApp.dayAccountCorrecting:
        'Correction of the account recorded on {0}',
    KApp.dayAccountOutOfWindow:
        'Day accounts can be recorded up to {0} days after the day.',
    KApp.dayAccountCapLeftOne:
        'You can still record 1 day account today.',
    KApp.dayAccountCapLeftMany:
        'You can still record {0} day accounts today.',
    KApp.dayAccountCapReached:
        'You have already recorded {0} day accounts today. The limit resets tomorrow.',
    KApp.dayAccountSaved:
        'Day account recorded.',
    KApp.dayAccountErrSave:
        'The day account could not be recorded.',
    KApp.dayAccountReplyAction: 'Reply',
    KApp.dayAccountReplyFieldLabel: 'Your reply',
    KApp.dayAccountReplyFieldHint: 'What was different, and when',
    KApp.dayAccountReplyAppendOnly: 'A reply cannot be edited or deleted once recorded. To correct it, record a correction: the earlier text stays on the record, marked as corrected.',
    KApp.dayAccountReplySave: 'Record reply',
    KApp.dayAccountReplyCorrecting: 'Correction of the reply recorded on {0}',
    KApp.dayAccountReplyByline: 'Reply by {0} on {1} at {2}',
    KApp.dayAccountReplySaved: 'Reply recorded.',
    KApp.dayAccountReplyErrSave: 'The reply could not be recorded.',
    KApp.dayAccountReplyErrEmpty: 'Write your reply.',
    KApp.dayAccountReplyErrTooLong: 'A reply is limited to {0} characters.',
    KApp.dayAccountReplyAuditNew: '{0} replied to a day account',
    KApp.dayAccountReplyAuditCorrection: '{0} corrected a reply to a day account',
    KApp.pdfDayAccountReplyLine: 'Reply by {0}, recorded on {1}:',
    KApp.pdfDayAccountReplyCorrectionLine: 'Correction of the reply by {0}, recorded on {1}:',
    KApp.historySearchLabel: 'Search the History',
    KApp.historySearchHint: 'One or more words, accents optional',
    KApp.historySearchAction: 'Search',
    KApp.historySearchClear: 'Clear the search',
    KApp.historySearchEmpty: 'Nothing found for "{0}".',
    KApp.historySearchCountOne: '1 result. Tap to open the day in the calendar.',
    KApp.historySearchCountMany: '{0} results. Tap one to open the day in the calendar.',
    KApp.historySearchError: 'The search could not run now. Try again.',
    KApp.historySearchKindSwapMessage: 'Message from whoever asked for the swap',
    KApp.historySearchKindSwapNote: 'Note from whoever approved the swap',
    KApp.historySearchByline: '{0} · written on {1}',
    KApp.dayAccountSearchKind: 'Day account',
    KApp.dayAccountSearchKindReply: 'Reply to a day account',
    KApp.noticeSearchKind: 'Notice',
    KApp.agendaSearchKind: 'Agenda',
    KApp.dayAccountErrLoad:
        'The day accounts of this day could not be loaded.',
    KApp.dayAccountAuditNew:
        '{0} recorded a day account',
    KApp.dayAccountAuditCorrection:
        '{0} corrected a day account',
    KApp.pdfDayAccountsSection:
        '4. Day accounts',
    KApp.pdfDayAccountsLead:
        'Accounts recorded by the caregivers after the day they are about. A day account does not change the plan. A correction is a new account, and the corrected text stays in this document.',
    KApp.pdfDayAccountsEmpty:
        'No day accounts in the period.',
    KApp.pdfDayAccountLine:
        'About {0} — recorded by {1} on {2}.',
    KApp.pdfDayAccountCorrectionLine:
        'About {0} — correction recorded by {1} on {2}.',
    // ── F-55 the child entity ──
    KApp.famChildRow: 'Children',
    KApp.famChildRowEmpty: 'No child added yet',
    KApp.childAnd: 'and',
    KApp.childTitle: 'Children',
    KApp.childLead: 'First name only, for each child. The report, the day agenda and the expenses use these names.',
    KApp.childEmpty: 'No child added yet.',
    KApp.childAdminOnly: 'Only a family administrator adds or changes the children.',
    KApp.childNameLabel: 'First name',
    KApp.childAdd: 'Add the child',
    KApp.editorNoSwap: 'No swap',
    KApp.agendaCellAria: 'agenda: {0}',
    KApp.agendaCellAriaMore: 'agenda: {0} and {1} more',
    KApp.childRename: 'Change the name',
    KApp.childRemove: 'Remove',
    KApp.childRemoveConfirm: 'Remove {0} from the family? {0}\'s agenda goes with it.',
    KApp.childAdded: 'Child added.',
    KApp.childRenamed: 'Name updated.',
    KApp.childRemoved: 'Child removed.',
    KApp.childErrLoad: 'The children could not be loaded.',
    KApp.childAddAnother: 'Add another child',
    KApp.childFreeCapOne: 'On the free plan, the family adds up to {0} child. To add more, activate Premium.',
    KApp.childFreeCapMany: 'On the free plan, the family adds up to {0} children. To add more, activate Premium.',
    KApp.childMaxCap: 'The family already has {0} children, the limit.',
    KApp.childPlanTitle: 'Custody plan',
    KApp.childPlanSingle: 'The plan is the same for every child.',
    KApp.childPlanPerChild: 'Each child has their own plan.',
    KApp.childPlanNeedsTwo: 'With two children or more, each one can have their own plan.',
    KApp.childPlanToPerChild: 'Give each child their own plan',
    KApp.childPlanToPerChildConfirm: 'From today on, each child gets their own plan, starting as a copy of the current one. Days already past do not change.',
    KApp.childPlanToSingle: 'Go back to one plan for all',
    KApp.childPlanToSingleLead: 'From today on, the chosen child\'s plan becomes everyone\'s. The other children\'s plans from today on are deleted; days already past do not change.',
    KApp.childPlanUseChild: 'Use {0}\'s plan',
    KApp.childPlanSwitched: 'Custody plan updated.',
    KApp.calLaneAll: 'All children',
    KApp.calLaneAllShort: 'All',
    KApp.calPlanEndAction: 'Plan',
    KApp.calPlanHoleMany: '{0} days with nobody between {1} and {2}',
    KApp.calPlanHoleOne: 'Nobody on {0}',
    KApp.calPlanHoleChild: '{0}: {1}',
    KApp.calPlanHoleDismiss: 'Remind me later',
    KApp.handoffReminderTitle:
        'Handover reminder',
    KApp.handoffReminderIntro:
        'One notification before the child changes homes. Choose when it arrives.',
    KApp.handoffReminderOff:
        'Off',
    KApp.handoffReminderEve:
        'The evening before, at {0}',
    KApp.handoffReminderMorning:
        'On the day, at {0}',
    KApp.handoffReminderHoursOne:
        '{0} hour before',
    KApp.handoffReminderHoursMany:
        '{0} hours before',
    KApp.handoffReminderNoTime:
        'On a day with no handover time, an hourly reminder arrives at {0}. If the handover is very early, it arrives the evening before.',
    KApp.handoffReminderTurnOn:
        'Turn on',
    KApp.handoffReminderLater:
        'Not now',
    KApp.handoffReminderOnDone:
        'Handover reminder is on.',
    KApp.handoffReminderOffDone:
        'Handover reminder is off.',
    KApp.handoffReminderStrip:
        'Want a reminder before the handover?',
    KApp.handoffReminderStripAction:
        'Choose',
    KApp.profNotificationsTitle:
        'Notifications',
    KApp.profNotificationsHint:
        'Applies to your account and reaches the devices where you turned notifications on.',
    KApp.pushPrefsTitle:
        'What rings your phone',
    KApp.pushPrefsIntro:
        'Applies to all your devices. What does not ring stays in your notification list.',
    KApp.pushPrefsSwaps:
        'Swaps and calendar changes',
    KApp.pushPrefsSwapsOn:
        'Requests, answers and deadlines.',
    KApp.pushPrefsSwapsOff:
        'The request stays in the app. With no answer, it is approved on its own.',
    KApp.pushPrefsFamily:
        'Plan and family',
    KApp.pushPrefsFamilyDetail:
        'End of the plan, invitations and members. A request to delete the family rings even with this off.',
    KApp.pushPrefsQuiet:
        'Quiet hours',
    KApp.pushPrefsQuietDetail:
        'Only what is about today or tomorrow and waits for you rings, like a swap request. The rest arrives when the quiet hours end.',
    KApp.pushPrefsQuietFrom:
        'Start',
    KApp.pushPrefsQuietTo:
        'End',
    KApp.pushPrefsQuietSame:
        'Choose a different start and end.',
    KApp.pushPrefsQuietOn:
        'Quiet from {0} to {1}',
    KApp.pushPrefsQuietOff:
        'No quiet hours',
    KApp.pushPrefsErrLoad:
        'We could not open your preferences right now. Try again.',
    KApp.calLanePickFirst: 'Choose a child above to edit.',
    KApp.calLaneEditDay: 'Edit {0}\'s day',
    KApp.calLanePending: 'A swap request is pending on this day.',
    KApp.calLaneWith: '{0} with {1}',
    KApp.editorAlsoFor: 'Also for',
    KApp.frozenApproveAll: 'Approve the {0} requests for this day',
    KApp.quickSwapAlreadyOne: ' · {0} day already had an open request',
    KApp.quickSwapAlreadyMany: ' · {0} days already had an open request',
    // ── F-55 the day agenda ──
    KApp.agendaSection: 'Agenda',
    KApp.agendaKindSchool: 'School',
    KApp.agendaKindHealth: 'Health',
    KApp.agendaKindMedicine: 'Medicine',
    KApp.agendaKindActivity: 'Activity',
    KApp.agendaKindFree: 'Free time',
    KApp.agendaKindNote: 'Note',
    KApp.agendaPushCategory:
        'Child\'s agenda',
    KApp.agendaPushCategoryDetail:
        'New items and reminders.',
    KApp.agendaKindOther: 'Other',
    KApp.agendaAdd: 'Add to the agenda',
    KApp.agendaEmpty: 'Nothing on this day\'s agenda.',
    KApp.agendaNewTitle: 'New on the agenda',
    KApp.agendaEditTitle: 'Edit on the agenda',
    KApp.agendaKindLabel: 'Type',
    KApp.agendaChildLabel: 'Child',
    KApp.agendaStartLabel: 'Start',
    KApp.agendaEndLabel: 'End',
    KApp.agendaNoTime: 'No time',
    KApp.agendaClearTime: 'Remove the time',
    KApp.agendaBodyLabel: 'Text (optional)',
    KApp.agendaNoteBodyLabel: 'Note text',
    KApp.agendaDelete: 'Delete from the agenda',
    KApp.agendaDeleteConfirm: 'Delete this item from the agenda? The History keeps who deleted it.',
    KApp.agendaSaved: 'Agenda updated.',
    KApp.agendaDeleted: 'Item deleted from the agenda.',
    KApp.agendaErrLoad: 'This day\'s agenda could not be loaded.',
    KApp.agendaFreeNotesOne: 'On the free plan, the agenda has {0} note per day. School, health, medicine and activities are Premium.',
    KApp.agendaFreeNotesMany: 'On the free plan, the agenda has {0} notes per day. School, health, medicine and activities are Premium.',
    KApp.agendaReadOnlyPast: 'A past day is read-only on the agenda.',
    KApp.agendaReadOnlyPremium: 'This item belongs to the Premium agenda and is read-only on the free plan. Its reminder still goes out, and the item can be deleted.',
    KApp.agendaTakeAwayOpen: 'Reminder or delete',
    KApp.agendaTakeAwayTitle: 'Premium agenda item',
    KApp.agendaTakeAwayLead: 'On the free plan this item cannot be changed, but it can be taken away: turn off its reminder, delete it or stop the routine.',
    KApp.agendaReminderOff: 'Turn off the reminder',
    KApp.agendaReminderOffDone: 'Reminder turned off.',
    KApp.agendaFreePlanLine: 'Agenda: Premium items become read-only and can be deleted. Reminders already set still go out, and can be turned off.',
    KApp.agendaNoChildAdmin: 'Add the child under Family to use the full agenda.',
    KApp.agendaNoChildMember: 'For the full agenda, the administrator adds the child under Family.',
    KApp.agendaBy: 'by {0}',
    KApp.agendaFromObservation: 'from the old day\'s observation',
    KApp.agendaAuditAdded: '{0} added to the agenda',
    KApp.agendaAuditDeleted: '{0} deleted from the agenda',
    KApp.agendaPdfSection: '5. The child\'s agenda',
    KApp.agendaPdfLead: 'What the family recorded on the agenda for the days of the period. The agenda does not change the plan: it never changes who has the child on any day.',
    KApp.agendaPdfEmpty: 'No agenda items in the period.',
    KApp.viewerBadge: 'Viewer',
    KApp.viewerSection: 'Viewers',
    KApp.viewerInviteButton: 'Invite viewer',
    KApp.viewerReadOnly: 'You are a viewer: you follow the family\'s plan without changing anything.',
    KApp.welcomeTitle: 'Welcome to the {0} family',
    KApp.welcomeLead: '{0} invited you. From now on, everyone in the family sees the same calendar.',
    KApp.welcomeSees: 'What you see: whose day each day is, the swap requests and the History, with everything that was done and by whom.',
    KApp.welcomeSeen: 'What the others see: your name and your colour on the calendar, and what you do in the app — asking for or answering a swap, changing a day.',
    KApp.welcomeRecord: 'What is already in the History was done before you joined, and each line says who did it. From now on, what you do goes into it too.',
    KApp.welcomeAction: 'See the calendar',
    KApp.viewerWelcomeSees: 'You follow the plan as a viewer: you see the calendar, the agenda and the reports, and you get the informative notifications.',
    KApp.viewerWelcomeLimits: 'You change nothing, take no part in swaps and do not see the swap messages.',
    KApp.viewerWelcomeSeen: 'The others see your name in the family list, as someone who follows the plan.',
    KApp.invitePreviewHello: 'Hi, {0}.',
    KApp.invitePreviewHelloAnon: 'Hi.',
    KApp.invitePreviewLeadChild: '{0} prepared {1}\'s calendar and invited you to follow it together.',
    KApp.invitePreviewLeadFamily: '{0} prepared the family calendar and invited you to follow it together.',
    KApp.invitePreviewRole: 'You join as {0} in the family {1}.',
    KApp.invitePreviewCalendarTitle: 'The next days',
    KApp.invitePreviewStripChild: 'Who {0} stays with',
    KApp.invitePreviewYourDays: '{0}\'s days are yours.',
    KApp.invitePreviewChangeTitle: 'What changes for you',
    KApp.invitePreviewChangeSees: 'You see whose day each day is, without having to ask.',
    KApp.invitePreviewChangeSwap: 'A swap is asked and answered in the app, and both people see the same record.',
    KApp.invitePreviewChangeRecord: 'The History shows who did what, the same for everyone.',
    KApp.invitePreviewSeenTitle: 'What the other person sees about you',
    KApp.invitePreviewSeen: 'Your name and your colour in the calendar, and what you do in the app — asking for or answering a swap, changing a day.',
    KApp.invitePreviewFree: 'You pay nothing to join.',
    KApp.invitePreviewLearnMore: 'About Entrelares',
    KApp.invitePreviewAccept: 'Accept and join',
    KApp.invitePreviewLater: 'Not now',
    KApp.invitePreviewLaterTitle: 'That is fine',
    KApp.invitePreviewLaterBody: 'The invitation stays valid until {0}. Whenever you want, just open this same link.',
    KApp.invitePreviewLaterBack: 'See the invitation again',
    KApp.invitePreviewDecline: 'I do not want to take part',
    KApp.invitePreviewDeclineAskTitle: 'Would you rather not take part?',
    KApp.invitePreviewDeclineAskBody: 'The invitation closes and {0} will know you would rather not join, with no details. No other e-mail about this invitation reaches you.',
    KApp.invitePreviewDeclineBack: 'Back to the invitation',
    KApp.invitePreviewDeclineError: 'That did not go through. Check the connection and try again.',
    KApp.invitePreviewDeclinedBody: 'Done: {0} will know, with no details. If you ever change your mind, just ask for a new invitation.',
    KApp.invitePreviewDeclinedAgainTitle: 'You chose not to join',
    KApp.invitePreviewDeclinedAgainBody: 'This invitation was closed at your request. If you change your mind, ask {0} for a new invitation.',
    KApp.invitePreviewDeclineSomeone: 'whoever invited you',
    KApp.famInviteChildName: 'Child\'s first name (optional)',
    KApp.famInviteChildHint: 'e.g. Lia',
    KApp.famInviteChildHelp: 'The child is added to the family, and the invitation says whose calendar it is — "Lia\'s calendar". You can leave it blank.',
    KApp.invitePreviewExample: 'Example',
    KApp.invitePreviewSwapExample: '{0} asks to swap a day with you',
    KApp.invitePreviewHistoryExample: '{0} changed a day',
    KApp.invitePreviewHistoryWhen: 'today',
    KApp.invitePreviewSeenExample: 'Your name and your colour in the calendar',
    KApp.viewerInviteLead: 'A viewer sees the calendar, the agenda and the reports, and gets the informative notifications in the app and on the phone. They change nothing, take no part in swaps, do not see the swap messages and get no e-mail.',
    KApp.viewerInviteNeedsEmail: 'To invite a viewer, enter their e-mail.',
    KApp.viewerFreeCapOne: 'On the free plan, the family includes {0} viewer. To invite more, activate Premium.',
    KApp.viewerFreeCapMany: 'On the free plan, the family includes {0} viewers. To invite more, activate Premium.',
    KApp.viewerMaxCap: 'The family already has {0} viewers, the limit.',
    KApp.viewerInviteSent: 'Viewer invitation sent.',
    KApp.viewerPromote: 'Promote to caregiver',
    KApp.viewerPromoteConfirm: 'Promote {0} to caregiver? {0} will be able to hold days, request and approve swaps, and gets a colour. A caregiver never goes back to being a viewer.',
    KApp.viewerPromoted: '{0} is now a caregiver.',
    KApp.viewerRemove: 'Remove viewer',
    KApp.viewerRemoveConfirm: 'Remove {0}? {0}\'s account is deleted right away, with everything that was theirs.',
    KApp.viewerRemoved: '{0} was removed from the family.',
    KApp.viewerLeaveBody: 'As a viewer, leaving deletes you right away: your account and your data. Nothing in the family history depends on you.',
    KApp.viewerLeaveButton: 'Leave and delete my account',
    KApp.viewerInvitedBody: '{0} invited you to follow the {1} family\'s calendar as a viewer: you see the plan, the agenda and the informative notifications, without changing anything.',
    KApp.attestPageTitle: 'Check a report',
    KApp.attestValid: 'This report was issued by Entrelares and is valid.',
    KApp.attestPending: 'This report was started, but the PDF was never finished: there is no fingerprint to check.',
    KApp.attestRevoked: 'This report was revoked by the family on {0}. It no longer counts as a check.',
    KApp.attestExpired: 'This report expired on {0}. A check is valid for a limited time; after it, the summary is deleted.',
    KApp.attestUnknown: 'We could not find this report. Check that the address is complete.',
    KApp.attestError: 'Could not check right now. Try again in a moment.',
    KApp.attestIssuedAt: 'Issued on',
    KApp.attestPeriod: 'Period',
    KApp.attestValidUntil: 'Can be checked until',
    KApp.attestFingerprint: 'PDF fingerprint (SHA-256)',
    KApp.attestSummary: 'What Entrelares recorded in the period',
    KApp.attestDaysPlanned: 'Planned days: {0}',
    KApp.attestDaysBy: '{0}: {1} day(s)',
    KApp.attestDaysSwapped: 'Days changed by a swap: {0}',
    KApp.attestSwaps: 'Swap requests: {0}',
    KApp.attestDayAccounts: 'Day accounts: {0}',
    KApp.attestInitialsNote: 'Caregivers appear by initials: this page is public and shows no names.',
    KApp.attestCompare: 'Check a PDF',
    KApp.attestCompareHint: 'Choose the file (or drop it on this page). It is read on your device only: nothing is sent.',
    KApp.attestMatch: 'Match: this PDF is the document that was issued.',
    KApp.attestMismatch: 'No match: this PDF is not the document that was issued, or it was altered.',
    KApp.attestNoPicker: 'To check the file, open this page in a computer\'s browser, or compare the fingerprint above with the file\'s.',
    KApp.attestSection: 'Verifiable reports issued',
    KApp.attestSectionLead: 'Each PDF comes with a QR that opens the check page. The admin can revoke a report that should no longer count.',
    KApp.attestRowState: '{0} · {1}',
    KApp.attestStateValid: 'Valid',
    KApp.attestStatePending: 'Not finished',
    KApp.attestStateRevoked: 'Revoked',
    KApp.attestStateExpired: 'Expired',
    KApp.attestRevoke: 'Revoke',
    KApp.attestRevokeConfirm: 'Revoke the report for {0}? Whoever checks the QR will see it was revoked.',
    KApp.attestRevoked2: 'Report revoked.',
    KApp.attestHashFailed: 'The PDF was generated, but its fingerprint was not recorded: the check page will say "not finished". Generate again for a checkable PDF.',
    KApp.agendaNotifyLabel: 'Notify',
    KApp.agendaNotifyNone: 'Nobody',
    KApp.agendaNotifySelf: 'Only me',
    KApp.agendaNotifyResponsible: 'The day\'s caregiver',
    KApp.agendaNotifyFamily: 'Whole family',
    KApp.agendaNotifyPush: 'On the phone',
    KApp.agendaNotifyInApp: 'In the app',
    KApp.agendaNotifyLead: 'When a new item is saved, whoever you chose gets a notification (you do not get your own). The reminder goes to everyone chosen. Never by e-mail.',
    KApp.agendaRemindLabel: 'Reminder',
    KApp.agendaRemindNone: 'No reminder',
    KApp.agendaRemindAtStart: 'At the time',
    KApp.agendaRemindBefore: '{0} min before',
    KApp.agendaRemindHoursBefore: '{0} h before',
    KApp.agendaRemindDayBefore: '1 day before',
    KApp.agendaRemindEve: 'The day before, 19h',
    KApp.agendaRemindNeedsStart: 'To get a reminder, set a start time.',
    KApp.agendaRepeat: 'Repeat every week',
    KApp.agendaRepeatLead: 'From {0} to the calendar\'s last planned day, on the days marked.',
    KApp.agendaRepeatDays: 'Weekdays',
    KApp.agendaRoutineApplied: 'Routine applied: {0} day(s), until {1}.',
    KApp.agendaRoutinePart: 'Part of a routine ({0}).',
    KApp.agendaRoutineEdit: 'Edit the routine',
    KApp.agendaRoutineEditTitle: 'Agenda routine',
    KApp.agendaRoutineEditLead: 'The change applies from {0} on; earlier days stay as they are. An item changed by hand has already left the routine.',
    KApp.agendaRoutineStop: 'Stop the routine',
    KApp.agendaRoutineStopConfirm: 'Stop the routine? Its items from {0} on leave the agenda.',
    KApp.agendaRoutineStopped: 'Routine stopped: {0} item(s) left the agenda.',
    KApp.agendaAuditRoutineAdded: '{0} applied a routine to the agenda',
    KApp.agendaAuditRoutineDeleted: '{0} removed a routine from the agenda',
    KApp.expenseNav: 'Expenses',
    KApp.expenseLead: 'What was spent on the child, who paid and how it is split. The balance says who pays how much to whom, with the fewest payments.',
    KApp.expenseErrLoad: 'Could not load the expenses.',
    KApp.expenseOff: 'Expenses are not available yet.',
    KApp.expenseViewer: 'Viewers do not see the family\'s expenses.',
    KApp.expensePremium: 'Adding expenses is a Premium feature. Without Premium, the expenses already added are read-only, and what is still open can still be settled: a payment up to the balance, the receiver\'s confirmation or a cancellation.',
    KApp.expenseAdd: 'Add expense',
    KApp.expenseEdit: 'Edit expense',
    KApp.expenseEmpty: 'No expenses yet.',
    KApp.expenseEmptyBody: 'Add what was spent on the child — school, health, clothes — and choose how to split it.',
    KApp.expenseGroupFamily: 'Family',
    KApp.expenseGroupLabel: 'Expense group',
    KApp.expenseBalanceEven: 'All settled: nobody owes anything.',
    KApp.expensePays: '{0} pays {1} to {2}',
    KApp.expenseSettle: 'Record a payment',
    KApp.expenseSettleTitle: 'Settle up',
    KApp.expenseSettleLead: 'Record a payment you made. It counts in the balance only once the person who received it confirms.',
    KApp.expenseSettleTo: 'Paid to',
    KApp.expenseAmount: 'Amount (R\$)',
    KApp.expenseSettleSent: 'Payment recorded. It waits for the receiver to confirm.',
    KApp.expensePending: 'Payments awaiting confirmation',
    KApp.expensePendingToMe: '{0} says they paid you {1}.',
    KApp.expensePendingFromMe: 'You recorded {0} paid to {1}. Waiting for confirmation.',
    KApp.expensePendingOthers: '{0} recorded {1} paid to {2}.',
    KApp.expenseConfirm: 'I received it',
    KApp.expenseReject: 'I did not receive it',
    KApp.expenseTakeBack: 'Take it back',
    KApp.expenseConfirmed: 'Payment confirmed.',
    KApp.expenseRejected: 'Payment marked as not received.',
    KApp.expenseTakenBack: 'Record taken back.',
    KApp.expenseMyBalance: 'Your balance',
    KApp.expenseHeadOwe: 'You owe {0}',
    KApp.expenseHeadGets: 'You are owed {0}',
    KApp.expenseRowYouOwe: 'you owe {0}',
    KApp.expenseRowOwesYou: 'owes you {0}',
    KApp.expenseOthers: 'Between the others',
    KApp.expensePay: 'Pay',
    KApp.expenseRemind: 'Remind',
    KApp.expenseReminded: 'Reminder sent.',
    KApp.expenseSettleOver: 'The amount is more than you owe {0} ({1}).',
    KApp.expenseMovements: 'Activity',
    KApp.expenseFilterAll: 'All',
    KApp.expenseFilterExpenses: 'Expenses',
    KApp.expenseFilterPayments: 'Payments',
    KApp.expensePaymentRow: 'Payment: {0} → {1}',
    KApp.expenseYouLent: "you're owed {0}",
    KApp.errFamilyLoad: 'Could not load the family.',
    KApp.adminModeOnlyAdmins: 'Only the family\'s admins use admin mode.',
    KApp.famReferralCopy: 'Copy link',
    KApp.chatPreviewShow: 'Show the text in notifications',
    KApp.chatPreviewHide: 'Hide the text in notifications',
    KApp.chatPreviewShown: 'Chat notifications show the text on this profile.',
    KApp.chatPreviewHidden: 'Chat notifications show only who wrote.',
    KApp.chatPushCategory:
        'Chat',
    KApp.chatPushCategoryDetail:
        'When someone writes.',
    KApp.familyTimeSuffix: '(Brasília time)',
    KApp.adminConfirmGrantTitle: 'Make {0} an admin?',
    KApp.adminConfirmRevokeTitle: "Remove {0}'s admin permission?",
    KApp.adminConfirmGrantIntro: 'As an admin, {0} will be able to:',
    KApp.adminConfirmRevokeIntro: '{0} will no longer be able to:',
    KApp.adminPowerInvite: 'invite people to the family',
    KApp.adminPowerAdmins: 'grant and remove the admin permission of other people',
    KApp.adminPowerPastDays: 'change days that have passed, through admin mode',
    KApp.adminPowerFamily: 'rename the family and ask for its deletion',
    KApp.adminConfirmGrantWarning: 'That includes removing yours.',
    KApp.adminConfirmNotice: '{0} gets a notification in the app.',
    KApp.adminConfirmContinue: 'Continue',
    KApp.errNotificationsLoad: 'Could not load the notifications.',
    KApp.expenseYourShare: 'your share {0}',
    KApp.expenseNotYours: 'does not involve you',
    KApp.expenseYouPaid: 'you paid',
    KApp.expenseYouReceived: 'you received',
    KApp.expenseRow: '{0} · {1} · paid by {2}',
    KApp.expenseDesc: 'Description',
    KApp.expenseCategory: 'Category',
    KApp.expenseDate: 'Date',
    KApp.expensePaidBy: 'Paid by',
    KApp.expenseSplit: 'How to split',
    KApp.expenseSplitEqual: 'Equal',
    KApp.expenseSplitExact: 'Amount',
    KApp.expenseSplitPercent: '%',
    KApp.expenseSplitShares: 'Shares',
    KApp.expenseParticipants: 'Split between',
    KApp.expenseValueExact: '{0}\'s amount',
    KApp.expenseValuePercent: '{0}\'s %',
    KApp.expenseValueShares: '{0}\'s shares',
    KApp.expenseShareOf: 'Share: {0}',
    KApp.expenseErrNoParts: 'Choose who shares the expense.',
    KApp.expenseErrExact: 'The split adds up to {0}, and the expense is {1}.',
    KApp.expenseErrPercent: 'The percentages must add up to 100%.',
    KApp.expenseErrZero: 'The split needs at least one part greater than zero.',
    KApp.expenseErrAmount: 'Enter the amount.',
    KApp.expenseErrMax: 'The amount is over the {0} limit.',
    KApp.expenseErrDesc: 'Describe the expense.',
    KApp.expenseErrDescLong: 'An expense description is limited to {0} characters.',
    KApp.expenseSaved: 'Expense saved.',
    KApp.expenseDelete: 'Delete expense',
    KApp.expenseDeleteConfirm: 'Delete "{0}"? It leaves the balance, and the changes keep who deleted it and when.',
    KApp.expenseDeleted: 'Expense deleted.',
    KApp.expenseDetailSplit: 'Split',
    KApp.expenseChanges: 'Changes',
    KApp.expenseChangeCreated: '{0} added it on {1}',
    KApp.expenseChangeUpdated: '{0} changed it on {1}',
    KApp.expenseChangeDeleted: '{0} deleted it on {1}',
    KApp.expenseOpen: 'Open Expenses',
    KApp.notifChatUnreadOne: '1 new message in the Chat',
    KApp.notifChatUnreadMany: '{0} new messages in the Chat',
    KApp.notifOpenChat: 'Open the Chat',
    KApp.notifAgendaSeeDay: 'See the day',
    KApp.notifSeeMemberProfile: 'See the profile',
    KApp.notifSeeOwnProfile: 'See my profile',
    KApp.dayAccountNotifSee: 'See the account',
    KApp.expenseNavPending: '{0}, payments to confirm: {1}',
    KApp.expenseFormerMember: 'Former member',
    KApp.expensePdfSection: '{0}. Expenses',
    KApp.expensePdfLead: 'What the family added as the child\'s expenses in the period, who paid and each one\'s share. A payment between caregivers enters the balance only after the receiver confirmed it; the unconfirmed ones are listed apart.',
    KApp.expensePdfEmpty: 'No expenses in the period.',
    KApp.expensePdfTotals: '{0}: paid {1} · share {2}',
    KApp.expensePdfSettlements: 'Confirmed payments',
    KApp.expensePdfSettlement: '{0} — {1} paid {2} to {3}',
    KApp.expensePdfChanges: 'Changes and deletions',
    KApp.expensePdfChange: '{0} — {1}: {2}',
    KApp.expensePdfUpdated: 'changed "{0}": {1}',
    KApp.expensePdfDeleted: 'deleted "{0}" ({1})',
    KApp.swapOnDayFem: 'on {0}',
    KApp.swapOnDayMasc: 'on {0}',
    KApp.swapOfDayFem: 'of {0}',
    KApp.swapOfDayMasc: 'of {0}',
    KApp.swapAskKeep: '{0} asks you to keep the child {1}.',
    KApp.swapAskTake: '{0} asks to keep the child {1}, which is your day.',
    KApp.swapAskRevert: '{0} asks to undo the swap {1}.',
    KApp.swapRowMessage: 'Message from {0}: {1}',
    KApp.swapRowDetails: 'Details',
    KApp.cardRequestsSee: 'See',
    KApp.cardRequestsMoreOne: '+1 request',
    KApp.cardRequestsMore: '+{0} requests',
    KApp.cardRequestsMany: '{0} requests are waiting for your answer',
    KApp.cardRequestsAnswer: 'Answer',
    KApp.editorAskSwap: 'Ask someone else to take this day',
    KApp.editorSendRequest: 'Send request',
    KApp.editorClearDayConfirm: 'Clear this day? What was planned on it is deleted, and the History keeps the record.',
    KApp.calAskSwap: 'Ask to swap a day',
    KApp.calAskSwapPick: 'Which day?',
    KApp.previewEnter: 'See how it looks if approved',
    KApp.previewExit: 'Exit preview',
    KApp.previewTitle: 'Preview · {0}',
    KApp.previewExitAppliedOne: 'Exit preview (1 request applied)',
    KApp.previewExitAppliedMany: 'Exit preview ({0} requests applied)',
    KApp.previewTapHint: 'In the preview, only days with a request open.',
    KApp.previewFailed: 'The preview could not be built. Try again.',
    KApp.previewCellAria: 'Preview: would be with {0}, request pending',
    KApp.previewCellRemovedAria: 'Preview: the day would have no plan, request pending',
    KApp.previewSeeInCalendar: 'See it on the calendar',
    KApp.pendingSummaryTitle: 'Swap requests waiting for your answer',
    KApp.pendingSummaryHelloOne: 'Hi {0}. I opened a swap request on Entrelares:',
    KApp.pendingSummaryHelloMany: 'Hi {0}. I opened {1} swap requests on Entrelares:',
    KApp.pendingSummaryHelloOneAnon: 'Hi! I opened a swap request on Entrelares:',
    KApp.pendingSummaryHelloManyAnon: 'Hi! I opened {0} swap requests on Entrelares:',
    KApp.pendingSummaryLineKeep: '{0} — stays with {1}',
    KApp.pendingSummaryLineKeepChild: '{0} — {1} stays with {2}',
    KApp.pendingSummaryLineRevert: '{0} — goes back to {1}, as planned',
    KApp.pendingSummaryLineRevertChild: '{0} — {1} goes back to {2}, as planned',
    KApp.pendingSummaryLineCleared: '{0} — goes back to how it was before the swap',
    KApp.pendingSummaryLineClearedChild: '{0} — {1}: goes back to how it was before the swap',
    KApp.pendingSummaryLineHandoff: ', handoff at {0}',
    KApp.pendingSummaryMoreOne: 'and one more day',
    KApp.pendingSummaryMoreMany: 'and {0} more days',
    KApp.pendingSummaryDeadlineOne: 'With no answer, the app approves it automatically on {0}.',
    KApp.pendingSummaryDeadlineMany: 'With no answer, the app approves each one automatically; the first on {0}.',
    KApp.pendingSummaryLinkLead: 'To see and answer:',
    KApp.pendingSummarySend: 'Send summary',
    KApp.pendingSummarySendTo: 'Send a summary to {0}',
    KApp.pendingSummarySheetTitle: 'Summary for {0}',
    KApp.pendingSummarySheetIntro: 'The requests waiting for {0}\'s answer, with the link to answer them. Edit it if you like.',
    KApp.pendingSummaryLinkNote: 'The link to answer goes alone on the last line: {0}',
    KApp.pendingSummaryImageToggle: 'Attach a picture of the weeks',
    KApp.pendingSummaryImageTitle: 'How it looks if the requests are approved',
    KApp.pendingSummaryImageTitleOne: 'How it looks if the request is approved',
    KApp.pendingSummaryImagePending: 'awaiting approval',
    KApp.pendingSummaryImageMoreOne: 'And one more pending day after these weeks.',
    KApp.pendingSummaryImageMoreMany: 'And {0} more pending days after these weeks.',
    KApp.pendingSummaryImageAria: 'Picture of the weeks as they would be: {0}',
    KApp.pendingSummaryPickTitle: 'Send the summary to whom?',
    KApp.pendingSummaryPickOne: 'one request waiting',
    KApp.pendingSummaryPickMany: '{0} requests waiting',
    KApp.pendingSummaryTodayOne: 'One of your requests is waiting for {0}\'s answer.',
    KApp.pendingSummaryTodayMany: '{0} of your requests are waiting for {1}\'s answer.',
    KApp.pendingSummaryTodayManyPeople: '{0} of your requests are waiting for an answer.',
    KApp.pendingSummaryBarTooltip: 'Send summary · {0}',
    KApp.pendingSummaryFailed: 'The summary could not be built. Try again.',
    KApp.approveAllAction: 'Approve all {0} requests',
    KApp.approveAllTitle: 'Approve all {0} requests?',
    KApp.approveAllIntro: 'After approving, each day will be:',
    KApp.approveAllYou: 'you',
    KApp.approveAllNoteHint: 'The message goes once, with the approval of all of them.',
    KApp.approveAllDoneOne: 'Request approved.',
    KApp.approveAllDoneMany: '{0} requests approved.',
    KApp.approveAllSkippedOne: 'Another one had already been answered or cancelled.',
    KApp.approveAllSkippedMany: '{0} others had already been answered or cancelled.',
    KApp.approveAllNoneLeft: 'These requests had already been answered or cancelled.',
    KApp.cardPendingTodayLine: 'Today\'s request unanswered: {0}',
    KApp.cardPendingTodayBody: '{0} stays responsible until {1} answers.',
    KApp.cardPendingTodayYouStay: 'You stay responsible until {0} answers.',
    KApp.cardPendingTodayUntilYou: '{0} stays responsible until you answer.',
    KApp.cardPendingTodayYouUntilYou: 'You stay responsible until you answer the request.',
    KApp.cardPendingTodayCancel: 'Cancel request',
    KApp.noticeMineInfo: 'You said you {0}{1}.{2}',
    KApp.noticeMinePickup: 'You said you {0}{1} and need someone to collect the child.{2}',
    KApp.noticeMineKeep: 'You said you {0}{1} and need someone to keep the child today.{2}',
    KApp.noticeQuickAction: 'Send a notice',
    KApp.auditSwapAsked: 'asked for a swap for this day',
    KApp.pdfSwapAsked: 'Asked for a swap for',
    KApp.sumPlannedToDate: 'Planned to date',
    KApp.sumPlannedRemaining: 'Planned ahead',
    KApp.sumFutureAccepted: 'Future swaps already accepted: {0}',
    KApp.chatPdfNotRead: 'Not read before this report was issued',
    KApp.expensePdfChild: 'Child',
    KApp.pdfChangeFromTo: 'from {0} to {1}',
    KApp.pdfReadyAnnounce: 'Report generated.',
    KApp.pdfChildrenPick: 'Children in the header',
    KApp.attestRetry: 'Try again',
    KApp.wizPreset311: 'Alternating weekends (Fri–Sun)',
    KApp.wizPreset321611: 'Alternating weekends + Wednesday overnight',
    KApp.wizAnchoredStart: 'This pattern starts on a Friday: the start moved to {0}.',
    KApp.wizContinues: 'Continues the plan: the day before, the child was with {0}.',
    KApp.wizPhasedStart: 'The plan starts on {0}, already in step with this pattern, with no empty days.',
    KApp.errHandoffParty: 'Only who hands the child over or receives them on this day can change the handover time.',
    KApp.noticeHandoffPartyOnly: 'The time belongs to who hands the child over and who receives them.',
    KApp.noticeHandoffPartySend: 'To tell about a change of plans, send a {0}.',
    KApp.noticeHandoffPartySendLink: 'notice',
    KApp.noticeHandoffPartyChat: 'To agree on another time, use the {0}.',
    KApp.noticePushCategory:
        'Notices about today',
    KApp.noticePushCategoryDetail:
        'Delays and surprises today.',
    KApp.swapStoryAsked: 'Swap requested by {0} on {1}',
    KApp.swapStoryApproved: 'approved by {0} on {1}',
    KApp.swapStoryAuto: 'approved automatically on {0}',
    KApp.swapStorySeeHistory: 'See in the History',
    KApp.frozenViewDay: 'See the day',
    KApp.frozenAlreadyResolved: 'This request has already been settled.',
    KApp.errConflictReloaded: 'Another caregiver saved this day first. The day was reloaded: check it and save again.',
    KApp.expenseDiffLine: '{0}: from {1} to {2}',
    KApp.expenseDiffAmount: 'Amount',
    KApp.expenseDiffSplit: 'Split: {0}',
    KApp.expenseDiffShare: '{0} from {1} to {2}',
    KApp.expenseDiffNone: 'no field changed',
    KApp.expenseAnswerYesTitle: 'Confirm you received it',
    KApp.expenseAnswerNoTitle: 'Say you did not receive it',
    KApp.expenseAnswerYesAsk: 'Did you receive {0} from {1}? The payment enters the balance, and this answer cannot be undone.',
    KApp.expenseAnswerNoAsk: 'You did not receive {0} from {1}? The payment stays out of the balance, kept in the record, and this answer cannot be undone.',
    KApp.expenseAnswerNote: 'Comment (optional)',
    KApp.expenseAnswerNoteHint: 'E.g.: only part of it arrived',
    KApp.expenseReference: 'Reference (optional)',
    KApp.expenseReferenceHint: 'E.g.: the Pix transaction ID',
    KApp.expenseReferenceLine: 'Reference: {0}',
    KApp.expenseNoteLine: 'Comment from {0}: {1}',
    KApp.expenseBadgeRejected: 'Not confirmed',
    KApp.expenseBadgeCancelled: 'Taken back',
    KApp.expenseOutOfBalance: 'not in the balance',
    KApp.expensePdfUnconfirmed: 'Recorded payments not confirmed',
    KApp.expensePdfUnconfirmedLine: '{0} — {1} recorded {2} paid to {3}: {4}',
    KApp.expensePdfStatusPending: 'awaiting confirmation',
    KApp.expensePdfStatusRejected: '{0} said it was not received, on {1}',
    KApp.expensePdfStatusCancelled: 'taken back by who recorded it, on {0}',
    KApp.chatNav: 'Inbox',
    KApp.chatTabChat: 'Chat',
    KApp.chatTabNotifications: 'Notifications',
    KApp.chatTabCount: '{0} ({1})',
    KApp.chatNotice: 'What is written here is permanent: it cannot be edited or deleted, the whole family reads it, and it may go into the PDF or a court case.',
    KApp.chatEmpty: 'The family chat starts here.',
    KApp.chatHint: 'Write to the family',
    KApp.chatSend: 'Send',
    KApp.chatReply: 'Reply quoting',
    KApp.chatQuoting: 'Replying to {0}',
    KApp.chatCancelQuote: 'Remove the quote',
    KApp.chatCiteDay: 'Cite a day',
    KApp.chatCitedDay: 'Day cited: {0}',
    KApp.chatRemoveDay: 'Remove the cited day',
    KApp.chatReadBy: 'Read by {0}',
    KApp.chatNotRead: 'Not read yet',
    KApp.chatReadEntry: '{0} ({1})',
    KApp.chatSearch: 'Search the chat',
    KApp.chatSearchClose: 'Close the search',
    KApp.chatComposerPermanent: 'Permanent: cannot be edited or deleted.',
    KApp.chatShowInThread: 'See in the chat',
    KApp.chatOpenQuoted: 'Go to the quoted message',
    KApp.chatGoToDate: 'Go to a date',
    KApp.chatSearchEmpty: 'Nothing found for "{0}".',
    KApp.chatLoadOlder: 'Show earlier messages',
    KApp.premMethodPlay: 'Google Play',
    KApp.viewerDeletionNoVote: 'You follow the plan as a viewer: deleting the family is for the caregivers to decide.',
    KApp.leavingLoadFailed: 'We could not load your departure right now. Check your internet and try again.',
    KApp.profLeaveBilling: 'The family Premium subscription keeps charging after you leave. If you want it to stop, cancel it first.',
    KApp.profLeaveCancelFirst: 'Cancel the subscription before leaving',
    KApp.chatUnmute: 'Turn the chat push back on',
    KApp.chatNewOne: '1 new message',
    KApp.chatNewMany: '{0} new messages',
    KApp.authResendConfirmation: 'Resend the confirmation e-mail',
    KApp.authResendSent: 'Sent again. Check your spam and promotions folders too.',
    KApp.authResendWait: 'Resend in {0} s',
    KApp.pendingLinkLoginNote: 'Sign in to see the requests waiting for your answer.',
    KApp.authLinkExpired: 'This link has expired or was already used. Sign in with your e-mail and password — if the e-mail is not confirmed yet, you can ask for a new link here.',
    KApp.registerCheckSpam: 'Nothing yet? Check your spam and promotions folders.',
    KApp.registerFixEmail: 'Fix the e-mail address',
    KApp.registerInviteEmailHelper: "It can be another address. If it differs from the invitation's, we'll send a confirmation link.",
    KApp.registerInviteConfirmJoins: 'Once you confirm, you join the {0} family.',
    KApp.updatePwdRequestNew: 'Ask for a new link',
    KApp.authErrSamePassword: 'The new password must be different from the current one.',
    KApp.inviteUnreachableTitle: 'We could not check the invitation',
    KApp.inviteUnreachableBody: 'The connection seems to have dropped. The invitation is still kept — check your internet and try again.',
    KApp.inviteRetry: 'Try again',
    KApp.inviteEmailMismatch: 'This invitation was sent to {0}, and you signed in as {1}. If the invitation is yours, use "Sign in with another account" — it stays kept.',
    KApp.inviteSignedInTitle: 'This invitation is for another account',
    KApp.inviteSignedInBody: 'This device is signed in as {0}. The invitation from {1} to the {2} family is for {3}. To accept it, sign out of this account and continue.',
    KApp.inviteSignedInTitleLink: 'Join with another account?',
    KApp.inviteSignedInBodyLink: 'This device is signed in as {0}. To accept the invitation from {1} to the {2} family with another account, sign out of this one and continue.',
    KApp.inviteSignOutContinue: 'Sign out and continue',
    KApp.inviteNotNow: 'Not now',
    KApp.inviteAcceptedTitle: 'This invitation was already accepted',
    KApp.inviteAcceptedBody: 'Just sign in with the account that accepted it.',
    KApp.inviteOfferTitle: 'You have an invitation',
    KApp.inviteOfferBody: '{0} invited you to the {1} family — join it? The family you created is still empty (no other members, no planned days) and will be discarded.',
    KApp.inviteOfferJoin: 'Join the family',
    KApp.loginInvitedHint: 'Got an invitation? Open the invitation link you received — that is what joins your account to the family.',
    KApp.chatMute: 'Silence the chat\'s push',
    KApp.chatMuteLead: 'The notification stays in the app; only the phone stops ringing.',
    KApp.chatMuted: 'Chat push silenced.',
    KApp.chatUnmuted: 'Chat push on.',
    KApp.chatReadOnly: 'You follow the plan: you read the chat, but do not write in it.',
    KApp.chatPremium: 'Writing in the chat is a Premium feature. Without Premium, what was said stays readable.',
    KApp.chatOff: 'The chat is not available yet.',
    KApp.chatErrLoad: 'Could not load the chat.',
    KApp.chatTooLong: 'A text is limited to {0} characters.',
    KApp.chatYou: 'You',
    KApp.chatFormerMember: 'Former member',
    KApp.chatSendFailed: 'Could not send. Try again.',
    KApp.chatPdfInclude: 'Include the period\'s chat',
    KApp.chatExport: 'Export the chat',
    KApp.chatExportTitle: 'Export the chat as a PDF',
    KApp.chatExportLead: 'The report starts on the last {0} days, with the chat included. You can change the period and the options before generating it.',
    KApp.chatExportQr: 'The PDF comes out verifiable by QR code: whoever receives it checks that the file was not altered.',
    KApp.chatExportPremium: 'Exporting the chat as a PDF is part of Premium.',
    KApp.chatPdfSection: '{0}. Family chat',
    KApp.chatPdfLead: 'What the family wrote in the chat during the period, in order, as written. Nothing in the chat is edited or deleted.',
    KApp.chatPdfEmpty: 'Nothing was written in the chat in the period.',
    KApp.chatPdfReply: 'in reply to {0}',
    KApp.agendaPremiumBenefit: 'The child\'s full agenda: school, health, medicine and activities, with routines and reminders',
    KApp.attestPremiumBenefit: 'A PDF report verifiable by QR code',
    KApp.expensePremiumBenefit: 'Shared expenses, with settle-ups confirmed by whoever receives them',
    KApp.chatPremiumBenefit: 'A family chat that is permanent, with read receipts',
    KApp.freePlanTitle: 'What changes on the free plan',
    KApp.freePlanLead: 'When Premium ends, nothing is deleted.',
    KApp.freePlanStays: 'The calendar and the swap requests stay as they are.',
    KApp.freePlanHorizon: 'The calendar goes back to planning up to {0} months ahead.',
    KApp.expenseFreePlanLine: 'Expenses: those already added become read-only. An open settle-up can still be recorded up to the balance, confirmed or cancelled.',
    KApp.expensePushCategory:
        'Expenses',
    KApp.expensePushCategoryDetail:
        'New expenses and settle-ups.',
    KApp.chatFreePlanLine: 'Chat: what was said stays readable.',
    KApp.viewerPremiumBenefit: 'Up to {0} viewers, who follow the plan without editing it',
    KApp.famReferralTitle: 'Refer a family',
    KApp.famReferralRule: 'When a family you referred subscribes to Premium and its first payment stands for a period with no refund, your family gets a month of Premium, up to a yearly limit.',
    KApp.famReferralShareText: 'We use Entrelares to organize our shared custody calendar. To start one for your family, begin with this link:',
    KApp.calExportAction: 'Export to another calendar',
    KApp.calExportLead: 'Creates an .ics file for Google Calendar, Outlook or the iPhone Calendar. It is a copy of now: after a swap, export again.',
    KApp.calExportPeriod: 'Period',
    KApp.calExportPeriodMonth: 'Month',
    KApp.calExportPeriodYear: 'Year',
    KApp.calExportPeriodCustom: 'Custom',
    KApp.calExportFrom: 'From',
    KApp.calExportTo: 'To',
    KApp.calExportPeriodInvalid: 'The end date is before the start date.',
    KApp.calExportLayers: 'What to export',
    KApp.calExportHandoffs: 'Handoffs',
    KApp.calExportHandoffsHint: 'Who hands over to whom, at the handoff time',
    KApp.calExportEvents: "Children's events",
    KApp.calExportDays: "Each carer's days",
    KApp.calExportKinds: 'Event types',
    KApp.calExportChildren: 'Children',
    KApp.calExportScope: 'For whom',
    KApp.calExportScopeFamily: 'The whole family',
    KApp.calExportScopeMine: 'Only what involves you',
    KApp.calExportReminders: 'Include reminders',
    KApp.calExportRemindersHint: "Each event's own reminder and 60 minutes before each handoff. The app already sends notifications: turn this on only if you want both.",
    KApp.calExportCountOne: '1 event',
    KApp.calExportCountMany: '{0} events',
    KApp.calExportEmpty: 'Nothing to export with these choices.',
    KApp.calExportSubmit: 'Export',
    KApp.calExportTip: 'In Google Calendar, import from a computer, in Settings > Import & export. Tip: import into a calendar of its own, which can be deleted all at once.',
    KApp.calExportPremium: 'Exporting to another calendar is a Premium feature.',
    KApp.calExportDone: 'Calendar file ready.',
    KApp.calExportError: "Couldn't export the calendar. Try again.",
    KApp.calExportHandoff: 'Handoff: {0} → {1}',
    KApp.calExportHandoffNoTime: 'Handoff: {0} → {1} (no set time)',
    KApp.calExportWith: 'With {0}',
    KApp.calExportCalendarName: 'Entrelares — {0}',
    KApp.calExportPremiumBenefit: "Handoffs and the children's events exported to Google Calendar, Outlook or the iPhone",
    KApp.swapToolsPremiumMark: 'Premium feature',
    KApp.swapToolsLockedTooltip: '{0} (Premium feature)',
    KApp.swapToolsPremiumBenefit: 'Swap requests answered faster: a preview of how the calendar would look, a summary to send and approving several at once',
  };
}
