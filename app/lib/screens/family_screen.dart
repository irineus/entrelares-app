import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb, Uint8List;
import 'package:material_ui/material_ui.dart';
import '../widgets/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../deep_link_urls.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/family_invitation.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/role.dart';
import 'package:entrelares_db_contracts/models/subscription.dart';
import '../services/admin_mode.dart';
import '../services/analytics_service.dart';
import '../services/custody_data_source.dart';
import '../services/sudo_service.dart';
import '../theme/tokens.dart';
import '../widgets/account_button.dart';
import '../widgets/app_l10n.dart';
import '../widgets/app_snack.dart';
import '../widgets/invite_help_sheet.dart';
import '../widgets/role_picker.dart';
import '../widgets/sudo_sheet.dart';

/// U-35: the observer the Família branch's navigator reports to, so the roster
/// can reload when one of its sub-pages pops back (a plan bought, the mode
/// toggled, a deletion requested). Declared here and handed to the branch in
/// `main.dart`; a widget test that pumps the screen alone never attaches it,
/// and an observer nobody reports to is simply silent.
final RouteObserver<ModalRoute<void>> familyRouteObserver =
    RouteObserver<ModalRoute<void>>();

/// `/family` — port of `FamilyPage.razor`.
///
/// **The page is a roster, not an editor** (F-16): tapping a member opens their
/// profile, where the name, the role and the admin flag actually change. That
/// split is the web's and it survives here, because the profile page is also
/// where e-mail, password, LGPD export and leaving the family live.
///
/// **The page is the family, and only the family** (U-35). Three things that
/// are not the roster used to share its scroll — the F-32/T-39 premium block,
/// the admin-mode card and the S-11 danger zone — and a parent opening the
/// tab to see who is in the family scrolled past a paywall and past "Excluir
/// família" every time. They are sub-pages now, each one tap away behind a
/// navigation row whose subtitle says its state: `/family/plan`,
/// `/family/admin-mode` and `/family/delete`.
///
/// What stays inline is the PENDING deletion: unanimity means every voter has
/// an explicit `agreed` row, a missing answer is not consent — silence never
/// deletes a family — and one refusal ends the request outright. That panel
/// is a countdown the whole family must see, and the shell banner already
/// points here.
class FamilyScreen extends StatefulWidget {
  /// U-47: the ⋮ of a pending member's card, so a flow test can open it
  /// without a localized finder.
  static Key memberMenuKey(int memberId) =>
      ValueKey('family-member-menu-$memberId');

  /// U-47: the ⋮ of an invitation card, for the same reason.
  static Key invitationMenuKey(int invitationId) =>
      ValueKey('family-invitation-menu-$invitationId');

  final CustodyDataSource dataSource;

  /// T-37 — optional: the viral-loop signal never gates an invitation.
  final AnalyticsService? analytics;
  final AdminMode adminMode;
  final SudoService sudo;

  /// Opens the F-41 page. Null hides the link (nothing to navigate to).
  final VoidCallback? onOpenCustomRoles;

  /// Opens a member's profile — own card or, for an admin, anyone's (F-16).
  /// Null leaves the cards inert.
  final void Function(Member member, bool isOwn)? onOpenProfile;

  /// Called when the family is gone — every session must end.
  final Future<void> Function()? onFamilyDeleted;

  /// U-35: the three sub-pages. Each null hides its row — the row is the only
  /// way in, so a page nothing navigates to is a page nobody is offered.
  /// [onOpenPlan] is also where every Premium gate CTA on this screen lands.
  final VoidCallback? onOpenPlan;
  final VoidCallback? onOpenAdminMode;
  final VoidCallback? onOpenDeletion;

  /// F-55: the child's page. Its row shows only while `feature.child_agenda`
  /// is on — the server refuses every write with it off, so a row there would
  /// lead to a page that can only say no.
  final VoidCallback? onOpenChildren;

  /// F-63: hands the invitation message to the system share sheet. A seam so
  /// a widget test can read what would be sent; null uses share_plus. U-70:
  /// [image] is the PNG of the next days, when the founder kept it on.
  final Future<void> Function(String message, {Uint8List? image})?
      onShareInvite;

  /// F-80 PR 2: the same seam for the "Indique uma família" card's message.
  final Future<void> Function(String message)? onShareReferral;

  /// F-112: the invitation whose "Ajudar a entender o convite" sheet opens as
  /// soon as the page has loaded — `/family?help=<id>&kind=<kind>`, written by
  /// the nudge's tap. Null opens nothing. An invitation that is no longer
  /// open (accepted, revoked, expired) opens nothing either: the page itself
  /// says what happened.
  final int? inviteHelpId;
  final String? inviteHelpKind;

  /// How the sheet opens WhatsApp — a seam for widget tests; null launches
  /// the `wa.me` link in the external app.
  final Future<void> Function(Uri uri)? onOpenWhatsApp;

  /// F-112: the help sheet's "Copiar" — a seam for widget tests; null uses
  /// the system clipboard.
  final Future<void> Function(String text)? onCopyText;

  /// U-70 follow-up: the sheet that says an invitation already left by
  /// e-mail, before offering the composer.
  static const Key inviteMailedSheetKey = Key('invite-mailed-sheet');

  const FamilyScreen({
    super.key,
    required this.dataSource,
    required this.adminMode,
    required this.sudo,
    this.analytics,
    this.onOpenCustomRoles,
    this.onOpenProfile,
    this.onFamilyDeleted,
    this.onOpenPlan,
    this.onOpenAdminMode,
    this.onOpenDeletion,
    this.onOpenChildren,
    this.onShareInvite,
    this.onShareReferral,
    this.inviteHelpId,
    this.inviteHelpKind,
    this.onOpenWhatsApp,
    this.onCopyText,
  });

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> with RouteAware {
  bool _loading = true;
  String? _loadErrorKey;

  Family? _family;
  Member? _me;
  List<Member> _members = const [];
  List<Role> _roles = const [];
  List<FamilyInvitation> _invitations = const [];
  PublicSettings _settings = PublicSettings.unloaded;
  // F-55: read only while the flag is on (null = not asked).
  List<Child>? _children;
  // F-80 PR 2: the family's referral code — asked only while
  // `feature.referral` is on and only for an active full member; null hides
  // the card (dark, refused, or failed alike).
  String? _referralCode;

  // Rename
  bool _editingName = false;
  final _nameDraft = TextEditingController();

  // Invite form
  final _inviteEmail = TextEditingController();
  // F-56: the form names the person first — that name IS the placeholder.
  final _inviteName = TextEditingController();

  /// U-69 (owner, 01/12/2026) — the child's first name, offered in the invite
  /// form while the family has no child: it is ADDED to the family
  /// (`add_child`, the Crianças page's own door) before the invitation leaves,
  /// so the e-mail, its subject and the invitee's preview can say whose
  /// calendar it is. Optional: blank sends the invitation as before.
  final _inviteChild = TextEditingController();
  String? _inviteChildError;

  bool get _offersChildName => _children != null && _children!.isEmpty;
  int _inviteRoleId = 0;

  // F-50: the viewer invitation form.
  final TextEditingController _viewerEmail = TextEditingController();
  int _viewerRoleId = 0;
  bool _sendingViewer = false;
  String? _viewerErrorKey;
  String? _inviteErrorKey;
  bool _sendingInvite = false;

  // The subscription row is read for ONE line here — the plan row's subtitle
  // ("Premium até …"). Entitlement always comes from the family row through
  // the mirror, never from here; everything else about billing is the plan
  // page's (U-35).
  Subscription? _subscription;

  // S-11 family deletion — the PENDING panel only; the request lives on
  // `/family/delete`.
  PendingFamilyDeletion? _deletion;
  bool _confirmingExecute = false;
  bool _deletionBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// F-112: the help id already opened for — a rebuild of the same route
  /// never reopens it, a NEW nudge's tap (another id) does.
  int? _inviteHelpOpenedFor;

  @override
  void didUpdateWidget(covariant FamilyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.inviteHelpId != oldWidget.inviteHelpId && !_loading) {
      _maybeOpenRequestedHelp();
    }
  }

  /// Opens the sheet the route asked for, once per id, after the page has
  /// the invitations — and only for an open one.
  void _maybeOpenRequestedHelp() {
    final id = widget.inviteHelpId;
    if (id == null || id == _inviteHelpOpenedFor) return;
    final now = DateTime.now();
    final invitation = _invitations
        .where((i) => i.id == id && i.isPending(now) && !i.isExpired(now))
        .firstOrNull;
    if (invitation == null) return;
    _inviteHelpOpenedFor = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openInviteHelp(invitation, AppL10n.of(context).l,
          kind: widget.inviteHelpKind, source: 'push');
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) familyRouteObserver.subscribe(this, route);
  }

  /// A sub-page popped back onto this one: what it changed (a plan, the mode,
  /// a deletion request) is what the rows summarise, so read it again —
  /// quietly, the roster is already on screen and a skeleton would flash.
  @override
  void didPopNext() => _load(quiet: true);

  @override
  void dispose() {
    familyRouteObserver.unsubscribe(this);
    _nameDraft.dispose();
    _inviteEmail.dispose();
    _inviteName.dispose();
    _inviteChild.dispose();
    _viewerEmail.dispose();
    super.dispose();
  }

  bool get _isAdmin => _me?.isAdmin == true;

  int get _activeMemberCount =>
      _members.where((m) => m.isActiveMember && !m.isViewer).length;

  /// F-56: a seat is held by everyone still IN the family — a pending member
  /// (invited, not yet joined) as much as a live one. Only the S-11 tombstone
  /// holds none.
  int get _seatedMemberCount =>
      _members.where((m) => !m.hasLeft && !m.isViewer).length;

  /// F-50: viewers in the family plus open viewer invitations — the server's
  /// `viewer_count()`, outside the caregiver seats.
  int get _viewersTaken {
    final now = DateTime.now().toUtc();
    return _members.where((m) => m.isViewer && !m.hasLeft).length +
        _invitations.where((i) => i.isViewer && i.isPending(now)).length;
  }

  /// Open invitations that are NOT a placeholder's: a placeholder's invitation
  /// is the placeholder's seat, already counted above.
  int get _pendingInvitationCount {
    final now = DateTime.now().toUtc();
    return _invitations
        .where((i) => i.profileId == null && !i.isViewer && i.isPending(now))
        .length;
  }

  int get _seatsTaken => seatsTaken(
      activeMembers: _seatedMemberCount,
      pendingInvitations: _pendingInvitationCount);

  /// F-56: the open (pending or expired, never accepted/revoked) invitation a
  /// placeholder currently has, if any — decides "Convidar" vs the card below.
  FamilyInvitation? _invitationFor(Member member) {
    for (final i in _invitations) {
      if (i.profileId == member.id) return i;
    }
    return null;
  }

  bool get _isPremium =>
      Family.isPremiumFamily(_family, DateTime.now().toUtc());

  /// How the entitlement was reached — badge, countdown and the state machine
  /// below all read this one snapshot so they cannot disagree.
  PlanStatus get _planStatus => describePlan(
        plan: _family?.plan,
        trialEndsAtUtc: _family?.trialEndsAt,
        nowUtc: DateTime.now().toUtc(),
        compPremiumAtUtc: _family?.compPremiumAt,
      );

  bool get _atFreeCap => atFreeCaregiverCap(
      isPremium: _isPremium,
      seatsTaken: _seatsTaken,
      freeLimit: _settings.freeCaregivers);

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _loadErrorKey = null;
    });
    try {
      final results = await Future.wait([
        widget.dataSource.fetchOwnFamily(),
        widget.dataSource.fetchMembers(),
        widget.dataSource.fetchRoles(),
        widget.dataSource.fetchOwnProfile(),
        widget.dataSource.fetchPublicSettings(),
      ]);
      final family = results[0] as Family?;
      final members = (results[1] as List<Member>).toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      final settings = PublicSettings(results[4] as Map<String, String>);

      // Web parity: the list is only fetched while there is a seat to fill —
      // it also feeds the seat arithmetic, so an empty list at the cap is
      // deliberate, not a bug.
      // F-56: also fetched whenever a placeholder exists, at the cap or not —
      // its card needs to know whether an invitation is out.
      // F-91: CAREGIVER seats only — a viewer holds none (F-50). Counting
      // them hid every invitation of a Premium family with two grandparents
      // as viewers; and with viewers on, the viewer invitations need the
      // list whatever the caregiver count.
      final seated = members.where((m) => !m.hasLeft && !m.isViewer).length;
      final me = results[3] as Member?;
      // T-114: the second wave leaves together — each read below depends only
      // on the first wave, never on another of them. They used to go one
      // after the other: six round trips to us-west-2 under the skeleton.
      // A failure keeps its old meaning: the invitations, the deletion and the
      // referral code take the screen to its error state; the children, the
      // subscription and the plan fact degrade on their own.
      final invitationsF = seated < settings.maxCaregivers ||
              members.any((m) => m.isPendingMember) ||
              settings.viewersEnabled
          ? widget.dataSource.fetchOpenInvitations()
          : Future.value(<FamilyInvitation>[]);
      final deletionF = widget.dataSource.fetchPendingFamilyDeletion();
      // F-55: best-effort — the row degrades to its empty subtitle rather
      // than taking the roster down with it.
      final childrenF = settings.childAgendaEnabled &&
              widget.onOpenChildren != null
          ? widget.dataSource
              .fetchChildren()
              .then<List<Child>?>((c) => c, onError: (Object _) => const <Child>[])
          : Future<List<Child>?>.value(null);
      // T-39: the subscription row only matters while billing is on — with the
      // master switch off there is no paid period to summarise, and asking for
      // a row we would ignore is a round-trip for nothing.
      final subscriptionF = settings.billingEnabled
          ? widget.dataSource.fetchSubscription()
          : Future<Subscription?>.value(null);
      final referralF = _readReferralCode(me, members, settings);
      await Future.wait<Object?>(
          [invitationsF, deletionF, childrenF, subscriptionF, referralF]);
      final invitations = await invitationsF;
      final deletion = await deletionF;
      final children = await childrenF;
      final subscription = await subscriptionF;
      final referralCode = await referralF;

      if (!mounted) return;
      setState(() {
        _referralCode = referralCode;
        _children = children;
        _subscription = subscription;
        _deletion = deletion;
        _family = family;
        _members = members;
        _roles = results[2] as List<Role>;
        _me = results[3] as Member?;
        _settings = settings;
        _invitations = invitations;
        _nameDraft.text = family?.name ?? '';
        _loading = false;
      });
      _maybeOpenRequestedHelp();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadErrorKey = isSessionExpired(e.toString())
            ? KApp.sessionExpired
            : KApp.errFamilyLoad;
      });
    }
  }

  /// F-80 PR 2: dark, nothing is asked. A viewer reads the family, it does
  /// not represent it to another one (the server refuses it too), and a
  /// departed or account-less member speaks for no family.
  /// U-61: and only a family that is complete (a second live caregiver)
  /// and active (a plan exists) is asked to bring in another one — the
  /// audit saw the card on a founder alone who had not even invited the
  /// co-parent. The plan fact is one bounded read, asked only once the
  /// cheaper conditions hold; a failed read offers nothing.
  Future<String?> _readReferralCode(
      Member? me, List<Member> members, PublicSettings settings) async {
    if (me == null || !settings.referralEnabled) return null;
    final hasOther =
        members.any((m) => m.id != me.id && m.isActiveMember && !m.isViewer);
    var hasPlan = false;
    if (hasOther && me.isActiveMember && !me.isViewer) {
      try {
        hasPlan = (await widget.dataSource.fetchOnboardingFacts(
                myProfileId: me.id, includeSwapParticipation: false))
            .hasAnyPlannedDay;
      } catch (_) {/* no answer: no card */}
    }
    if (!ReferralRules.offerCard(
      enabled: settings.referralEnabled,
      isActiveMember: me.isActiveMember,
      isViewer: me.isViewer,
      hasOtherActiveMember: hasOther,
      hasAnyPlannedDay: hasPlan,
    )) {
      return null;
    }
    return widget.dataSource.fetchMyReferralCode();
  }

  String _roleLabel(int? roleId, AppLanguage language) {
    if (roleId == null) return '';
    for (final role in _roles) {
      if (role.id == roleId) return role.displayLabel(language);
    }
    return '';
  }

  Future<void> _saveName(Localization l) async {
    final name = _nameDraft.text.trim();
    if (name.isEmpty) {
      showAppSnack(context, l[K.famErrFamilyNameRequired],
          type: AppSnackType.error);
      return;
    }
    // No-op short-circuit, as the web does — a rename that changes nothing
    // should not write an audit row.
    if (name == _family?.name) {
      setState(() => _editingName = false);
      return;
    }
    try {
      await widget.dataSource.renameFamily(name);
      if (!mounted) return;
      setState(() => _editingName = false);
      showAppSnack(context, l[K.famToastRenamed]);
      await _load();
    } catch (e) {
      if (!mounted) return;
      // The RPC's own PT-BR refusal is the useful text here.
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  /// F-56: every addition is a PENDING member first — `add_pending_member`
  /// creates the placeholder and, when an e-mail was typed, the invitation in
  /// the same transaction (a refused e-mail leaves no orphan). Without an
  /// e-mail the admin plans alone and invites later from the member's card.
  Future<void> _sendInvite(Localization l) async {
    final errorKey = InviteFormRules.validationErrorKey(
      fullName: _inviteName.text,
      email: _inviteEmail.text,
      myEmail: _me?.email,
      roleId: _inviteRoleId,
    );
    if (errorKey != null) {
      setState(() => _inviteErrorKey = errorKey);
      return;
    }
    final childName =
        _offersChildName ? ChildRules.normalize(_inviteChild.text) : '';
    final childError =
        childName.isEmpty ? null : ChildRules.validateName(childName);
    if (childError != null) {
      setState(() => _inviteChildError = childError);
      return;
    }
    setState(() {
      _sendingInvite = true;
      _inviteErrorKey = null;
      _inviteChildError = null;
    });
    final name = _inviteName.text.trim();
    final email = _inviteEmail.text.trim();
    try {
      // U-69: the child first, so the invitation e-mail and the preview name
      // them. A refusal stops here, before any member or invitation exists.
      if (childName.isNotEmpty) {
        await widget.dataSource.addChild(childName);
        _inviteChild.clear();
      }
      final born = await widget.dataSource.addPendingMember(
        fullName: name,
        roleId: _inviteRoleId,
        email: email.isEmpty ? null : email,
      );
      // F-108: with the link on, every caregiver added leaves with an
      // invitation — 6 of 8 families stopped at a placeholder with no e-mail,
      // so no link existed to send. The e-mail, when typed, is delivery only.
      var invitationId = born.invitationId;
      if (invitationId == null && _settings.inviteLinkEnabled) {
        invitationId = await _linkFor(born.profileId, _inviteRoleId);
      }
      final mailed = invitationId == null || email.isEmpty
          ? false
          : await widget.dataSource.sendInvitationEmail(invitationId);
      if (!mounted) return;
      _inviteEmail.clear();
      _inviteName.clear();
      setState(() {
        _inviteRoleId = 0;
        _sendingInvite = false;
      });
      if (_settings.inviteLinkEnabled && invitationId != null) {
        widget.analytics?.trackEvent(AnalyticsEvents.inviteSent, props: {
          'email': email.isEmpty ? 'link' : (mailed ? 'sent' : 'link_only'),
        });
        await _load();
        if (!mounted) return;
        // Without an e-mail that left, the composer opens right away (owner,
        // 19/11/2026): the link is the only way to the other caregiver. When
        // the e-mail DID leave, the founder reads that first and the composer
        // is an offer (owner, 03/12/2026): opening it unasked made people
        // wonder whether the invitation had been sent at all.
        final created =
            _invitations.where((i) => i.id == invitationId).firstOrNull;
        if (created != null && mailed) {
          await _offerShareAfterMail(created, email, l);
          return;
        }
        if (created != null) await _shareLink(created, l);
        if (!mounted) return;
        showAppSnack(
            context,
            email.isEmpty
                ? l.format(KApp.famPendingAdded, [name])
                : l[mailed ? K.famInviteEmailSent : K.famInviteEmailFailed],
            type: email.isEmpty || mailed
                ? AppSnackType.success
                : AppSnackType.info);
        return;
      }
      if (invitationId == null) {
        widget.analytics?.trackEvent(AnalyticsEvents.inviteSent, props: {'email': 'none'});
        showAppSnack(context, l.format(KApp.famPendingAdded, [name]),
            type: AppSnackType.success);
      } else {
        // T-37: viral loop initiated — whether the e-mail went out or the
        // family will have to share the link themselves.
        widget.analytics?.trackEvent(AnalyticsEvents.inviteSent,
            props: {'email': mailed ? 'sent' : 'link_only'});
        showAppSnack(
            context, l[mailed ? K.famInviteEmailSent : K.famInviteEmailFailed],
            type: mailed ? AppSnackType.success : AppSnackType.info);
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sendingInvite = false);
      // Every cap and permission refusal is the RPC's own sentence — it says
      // exactly which limit was hit, which no generic message could.
      showAppSnack(context, _inviteErrorText(e, l), type: AppSnackType.error);
    }
  }

  /// F-101: an address that already has an account was a dead end said
  /// verbatim ("já possui cadastro"); the app answers it with the way out —
  /// another e-mail keeps both families. Every other refusal stays the RPC's.
  String _inviteErrorText(Object e, Localization l) =>
      InviteFormRules.isEmailTakenRefusal(e.toString())
          ? l[KApp.famInviteEmailTaken]
          : translateSaveError(e.toString(), l[K.errSaveFailed], l);

  /// F-108: the placeholder's LINK invitation — the open one when it exists
  /// (the RPC hands it back, so a link already in a chat stays alive), a new
  /// one otherwise. Null when the server refused (the flag went off between
  /// the page load and the tap): the placeholder exists either way.
  Future<int?> _linkFor(int profileId, int roleId) async {
    try {
      return await widget.dataSource.createInvitation(
          email: null, roleId: roleId, profileId: profileId);
    } catch (_) {
      return null;
    }
  }

  /// F-108: "Compartilhar convite" on a pending member — create (or reuse)
  /// the link and hand it to the share sheet in one tap.
  Future<void> _sharePending(Member member, Localization l) async {
    final hadInvitation = _invitationFor(member) != null;
    final id = await _linkFor(member.id, member.roleId ?? 0);
    if (!mounted) return;
    if (id == null) {
      showAppSnack(context, l[K.famErrResendInvite], type: AppSnackType.error);
      return;
    }
    if (!hadInvitation) {
      widget.analytics
          ?.trackEvent(AnalyticsEvents.inviteSent, props: {'email': 'link'});
    }
    await _load();
    if (!mounted) return;
    final link = _invitations.where((i) => i.id == id).firstOrNull;
    if (link != null) await _shareLink(link, l);
  }

  /// F-101: the expired card's one action — a new link (the RPC revokes the
  /// dead one, F-56 carries the placeholder) handed straight to the share
  /// sheet. The e-mail goes out too, best-effort; the link is the point, and
  /// a WhatsApp message from the co-parent is what actually gets opened.
  Future<void> _resendAndShare(
      FamilyInvitation invitation, Localization l) async {
    try {
      final id = await widget.dataSource.createInvitation(
          email: invitation.email,
          roleId: invitation.roleId,
          profileId: invitation.profileId);
      // F-108: a link has no address — nothing to mail, nothing failed.
      final mailed = invitation.isLink ||
          await widget.dataSource.sendInvitationEmail(id);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      final renewed = _invitations.where((i) => i.id == id).firstOrNull;
      if (renewed != null) await _shareLink(renewed, l);
      if (!mounted) return;
      if (!mailed) {
        showAppSnack(context, l[K.famInviteRenewedEmailFailed],
            type: AppSnackType.info);
      }
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l[K.famErrResendInvite], type: AppSnackType.error);
    }
  }

  Future<void> _resendInvite(FamilyInvitation invitation, Localization l) async {
    try {
      // Resend semantics live entirely in the RPC: it revokes the previous
      // open invitation for this address before counting seats, so this never
      // trips its own cap. F-56: a placeholder's invitation carries the
      // placeholder along, or the resend would create a placeholder-less one.
      final id = await widget.dataSource.createInvitation(
          email: invitation.email,
          roleId: invitation.roleId,
          profileId: invitation.profileId);
      final mailed = await widget.dataSource.sendInvitationEmail(id);
      if (!mounted) return;
      showAppSnack(
          context,
          l[mailed ? K.famInviteResent : K.famInviteRenewedEmailFailed],
          type: mailed ? AppSnackType.success : AppSnackType.info);
      await _load();
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l[K.famErrResendInvite], type: AppSnackType.error);
    }
  }

  /// U-47: revoking kills a link that may already sit in someone's inbox, so
  /// it asks first — the one destructive move on the roster that used to act
  /// on a single tap.
  Future<void> _revokeInvite(FamilyInvitation invitation, Localization l) async {
    final confirmed = await _confirmDestructive(
      title: l[KApp.famRevokeTitle],
      message: l.format(KApp.famRevokeConfirm,
          [_placeholderNameFor(invitation) ?? invitation.email]),
      yesLabel: l[K.famRevoke],
      l: l,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.dataSource.revokeInvitation(invitation.id);
      if (!mounted) return;
      showAppSnack(context, l[K.famInviteRevoked]);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  Future<void> _copyLink(FamilyInvitation invitation, Localization l) async {
    final link =
        InviteFormRules.inviteLink(DeepLinkUrls.webOrigin, invitation.token);
    try {
      await Clipboard.setData(ClipboardData(text: link));
      if (!mounted) return;
      showAppSnack(context, l[K.famLinkCopied]);
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l[K.famErrCopy], type: AppSnackType.error);
    }
  }

  /// U-70 follow-up (owner, 03/12/2026): the e-mail went out, so the sheet
  /// says so — the address, in the success tone — and offers the composer as
  /// an extra ("Mandar também"), never as the next screen. The sheet replaces
  /// the "Convite enviado por e-mail!" snack: one message, not two.
  Future<void> _offerShareAfterMail(
      FamilyInvitation invitation, String email, Localization l) async {
    final share = await showAppSheet<bool>(
      context: context,
      builder: (sheetContext) => AppSheetFrame(
        key: FamilyScreen.inviteMailedSheetKey,
        title: l[KApp.inviteMailedTitle],
        primaryLabel: l[KApp.inviteMailedShare],
        onPrimary: () => Navigator.of(sheetContext).pop(true),
        secondaryLabel: l[KApp.inviteMailedLater],
        onSecondary: () => Navigator.of(sheetContext).pop(false),
        children: [
          AppBanner(
            tone: sheetContext.tokens.success,
            icon: Icons.mark_email_read_outlined,
            message: l.format(KApp.inviteMailedTo, [email]),
          ),
          const SizedBox(height: Spacing.md),
          Text(l[KApp.inviteMailedAlso],
              style: Theme.of(sheetContext).textTheme.bodyMedium),
        ],
      ),
    );
    if (share == true && mounted) await _shareLink(invitation, l);
  }

  /// U-70 (owner, 01/12/2026): every "Compartilhar" — right after a
  /// caregiver is added, on a pending member, on an expired card — opens the
  /// composer instead of the system sheet with F-63's fixed sentence. The
  /// founder picks a template with names, edits it, and shares from there.
  Future<void> _shareLink(FamilyInvitation invitation, Localization l) =>
      _openInviteHelp(invitation, l, source: 'share');

  /// F-112 + U-70 + U-71 — the invitation's composer: templates with the
  /// invited seat's and the children's first names, editable; the picture of
  /// the next days; the calm tips. [source] is push / row / card / share for
  /// the open event; [kind] (the nudge's) decides what leads.
  Future<void> _openInviteHelp(FamilyInvitation invitation, Localization l,
      {String? kind, required String source}) async {
    final link =
        InviteFormRules.inviteLink(DeepLinkUrls.webOrigin, invitation.token);
    widget.analytics?.trackEvent(AnalyticsEvents.inviteHelpOpen,
        props: {'source': source});
    final focus = InviteHelpRules.focusFor(kind);
    final seat =
        _members.where((m) => m.id == invitation.profileId).firstOrNull;
    // The page reads the children only with the agenda flag on; the message
    // names them either way, so the composer asks once (RLS, read-only).
    // It is a local read: the page's own `_children` stays "not asked", the
    // state the Crianças row is built on.
    var children = _children;
    if (children == null) {
      try {
        children = await widget.dataSource.fetchChildren();
      } catch (_) {}
    }
    final childNames = [
      for (final c in children ?? const <Child>[]) c.firstName,
    ];
    final strips = await _upcomingStrips(children ?? const []);
    if (!mounted) return;
    await showAppSheet<void>(
      context: context,
      builder: (sheetContext) => InviteHelpSheet(
        link: link,
        focus: focus,
        inviteeFirstName: InviteHelpRules.inviteeFirstName(seat?.fullName),
        childNames: childNames,
        strips: strips,
        views: _pictureViews(),
        onShare: (out) async {
          _trackHelpSend('share', out);
          await _shareInviteMessage(out, sheetContext, l);
        },
        onWhatsApp: (out) async {
          _trackHelpSend('whatsapp', out);
          final uri = InviteHelpRules.whatsAppUri(out.text);
          final open = widget.onOpenWhatsApp;
          try {
            if (open != null) {
              await open(uri);
            } else if (!await launchUrl(uri,
                mode: LaunchMode.externalApplication)) {
              throw StateError('no handler for wa.me');
            }
          } catch (_) {
            // No WhatsApp and no browser to hand the link to: the message
            // goes to the clipboard, which this reader can still paste.
            if (!sheetContext.mounted) return;
            await _copyHelpText(out.text, sheetContext, l);
          }
        },
        onCopy: (out) async {
          _trackHelpSend('copy', out);
          await _copyHelpText(out.text, sheetContext, l);
        },
      ),
    );
  }

  /// `invite-help-send`: the channel, the template's token and two yes/no —
  /// never the text, a name or the link (T-37).
  void _trackHelpSend(String channel, InviteHelpOutgoing out) =>
      widget.analytics?.trackEvent(AnalyticsEvents.inviteHelpSend, props: {
        'channel': channel,
        'template': out.template.id,
        'image': out.image == null ? 'no' : 'yes',
        'edited': out.edited ? 'yes' : 'no',
      });

  /// U-70 — the next days as the invitee's page draws them: the current
  /// mode's lanes over [InviteHelpRules.imageHorizonDays] from the family's
  /// today, read through the founder's own RLS (`fetchUpcoming`) — never
  /// through the invitation's token, so the founder looking is never "the
  /// invitee opened it" (F-112). A failed read draws no picture.
  Future<List<PreviewStrip>> _upcomingStrips(List<Child> children) async {
    try {
      final today = FamilyTime.today();
      final days = await widget.dataSource
          .fetchUpcoming(today, InviteHelpRules.imageHorizonDays - 1);
      return InvitePreviewRules.strips(
        today: today,
        horizonDays: InviteHelpRules.imageHorizonDays,
        perChild: _family?.scheduleMode == ScheduleModeRules.perChild,
        children: [
          for (final c in children) PreviewChildIn(c.id, c.firstName),
        ],
        days: [
          for (final d in days)
            PreviewDayIn(d.scheduleDate, d.childId, d.effectiveParentId),
        ],
      );
    } catch (_) {
      return const [];
    }
  }

  /// The picture's members: every caregiver who can hold a day, by FIRST
  /// name only (the U-69 field set) — colour and initial as the grid's.
  List<MemberView> _pictureViews() => [
        for (final m in _members)
          if (!m.hasLeft && !m.isViewer)
            MemberView(
              id: m.id,
              fullName: InviteHelpRules.inviteeFirstName(m.fullName),
              colorSlot: m.colorSlot,
              isActiveMember: m.isActiveMember,
              isPendingMember: m.isPendingMember,
            ),
      ];

  /// "Compartilhar": the system share sheet with the text and, when on, the
  /// picture. A browser without Web Share for files (desktop) refuses the
  /// file — the text goes alone; without Web Share at all the text goes to
  /// the clipboard, which that reader can still paste (F-108).
  Future<void> _shareInviteMessage(InviteHelpOutgoing out,
      BuildContext sheetContext, Localization l) async {
    final share = widget.onShareInvite;
    Future<void> send(Uint8List? image) async {
      if (share != null) {
        await share(out.text, image: image);
      } else {
        await SharePlus.instance.share(ShareParams(
          text: out.text,
          files: image == null
              ? null
              : [
                  XFile.fromData(image,
                      mimeType: 'image/png', name: _pictureFileName),
                ],
          mailToFallbackEnabled: false,
        ));
      }
    }

    try {
      await send(out.image);
      return;
    } catch (_) {}
    if (out.image != null) {
      try {
        await send(null);
        return;
      } catch (_) {}
    }
    if (!sheetContext.mounted) return;
    await _copyHelpText(out.text, sheetContext, l);
  }

  static const _pictureFileName = 'entrelares-proximos-dias.png';

  Future<void> _copyHelpText(
      String text, BuildContext sheetContext, Localization l) async {
    try {
      final copy = widget.onCopyText;
      if (copy != null) {
        await copy(text);
      } else {
        await Clipboard.setData(ClipboardData(text: text));
      }
      if (!sheetContext.mounted) return;
      showAppSnack(sheetContext, l[KApp.inviteHelpCopied]);
    } catch (_) {
      if (!sheetContext.mounted) return;
      showAppSnack(sheetContext, l[K.famErrCopy], type: AppSnackType.error);
    }
  }

  /// F-80 PR 2 — the family's link to the share sheet, in the F-63 shape:
  /// one sentence, then the link alone on its own line. The event says the
  /// sheet opened and on which channel — never the code nor the link.
  Future<void> _shareReferral(String code, Localization l) async {
    final message = InviteFormRules.inviteShareMessage(
        l[KApp.famReferralShareText], ReferralRules.shareLink(code));
    widget.analytics?.trackEvent(AnalyticsEvents.referralShare,
        props: {'channel': ReferralRules.channel(isWeb: kIsWeb)});
    final share = widget.onShareReferral;
    if (share != null) {
      await share(message);
    } else {
      await SharePlus.instance.share(_textShare(message));
    }
  }

  /// T-60 (share_plus 10 → 13): the new API falls back to a `mailto:` link on
  /// a browser without Web Share unless told not to. Off, so it throws as
  /// share_plus 10 did — the invite's catch above copies the link instead,
  /// which is what that reader can use (F-108).
  static ShareParams _textShare(String message) =>
      ShareParams(text: message, mailToFallbackEnabled: false);

  /// U-67: the referral link to the clipboard — the link alone, like the
  /// invitation's "Copiar link".
  Future<void> _copyReferral(String code, Localization l) async {
    try {
      await Clipboard.setData(
          ClipboardData(text: ReferralRules.shareLink(code)));
      if (!mounted) return;
      showAppSnack(context, l[K.famLinkCopied]);
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l[K.famErrCopy], type: AppSnackType.error);
    }
  }

  /// F-80 PR 2 — "Indique uma família": the link, the share button and the
  /// rule in one sentence that types none of the operator's numbers (U-57).
  /// No counts yet (PR 3) and never another family's name.
  Widget _referralCard(String code, Localization l) {
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('family-referral-card'),
      margin: const EdgeInsets.only(top: 24),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l[KApp.famReferralTitle], style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(l[KApp.famReferralRule], style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(ReferralRules.shareLink(code),
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            // U-67: desktop web has no Web Share — the link can be copied.
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: Text(l[KApp.commonShare]),
                  onPressed: () => _shareReferral(code, l),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('family-referral-copy'),
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(l[KApp.famReferralCopy]),
                  onPressed: () => _copyReferral(code, l),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// F-56: invite a placeholder that has no open invitation — the one moment
  /// the invitee's e-mail enters the system, and only for as long as the
  /// invitation lives. F-108: on a placeholder whose open invitation is a
  /// LINK the RPC writes the address onto that same row (same token): the
  /// link already shared keeps working, and the e-mail is delivery only.
  Future<void> _invitePending(Member member, Localization l) async {
    final email = await showAppSheet<String>(
      context: context,
      builder: (context) => _InvitePendingSheet(
        title: l.format(KApp.famPendingInviteTitle, [member.fullName]),
        myEmail: _me?.email,
      ),
    );
    if (email == null || !mounted) return;
    try {
      final id = await widget.dataSource.createInvitation(
          email: email, roleId: member.roleId ?? 0, profileId: member.id);
      final mailed = await widget.dataSource.sendInvitationEmail(id);
      if (!mounted) return;
      widget.analytics?.trackEvent(AnalyticsEvents.inviteSent,
          props: {'email': mailed ? 'sent' : 'link_only'});
      showAppSnack(
          context, l[mailed ? K.famInviteEmailSent : K.famInviteEmailFailed],
          type: mailed ? AppSnackType.success : AppSnackType.info);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  /// F-108: the address for a live LINK, written onto the same row by the
  /// RPC — the person already holding the link loses nothing.
  Future<void> _emailLink(FamilyInvitation invitation, Localization l) async {
    final id = invitation.profileId;
    if (id == null) return;
    for (final m in _members) {
      if (m.id == id) return _invitePending(m, l);
    }
  }

  /// F-62: a LEGACY invitation — issued before F-56, or by an Android build
  /// not yet promoted — has an e-mail and a role but nobody to plan days for.
  /// The sheet asks the one thing missing, the name, and the RPC attaches a
  /// placeholder to THAT invitation: same row, same token. Resending instead
  /// would revoke the link the person already holds, which is the whole
  /// reason this is not `_resendInvite`.
  Future<void> _attachPending(FamilyInvitation invitation, Localization l) async {
    final name = await showAppSheet<String>(
      context: context,
      builder: (context) => _AttachPendingSheet(
        title: l.format(KApp.famAttachTitle, [invitation.email]),
      ),
    );
    if (name == null || !mounted) return;
    try {
      await widget.dataSource.attachPendingMember(
          invitationId: invitation.id, fullName: name);
      if (!mounted) return;
      showAppSnack(context, l.format(KApp.famAttached, [name]),
          type: AppSnackType.success);
      await _load();
    } catch (e) {
      if (!mounted) return;
      // The RPC's own sentence: which refusal (accepted, revoked, cap) it was.
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  /// F-56: a typo must not hold one of four seats forever. The RPC deletes a
  /// never-planned placeholder and freezes one with history (future days
  /// freed, the name kept on the past) — the confirmation says exactly that.
  Future<void> _removePending(Member member, Localization l) async {
    final confirmed = await _confirmDestructive(
      title: l.format(KApp.famPendingRemoveTitle, [member.fullName]),
      message: l.format(KApp.famPendingRemoveConfirm, [member.fullName]),
      yesLabel: l[KApp.famPendingRemove],
      l: l,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.dataSource.removePendingMember(member.id);
      if (!mounted) return;
      showAppSnack(context, l.format(KApp.famPendingRemoved, [member.fullName]));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  /// U-47: the one question a destructive roster action asks. The sheet is an
  /// `AppSheetFrame` whose pinned row IS the question (U-38's shape): the
  /// danger "yes" and the way back sit where a sheet's actions always sit,
  /// instead of the private `Column` + `Row` the remove-pending confirmation
  /// used to draw. The card had asked for `AppActionPair(destructive: true)`;
  /// U-38 fixed the shape of every question in a sheet after that was written.
  Future<bool> _confirmDestructive({
    required String title,
    required String message,
    required String yesLabel,
    required Localization l,
  }) async {
    final confirmed = await showAppSheet<bool>(
      context: context,
      builder: (context) => AppSheetFrame(
        title: title,
        confirmation: AppSheetConfirmation.destructive(
          message: message,
          yesLabel: yesLabel,
          onYes: () => Navigator.of(context).pop(true),
          noLabel: l[K.commonCancel],
          onNo: () => Navigator.of(context).pop(false),
        ),
        children: const [],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    if (_loading) {
      return Scaffold(
        appBar: AppBar(
            title: Text(l[K.famHeading]),
            actions: const [AppAccountButton()]),
        // U-27: the word "Carregando" said nothing about what was coming; the
        // skeleton outlines the carer cards that are.
        body: AppSkeletonList(semanticsLabel: l[K.famLoading]),
      );
    }
    if (_loadErrorKey != null) {
      return Scaffold(
        appBar: AppBar(
            title: Text(l[K.famHeading]),
            actions: const [AppAccountButton()]),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l[_loadErrorKey!]),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: Text(l[K.layoutErrorReload])),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
            title: Text(l[K.famHeading]),
            actions: const [AppAccountButton()]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _familyNameBlock(l),
            const SizedBox(height: 24),
            _sectionTitle(l[K.famCaregivers]),
            ..._members.map((m) => _memberCard(m, l)),
            const SizedBox(height: 24),
            _inviteSection(l),
            if (_isAdmin && _settings.viewersEnabled) _viewerSection(l),
            if (_referralCode case final code?) _referralCard(code, l),
            // U-35: the three things that are not the family, one tap away.
            // The plan row is for everyone (the state is the family's); the
            // mode is the admin's tool; the deletion row appears only while
            // this reader may open a request, and a request already open is
            // the inline panel below, never a row.
            const SizedBox(height: 24),
            if (_children != null) _childrenRow(l, _children!),
            if (widget.onOpenPlan != null) _planRow(l),
            if (_isAdmin && widget.onOpenAdminMode != null) _adminModeRow(l),
            if (_deletion == null &&
                widget.onOpenDeletion != null &&
                FamilyLifecycleRules.canRequestFamilyDeletion(
                    isAdmin: _isAdmin, activeMemberCount: _activeMemberCount))
              _deletionRow(l),
            if (_deletion case final deletion?) ...[
              const SizedBox(height: 24),
              _deletionPendingPanel(l, deletion),
            ],
          ],
        ),
      ),
    );
  }

  // The 8px that used to follow every call site now lives in the component,
  // which is the point: a section's spacing is not each screen's decision.
  Widget _sectionTitle(String text) =>
      AppSectionHeader(title: text, topSpacing: 0);

  Widget _familyNameBlock(Localization l) {
    if (!_editingName) {
      return Row(
        children: [
          Expanded(
            child: Text(_family?.name ?? '',
                style: Theme.of(context).textTheme.headlineSmall),
          ),
          if (_isAdmin)
            IconButton(
              tooltip: l[K.famRename],
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => setState(() {
                _nameDraft.text = _family?.name ?? '';
                _editingName = true;
              }),
            ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: AppTextField(
            label: l[K.registerFamilyName],
            controller: _nameDraft,
            maxLength: RegisterRules.maxNameLength,
          ),
        ),
        // U-32: the two were the only icon-only controls in the app with no
        // tooltip — a screen reader heard "button" twice.
        IconButton(
          tooltip: l[K.commonSave],
          icon: const Icon(Icons.check),
          onPressed: () => _saveName(l),
        ),
        IconButton(
          tooltip: l[K.commonCancel],
          icon: const Icon(Icons.close),
          onPressed: () => setState(() => _editingName = false),
        ),
      ],
    );
  }

  Widget _memberCard(Member member, Localization l) {
    final theme = Theme.of(context);
    final role = _roleLabel(member.roleId, l.current);
    final isOwn = member.id == _me?.id;
    // Web parity: my own card always opens; anyone else's only for an admin.
    final canOpen =
        widget.onOpenProfile != null && (isOwn || _isAdmin);
    // U-28: the name gets ONE line and the badges go under it.
    //
    // They used to share the row: the name in a `Flexible` title, the badges in
    // a `Wrap` trailing. `ListTile` gives the trailing what it asks for, so a
    // carer who is both "(você)" and "Admin" squeezed the title to about a
    // third of the row and a full legal name came out four lines tall — which
    // is what made the admin's card twice the height of everyone else's.
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: canOpen ? () => widget.onOpenProfile!(member, isOwn) : null,
        subtitleTextStyle: theme.textTheme.bodyMedium,
        // F-56: a pending member wears its own colour — the grey texture is
        // the departure's, not the missing account's.
        leading: AppAvatar(
            initials: member.initial,
            slot: member.hasLeft
                ? context.tokens.slot(0)
                : context.tokens.slot(member.colorSlot)),
        title: Text(
          member.id == _me?.id
              ? '${member.fullName} ${l[K.famYou]}'
              : member.fullName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: Spacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Spacing.xs,
                runSpacing: Spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (role.isNotEmpty)
                    Text(role, style: theme.textTheme.bodySmall),
                  if (member.hasLeft)
                    AppBadge(
                        text: l[K.famLeftBadge], tone: context.tokens.neutral),
                  if (member.isPendingMember)
                    AppBadge(
                        text: l[KApp.famPendingBadge],
                        tone: context.tokens.info),
                  if (member.isAdmin)
                    AppBadge(
                        text: l[K.famAdminBadge], tone: context.tokens.accent),
                  if (member.isViewer)
                    AppBadge(
                        key: ValueKey('viewer-badge-${member.id}'),
                        text: l[KApp.viewerBadge],
                        tone: context.tokens.info),
                ],
              ),
              // F-56: what a placeholder is. The admin's two moves on it live
              // in the trailing ⋮ (U-47) — never as buttons inside a tile
              // that is itself a tap target.
              if (member.isPendingMember) ...[
                const SizedBox(height: Spacing.xs),
                Text(l[KApp.famPendingHint], style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
        // U-28: the affordance the port dropped — without it nothing says a
        // row opens anything. U-47: on a placeholder the admin's menu takes
        // that slot; the tile still opens the profile on tap.
        trailing: member.isPendingMember && _isAdmin
            ? _memberMenu(member, l)
            : member.isViewer && !member.hasLeft && _isAdmin
            ? _viewerMenu(member, l)
            : canOpen
                ? const Icon(Icons.chevron_right)
                : null,
      ),
    );
  }

  /// F-50: the admin's moves on a viewer — promote (one way) and remove
  /// (a complete delete). Both ask first.
  Widget _viewerMenu(Member member, Localization l) {
    return PopupMenuButton<_MemberAction>(
      key: FamilyScreen.memberMenuKey(member.id),
      tooltip: l[KApp.commonMoreActions],
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => switch (action) {
        _MemberAction.promote => _promoteViewer(member, l),
        _MemberAction.removeViewer => _removeViewer(member, l),
        _ => null,
      },
      itemBuilder: (context) => [
        if (_settings.viewersEnabled)
          PopupMenuItem(
            value: _MemberAction.promote,
            child: _menuRow(Icons.upgrade, l[KApp.viewerPromote]),
          ),
        PopupMenuItem(
          value: _MemberAction.removeViewer,
          child: _menuRow(Icons.person_remove_outlined, l[KApp.viewerRemove],
              danger: true),
        ),
      ],
    );
  }

  Future<void> _promoteViewer(Member member, Localization l) async {
    final confirmed = await _confirmDestructive(
      title: l[KApp.viewerPromote],
      message: l.format(KApp.viewerPromoteConfirm, [member.fullName]),
      yesLabel: l[KApp.viewerPromote],
      l: l,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.dataSource.promoteMemberToFull(member.id);
      if (!mounted) return;
      showAppSnack(context, l.format(KApp.viewerPromoted, [member.fullName]),
          type: AppSnackType.success);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  Future<void> _removeViewer(Member member, Localization l) async {
    final confirmed = await _confirmDestructive(
      title: l[KApp.viewerRemove],
      message: l.format(KApp.viewerRemoveConfirm, [member.fullName]),
      yesLabel: l[KApp.viewerRemove],
      l: l,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.dataSource.removeViewer(member.id);
      if (!mounted) return;
      showAppSnack(context, l.format(KApp.viewerRemoved, [member.fullName]));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  /// U-47: the admin's moves on a placeholder, in ONE menu. "Convidar" only
  /// while no invitation is out — the invitation card carries resend/revoke
  /// once one exists. "Remover" wears the danger ink: it is the destructive
  /// item, and it asks before acting.
  Widget _memberMenu(Member member, Localization l) {
    return PopupMenuButton<_MemberAction>(
      key: FamilyScreen.memberMenuKey(member.id),
      tooltip: l[KApp.commonMoreActions],
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => switch (action) {
        _MemberAction.share => _sharePending(member, l),
        _MemberAction.invite => _invitePending(member, l),
        _MemberAction.remove => _removePending(member, l),
        _ => null,
      },
      itemBuilder: (context) => [
        // F-108: the link first — no address needed — and the e-mail after.
        if (_invitationFor(member) == null && _settings.inviteLinkEnabled)
          PopupMenuItem(
            value: _MemberAction.share,
            child: _menuRow(Icons.share_outlined, l[KApp.famShareInvite]),
          ),
        if (_invitationFor(member) == null)
          PopupMenuItem(
            value: _MemberAction.invite,
            child: _menuRow(
                Icons.mail_outline,
                l[_settings.inviteLinkEnabled
                    ? KApp.famInviteByEmail
                    : KApp.famPendingInvite]),
          ),
        PopupMenuItem(
          value: _MemberAction.remove,
          child: _menuRow(
              Icons.person_remove_outlined, l[KApp.famPendingRemove],
              danger: true),
        ),
      ],
    );
  }

  /// U-47: the ⋮ of an invitation card — everything that is not the card's
  /// one primary. A pending invitation keeps its link moves here (copy,
  /// resend) plus revoke; an expired one has no link to copy and shows
  /// "Reenviar" as its primary, so only revoke remains.
  Widget _invitationMenu(FamilyInvitation invitation, Localization l,
      {required bool expired}) {
    return PopupMenuButton<_InvitationAction>(
      key: FamilyScreen.invitationMenuKey(invitation.id),
      tooltip: l[KApp.commonMoreActions],
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => switch (action) {
        _InvitationAction.copyLink => _copyLink(invitation, l),
        _InvitationAction.resend => _resendInvite(invitation, l),
        _InvitationAction.addEmail => _emailLink(invitation, l),
        _InvitationAction.revoke => _revokeInvite(invitation, l),
        _InvitationAction.help =>
          _openInviteHelp(invitation, l, source: 'card'),
      },
      itemBuilder: (context) => [
        // F-112: ready-made messages for the invited person — what the
        // invitation is for, and how to join. A live link only.
        if (!expired)
          PopupMenuItem(
            value: _InvitationAction.help,
            child: _menuRow(Icons.forum_outlined, l[KApp.famInviteHelpMenu]),
          ),
        if (!expired)
          PopupMenuItem(
            value: _InvitationAction.copyLink,
            child: _menuRow(Icons.copy, l[K.famCopyLink]),
          ),
        // F-108: a live LINK has nothing to resend (sharing again returns the
        // same row); its e-mail move is "Convidar por e-mail", same token.
        if (invitation.isLink && !expired)
          PopupMenuItem(
            value: _InvitationAction.addEmail,
            child: _menuRow(Icons.mail_outline, l[KApp.famInviteByEmail]),
          )
        else if (!invitation.isLink)
          // F-101: on an expired card the primary is "Compartilhar de novo";
          // the plain resend (a new link, e-mail only) moves behind the ⋮.
          PopupMenuItem(
            value: _InvitationAction.resend,
            child: _menuRow(Icons.refresh, l[K.famResendInvite]),
          ),
        PopupMenuItem(
          value: _InvitationAction.revoke,
          child: _menuRow(Icons.link_off, l[K.famRevoke], danger: true),
        ),
      ],
    );
  }

  /// The calendar's menu row (icon + label), with the danger ink for the one
  /// destructive item a menu may hold.
  Widget _menuRow(IconData icon, String label, {bool danger = false}) {
    final ink = danger ? context.tokens.danger.onContainer : null;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: ink),
      title: Text(label, style: ink == null ? null : TextStyle(color: ink)),
    );
  }

  Widget _inviteSection(Localization l) {
    // Web parity: the whole block disappears once every seat is filled by a
    // live member — there is nothing to offer and nothing to revoke.
    if (_activeMemberCount >= _settings.maxCaregivers) {
      return const SizedBox.shrink();
    }

    final now = DateTime.now().toUtc();
    // F-50: a viewer's invitation lives in the viewers' section.
    final pending =
        _invitations.where((i) => !i.isViewer && i.isPending(now)).toList();
    final expired =
        _invitations.where((i) => !i.isViewer && i.isExpired(now)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(l[K.famInviteSection]),
        // U-28: the panel the web draws around this block. Without it the form,
        // its notices and the buttons were loose on the page background — the
        // "seções soltas" the owner's review named.
        if (!_isAdmin)
          AppCard(
              child: Text(l[K.famOnlyAdminsInvite],
                  style: Theme.of(context).textTheme.bodySmall))
        else ...[
          // F-108: a pending member with no invitation is where 6 of 8
          // families stopped — its card carries the one move left.
          if (_settings.inviteLinkEnabled)
            ..._members
                .where((m) =>
                    m.isPendingMember && _invitationFor(m) == null)
                .map((m) => _uninvitedCard(m, l)),
          ...pending.map((i) => _invitationCard(i, l, expired: false)),
          ...expired.map((i) => _invitationCard(i, l, expired: true)),
          if (_atFreeCap)
            // F-37: the cap notice plus the CTA that takes the admin to the
            // plan page. The CTA never carries a price or an external link —
            // it navigates, and the page decides what the CHANNEL may offer
            // (T-38).
            // U-49: the gate is a banner — the shared shape for "this is
            // why the form is not here", with the CTA as the banner's action.
            AppBanner(
              tone: context.tokens.info,
              icon: Icons.lock_outline,
              // U-57: the count is the live `free_caregivers`, never typed in.
              message: l.format(K.famFreeCapNotice, [
                _settings.freeCaregivers,
                l.ordinal(_settings.freeCaregivers + 1),
              ]),
              actionLabel:
                  widget.onOpenPlan == null ? null : l[K.famSeePremium],
              actionIcon:
                  widget.onOpenPlan == null ? null : Icons.auto_awesome,
              onAction: widget.onOpenPlan == null
                  ? null
                  : () => _goToPremium('extra-caregiver'),
            )
          else if (_seatsTaken < _settings.maxCaregivers)
            AppCard(child: _inviteForm(l))
          else if (pending.isEmpty && expired.isEmpty)
            AppCard(
                child: Text(l.format(
                    K.famSeatsFull, [_settings.maxCaregivers]))),
        ],
      ],
    );
  }

  /// F-50: inviting a Visualizador — outside the caregiver seats, with its
  /// own caps. The e-mail is required: a viewer has no placeholder to plan
  /// for, so there is nothing to add "without an invitation".
  Widget _viewerSection(Localization l) {
    final theme = Theme.of(context);
    final now = DateTime.now().toUtc();
    final open =
        _invitations.where((i) => i.isViewer && !i.isExpired(now) && i.isPending(now));
    // F-91: an expired viewer invitation was filtered out entirely — no
    // "Reenviar", as if it had never been sent.
    final expiredViewers =
        _invitations.where((i) => i.isViewer && i.isExpired(now));
    final block = ViewerRules.inviteBlock(
      viewersTaken: _viewersTaken,
      isPremium: _isPremium,
      freeViewers: _settings.freeViewers,
      maxViewers: _settings.maxViewers,
    );
    final free = _settings.freeViewers;
    return Column(
      key: const ValueKey('viewer-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(l[KApp.viewerSection]),
        ...open.map((i) => _invitationCard(i, l, expired: false)),
        ...expiredViewers.map((i) => _invitationCard(i, l, expired: true)),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l[KApp.viewerInviteLead], style: theme.textTheme.bodySmall),
              const SizedBox(height: 12),
              if (block == ViewerInviteBlock.freeCap)
                AppBanner(
                  key: const ValueKey('viewer-free-cap'),
                  tone: context.tokens.info,
                  icon: Icons.lock_outline,
                  // U-57: the number is the live `free_viewers`.
                  message: l.format(
                      free == 1 ? KApp.viewerFreeCapOne : KApp.viewerFreeCapMany,
                      [free]),
                  actionLabel:
                      widget.onOpenPlan == null ? null : l[K.famSeePremium],
                  onAction: widget.onOpenPlan == null
                      ? null
                      : () => _goToPremium('extra-viewer'),
                )
              else if (block == ViewerInviteBlock.maxCap)
                Text(l.format(KApp.viewerMaxCap, [_settings.maxViewers]),
                    key: const ValueKey('viewer-max-cap'),
                    style: theme.textTheme.bodySmall)
              else ...[
                AppTextField(
                  key: const ValueKey('viewer-email'),
                  label: l[K.commonEmail],
                  hint: l[K.famInviteEmailPlaceholder],
                  controller: _viewerEmail,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  // A name or label never pushes the field past the screen
                  // (owner's validation, 25/09/2026: "Quem pagou" overflowed).
                  isExpanded: true,
                  key: const ValueKey('viewer-role'),
                  initialValue: _viewerRoleId == 0 ? null : _viewerRoleId,
                  decoration: InputDecoration(labelText: l[K.famRoleInFamily]),
                  items: [
                    for (final role in _roles)
                      DropdownMenuItem(
                        value: role.id,
                        child: Text(role.displayLabel(l.current)),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _viewerRoleId = value ?? 0),
                ),
                if (_viewerErrorKey != null) ...[
                  const SizedBox(height: 8),
                  Text(l[_viewerErrorKey!],
                      style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  key: const ValueKey('viewer-invite'),
                  onPressed: _sendingViewer ? null : () => _inviteViewer(l),
                  child: Text(_sendingViewer
                      ? l[K.famSending]
                      : l[KApp.viewerInviteButton]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _inviteViewer(Localization l) async {
    final email = _viewerEmail.text.trim();
    final errorKey = email.isEmpty
        ? KApp.viewerInviteNeedsEmail
        : InviteFormRules.validationErrorKey(
            fullName: 'viewer',
            email: email,
            myEmail: _me?.email,
            roleId: _viewerRoleId,
          );
    if (errorKey != null) {
      setState(() => _viewerErrorKey = errorKey);
      return;
    }
    setState(() {
      _sendingViewer = true;
      _viewerErrorKey = null;
    });
    try {
      final invitationId = await widget.dataSource
          .createViewerInvitation(email: email, roleId: _viewerRoleId);
      final mailed = await widget.dataSource.sendInvitationEmail(invitationId);
      if (!mounted) return;
      _viewerEmail.clear();
      setState(() {
        _viewerRoleId = 0;
        _sendingViewer = false;
      });
      showAppSnack(
          context, l[mailed ? KApp.viewerInviteSent : K.famInviteEmailFailed],
          type: mailed ? AppSnackType.success : AppSnackType.info);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sendingViewer = false);
      showAppSnack(context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  /// F-108: a pending member nobody invited yet — the U-47 shape (one
  /// primary, the rest behind ⋮), with "Compartilhar convite" as the primary.
  Widget _uninvitedCard(Member member, Localization l) {
    final theme = Theme.of(context);
    return Card(
      key: ValueKey('uninvited-${member.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                    child: Text(member.fullName,
                        style: theme.textTheme.titleSmall)),
                AppBadge(
                    text: l[KApp.famNoInviteBadge],
                    tone: context.tokens.warning),
              ],
            ),
            const SizedBox(height: 4),
            Text(_roleLabel(member.roleId, l.current),
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(l[KApp.famNoInviteHint], style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      key: ValueKey('share-invite-${member.id}'),
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: Text(l[KApp.famShareInvite]),
                      onPressed: () => _sharePending(member, l),
                    ),
                  ),
                ),
                PopupMenuButton<_MemberAction>(
                  key: ValueKey('uninvited-menu-${member.id}'),
                  tooltip: l[KApp.commonMoreActions],
                  icon: const Icon(Icons.more_vert),
                  onSelected: (_) => _invitePending(member, l),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _MemberAction.invite,
                      child: _menuRow(
                          Icons.mail_outline, l[KApp.famInviteByEmail]),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _invitationCard(FamilyInvitation invitation, Localization l,
      {required bool expired}) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // F-56: a placeholder's invitation says whose it is.
            if (_placeholderNameFor(invitation) case final name?)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(name, style: theme.textTheme.titleSmall),
              ),
            Row(
              children: [
                // F-108: a link has no address to show.
                Expanded(
                    child: Text(invitation.isLink
                        ? l[KApp.famInviteLinkLabel]
                        : invitation.email)),
                // U-29: a row's state is an AppBadge everywhere else in the
                // app — this was the one place it was still a grey text run.
                // F-101: the card used to read "Convite enviado" from the
                // row's mere existence, beside a toast saying the e-mail had
                // failed. The row knows now (`email_sent_at`).
                AppBadge(
                  text: expired
                      ? l[K.famInviteExpiredBadge]
                      : invitation.isLink
                          ? l[KApp.famInviteLinkBadge]
                          : invitation.emailUnsent
                              ? l[KApp.famInviteEmailUnsentBadge]
                              : l[K.famInviteSentBadge],
                  tone: expired || invitation.emailUnsent
                      ? context.tokens.warning
                      : context.tokens.info,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(_roleLabel(invitation.roleId, l.current),
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            if (expired)
              Text(l[K.famInviteExpiredHint], style: theme.textTheme.bodySmall)
            else if (invitation.isLink)
              // F-108: the risk the owner accepted, said where the link lives.
              Text(
                  l.format(KApp.famInviteLinkHint,
                      [l.formatDate(invitation.expiresAt.toLocal())]),
                  style: theme.textTheme.bodySmall)
            else if (invitation.emailUnsent)
              Text(l[KApp.famInviteEmailUnsentHint],
                  style: theme.textTheme.bodySmall)
            else
              Text(
                  l.format(K.famInviteValidUntil,
                      [l.formatDate(invitation.expiresAt.toLocal())]),
                  style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            // U-47: ONE primary per card and the rest behind ⋮. Five actions
            // in three button styles used to share a Wrap with no primary.
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      // F-62: no placeholder behind this invitation — offer
                      // one without touching the token. Expired or not: the
                      // placeholder outlives the link, and a resend afterwards
                      // carries it. It stays visible because it is the action
                      // that changes what the card IS.
                      if (invitation.profileId == null)
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.person_add_alt_1_outlined,
                              size: 18),
                          label: Text(l[KApp.famAttachInvite]),
                          onPressed: () => _attachPending(invitation, l),
                        ),
                      if (expired)
                        // F-101: no link left to share, so the one action
                        // makes a new one AND hands it to the share sheet —
                        // "Reenviar" alone re-sent an e-mail that had just
                        // gone unanswered for a week.
                        FilledButton.icon(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: Text(l[KApp.famShareAgain]),
                          onPressed: () => _resendAndShare(invitation, l),
                        )
                      else
                        // The native improvement over "copy and paste on
                        // WhatsApp" (F-63) is the primary.
                        FilledButton.icon(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: Text(l[KApp.commonShare]),
                          onPressed: () => _shareLink(invitation, l),
                        ),
                    ],
                  ),
                ),
                _invitationMenu(invitation, l, expired: expired),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// F-56: the name the admin gave a placeholder, for its invitation card.
  String? _placeholderNameFor(FamilyInvitation invitation) {
    final id = invitation.profileId;
    if (id == null) return null;
    for (final m in _members) {
      if (m.id == id) return m.fullName;
    }
    return null;
  }

  /// F-101: the picker speaks canonical names (built-ins) and `custom:<id>`
  /// keys (F-41); the form keeps the role ID the RPC wants.
  String? get _inviteRoleKey {
    if (_inviteRoleId == 0) return null;
    final role = _roles.where((r) => r.id == _inviteRoleId).firstOrNull;
    if (role == null) return null;
    if (role.isCustom) return 'custom:${role.id}';
    return RoleCatalog.find(role.roleName)?.canonicalName;
  }

  int _roleIdForPickerKey(String key) {
    if (key.startsWith('custom:')) return int.tryParse(key.substring(7)) ?? 0;
    for (final role in _roles) {
      if (!role.isCustom &&
          RoleCatalog.find(role.roleName)?.canonicalName == key) {
        return role.id;
      }
    }
    return 0;
  }

  Widget _inviteForm(Localization l) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.format(K.famInviteWhoHelps, [_settings.maxCaregivers]),
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        // F-56: the person first. The name is what the calendar shows from
        // today; the e-mail is optional — with it the invitation goes out
        // now, without it the admin plans alone and invites later.
        AppTextField(
          label: l[KApp.famInviteName],
          hint: l[KApp.famInviteNameHint],
          controller: _inviteName,
        ),
        const SizedBox(height: 12),
        if (_offersChildName) ...[
          AppTextField(
            key: const ValueKey('invite-child-name'),
            label: l[KApp.famInviteChildName],
            hint: l[KApp.famInviteChildHint],
            controller: _inviteChild,
            errorText: _inviteChildError,
          ),
          const SizedBox(height: 4),
          Text(l[KApp.famInviteChildHelp], style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
        ],
        AppTextField(
          label: l[K.commonEmail],
          hint: l[K.famInviteEmailPlaceholder],
          controller: _inviteEmail,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 4),
        // F-108: with the link on, a blank address still invites — the link
        // goes to the share sheet the moment the person is added.
        Text(
            l[_settings.inviteLinkEnabled
                ? KApp.famInviteEmailOptionalLink
                : KApp.famInviteEmailOptional],
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        // F-101: the sign-up's own picker (U-44) — the six common roles as
        // chips, the other built-ins and the family's custom roles behind
        // "Outro…". It replaced a 21-item dropdown in no clear order (Mãe,
        // Pai, Bisavô, Tio, Padrinho, Babá, Irmã…).
        Text(l[K.famRoleInFamily], style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        RolePicker(
          key: const ValueKey('invite-role'),
          selected: _inviteRoleKey,
          extras: [
            for (final role in _roles)
              if (role.isCustom)
                (key: 'custom:${role.id}', label: role.displayLabel(l.current)),
          ],
          onSelected: (key) =>
              setState(() => _inviteRoleId = _roleIdForPickerKey(key)),
        ),
        if (widget.onOpenCustomRoles != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onOpenCustomRoles,
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: Text(l[K.famCustomRolesLink]),
            ),
          ),
        if (_inviteErrorKey != null) ...[
          const SizedBox(height: 8),
          Text(l[_inviteErrorKey!],
              style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 12),
        // The button says what will happen: an invitation when there is an
        // address to send it to, a calendar entry otherwise.
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _inviteEmail,
          builder: (context, value, _) => FilledButton(
            onPressed: _sendingInvite ? null : () => _sendInvite(l),
            child: Text(_sendingInvite
                ? l[K.famSending]
                : value.text.trim().isEmpty
                    ? l[_settings.inviteLinkEnabled
                        ? KApp.famAddAndShare
                        : KApp.famAddWithoutInvite]
                    : l[K.famSendInvite]),
          ),
        ),
        if (!_settings.inviteLinkEnabled) ...[
          const SizedBox(height: 8),
          Text(l[K.famInviteWhatsapp], style: theme.textTheme.bodySmall),
        ],
      ],
    );
  }

  // ── S-11: deleting the whole family ──────────────────────────────────────

  /// F-50: a viewer is never a voter, a successor or the last member.
  List<LifecycleMember> get _lifecycleMembers => _members
      .map((m) => LifecycleMember(
          id: m.id,
          isActiveMember: m.isActiveMember && !m.isViewer,
          isAdmin: m.isAdmin))
      .toList();

  List<DeletionVote> get _votes =>
      (_deletion?.responses ?? const [])
          .map((r) => DeletionVote(profileId: r.profileId, agreed: r.agreed))
          .toList();

  bool get _allAgreed {
    final deletion = _deletion;
    if (deletion == null) return false;
    return FamilyLifecycleRules.allAgreed(
      members: _lifecycleMembers,
      requesterProfileId: deletion.request.requestedBy,
      votes: _votes,
    );
  }

  Future<void> _runDeletionAction(
    Localization l, {
    required Future<void> Function() action,
    required bool sudo,
    String? successKey,
  }) async {
    if (_deletionBusy) return;
    setState(() => _deletionBusy = true);
    try {
      final ran = sudo
          ? await runWithSudo(
              context: context, sudo: widget.sudo, action: action)
          : await action().then((_) => true);
      if (!mounted) return;
      setState(() {
        _deletionBusy = false;
        _confirmingExecute = false;
      });
      if (!ran) return;
      if (successKey != null) showAppSnack(context, l[successKey]);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _deletionBusy = false);
      showAppSnack(
          context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  Future<void> _executeNow(Localization l) async {
    if (_deletionBusy) return;
    setState(() => _deletionBusy = true);
    try {
      final ran = await runWithSudo(
        context: context,
        sudo: widget.sudo,
        action: widget.dataSource.executeFamilyDeletion,
      );
      if (!mounted) return;
      if (!ran) {
        setState(() => _deletionBusy = false);
        return;
      }
      // Best-effort: the row is already scheduled for now, so the cron would
      // finish the job anyway — this just makes it immediate.
      await widget.dataSource.purgeNow();
      // Every session ends here, including this one: the family is gone.
      await widget.onFamilyDeleted?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _deletionBusy = false);
      showAppSnack(
          context, translateSaveError(e.toString(), l[K.errSaveFailed], l),
          type: AppSnackType.error);
    }
  }

  /// A gate CTA was tapped: record the intent signal (T-37, one event family
  /// distinguished by `gate`) and open the plan page. Never a price and never
  /// an external link — what may be OFFERED is that page's call, and it
  /// depends on the channel.
  void _goToPremium(String gate) {
    widget.analytics?.trackEvent(AnalyticsEvents.premiumGateClick, props: {'gate': gate});
    widget.onOpenPlan?.call();
  }

  // ── U-35: the rows to the sub-pages. Same shape as the member cards (a
  // `Card` around a `ListTile`, chevron trailing), so the roster reads as one
  // list of things that open; the subtitle is the page's state, so the reader
  // learns it without the tap.

  Widget _navRow({
    required Key key,
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        key: key,
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          onTap: onTap,
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
        ),
      );

  /// F-55 *Criança*, subtitled with the name(s) — or that there is none yet.
  Widget _childrenRow(Localization l, List<Child> children) => _navRow(
        key: const ValueKey('family-children-row'),
        icon: Icons.child_care_outlined,
        title: l[KApp.famChildRow],
        subtitle: ChildRules.joinNames(
                [for (final c in children) c.firstName],
                and: l[KApp.childAnd]) ??
            l[KApp.famChildRowEmpty],
        onTap: widget.onOpenChildren!,
      );

  /// *Plano e pagamento*, subtitled with the plan's state — from the SAME
  /// snapshot the plan page reads, so the two never disagree.
  Widget _planRow(Localization l) {
    final row = describePlanRow(
      plan: _planStatus,
      currentPeriodEndUtc: _subscription?.currentPeriodEnd,
      nowUtc: DateTime.now().toUtc(),
    );
    final subtitle = switch (row.kind) {
      PlanRowKind.trial => l.format(
          row.trialDaysLeft == 1
              ? KApp.famPlanRowTrialOne
              : KApp.famPlanRowTrialMany,
          [row.trialDaysLeft]),
      PlanRowKind.premiumUntil => l.format(KApp.famPlanRowPremiumUntil,
          [l.formatDate(row.untilUtc!.toLocal())]),
      PlanRowKind.premium => l[KApp.famPlanRowPremium],
      PlanRowKind.free => l[KApp.famPlanRowFree],
    };
    return _navRow(
      key: const ValueKey('family-plan-row'),
      icon: Icons.workspace_premium_outlined,
      title: l[KApp.famPlanRow],
      subtitle: subtitle,
      onTap: widget.onOpenPlan!,
    );
  }

  /// *Modo administrador*, subtitled on/off — read live, the mode is a
  /// `Listenable` and the shell banner may turn it off under this page.
  Widget _adminModeRow(Localization l) => ListenableBuilder(
        listenable: widget.adminMode,
        builder: (context, _) => _navRow(
          key: const ValueKey('family-admin-mode-row'),
          icon: widget.adminMode.isActive
              ? Icons.shield
              : Icons.shield_outlined,
          title: l[KApp.famAdminRow],
          subtitle: l[widget.adminMode.isActive
              ? KApp.famAdminRowOn
              : KApp.famAdminRowOff],
          onTap: widget.onOpenAdminMode!,
        ),
      );

  /// *Excluir família* — the row is plain on purpose, and says nothing more:
  /// the danger tone and the consequences belong to the zone it opens, and a
  /// red warning at the end of every roster visit is the thing U-35 exists to
  /// remove.
  Widget _deletionRow(Localization l) => _navRow(
        key: const ValueKey('family-delete-row'),
        icon: Icons.delete_outline,
        title: l[K.famDelReqTitle],
        onTap: widget.onOpenDeletion!,
      );

  Widget _deletionPendingPanel(
      Localization l, PendingFamilyDeletion deletion) {
    final theme = Theme.of(context);
    final request = deletion.request;
    final iAmRequester = request.requestedBy == _me?.id;
    final allAgreed = _allAgreed;
    final myVote =
        _me == null ? null : FamilyLifecycleRules.voteOf(_votes, _me!.id);
    final requesterName = _members
            .where((m) => m.id == request.requestedBy)
            .map((m) => m.fullName)
            .firstOrNull ??
        l[K.famRequesterFallback];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(l[K.famDelTitle]),
        if (allAgreed) ...[
          Text(l.format(K.famDelAllAgreed,
              [l.formatDate(request.scheduledFor.toLocal())])),
          const SizedBox(height: 4),
          Text(_isAdmin ? l[K.famDelAllAgreedAdmin] : l[K.famDelAllAgreedMember],
              style: theme.textTheme.bodySmall),
        ] else
          Text(l.format(K.famDelRequested, [
            requesterName,
            l.formatDateShort(request.requestedAt.toLocal()),
            l.formatDate(request.scheduledFor.toLocal()),
          ])),
        const SizedBox(height: 12),
        // U-29: AppBulletList instead of hand-glued `•` — a wrapping notice
        // keeps its second line under the text, which is why the component
        // exists (the danger zones already learned this).
        AppBulletList(items: [
          for (final consequence in [
            K.famDelConsequenceSilence,
            K.famDelConsequenceUnanimity,
            K.famDelConsequenceBlocked,
            K.famDelConsequenceExport,
          ])
            l[consequence],
        ]),
        const SizedBox(height: 12),
        // Who said what — an absent row reads "aguardando", never "concordou".
        // U-49: a row per voter with the answer as a badge (success / danger /
        // neutral), instead of "Nome — aguardando" in prose.
        for (final voter in FamilyLifecycleRules.voters(
            _lifecycleMembers, request.requestedBy))
          AppListRow(
            label: _members
                    .where((m) => m.id == voter.id)
                    .map((m) => m.fullName)
                    .firstOrNull ??
                '',
            valueWidget: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: switch (FamilyLifecycleRules.voteOf(_votes, voter.id)) {
                true => AppBadge(
                    text: l[K.famDelVoteAgreed],
                    tone: context.tokens.success),
                false => AppBadge(
                    text: l[K.famDelVoteRefused],
                    tone: context.tokens.danger),
                null => AppBadge(
                    text: l[K.famDelVoteWaiting],
                    tone: context.tokens.neutral),
              },
            ),
          ),
        const SizedBox(height: 12),
        // F-91: a viewer follows the plan and has no vote (F-50) — the server
        // refuses it; the panel is read-only for them.
        if (_me?.isViewer == true)
          Text(l[KApp.viewerDeletionNoVote],
              key: const ValueKey('deletion-viewer-readonly'),
              style: theme.textTheme.bodySmall)
        else if (iAmRequester)
          OutlinedButton(
            onPressed: _deletionBusy
                ? null
                : () => _runDeletionAction(
                      l,
                      sudo: true,
                      successKey: K.famToastWithdrawn,
                      action: () async {
                        await widget.dataSource.withdrawFamilyDeletion();
                        await widget.dataSource
                            .sendAccountEmail('family_deletion_withdrawn');
                      },
                    ),
            child: Text(l[K.famDelWithdraw]),
          )
        else ...[
          // Refusing is NOT sudo-gated: it is the safe answer, and putting a
          // password in front of "keep my family" would be backwards.
          OutlinedButton(
            onPressed: _deletionBusy
                ? null
                : () => _runDeletionAction(
                      l,
                      sudo: false,
                      successKey: K.famToastRefused,
                      action: () async {
                        await widget.dataSource.respondFamilyDeletion(false);
                        await widget.dataSource
                            .sendAccountEmail('family_deletion_refused');
                      },
                    ),
            child: Text(l[K.famDelRefuseKeep]),
          ),
          const SizedBox(height: 8),
          if (myVote == true)
            TextButton(
              onPressed: _deletionBusy
                  ? null
                  : () => _runDeletionAction(
                        l,
                        sudo: false,
                        successKey: K.famToastAgreementUndone,
                        // A null answer REMOVES the row — back to waiting,
                        // which is not the same as refusing.
                        action: () =>
                            widget.dataSource.respondFamilyDeletion(null),
                      ),
              child: Text(l[K.famDelUndoAgreement]),
            )
          else
            TextButton(
              onPressed: _deletionBusy
                  ? null
                  : () => _runDeletionAction(
                        l,
                        sudo: false,
                        successKey: K.famToastAgreed,
                        action: () =>
                            widget.dataSource.respondFamilyDeletion(true),
                      ),
              child: Text(l[K.famDelAgree]),
            ),
        ],
        if (FamilyLifecycleRules.canExecuteNow(
            isAdmin: _isAdmin, allAgreed: allAgreed)) ...[
          const SizedBox(height: 12),
          if (!_confirmingExecute)
            OutlinedButton.icon(
              onPressed: () => setState(() => _confirmingExecute = true),
              icon: const Icon(Icons.delete_outline),
              label: Text(l[K.famDelExecuteNowOpen]),
            )
          else ...[
            Text(l[K.famDelExecuteConfirmText],
                style: TextStyle(color: theme.colorScheme.error)),
            const SizedBox(height: 8),
            // U-29: "Excluir agora" is the most destructive tap in the app —
            // it takes the danger tone, not the brand one.
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: context.tokens.danger.solid,
                  foregroundColor: context.tokens.danger.onSolid),
              onPressed: _deletionBusy ? null : () => _executeNow(l),
              child: Text(l[K.famDelExecuteNow]),
            ),
            TextButton(
              onPressed: () => setState(() => _confirmingExecute = false),
              child: Text(l[K.famDelBack]),
            ),
          ],
        ],
      ],
    );
  }

}

/// U-47: what a pending member's ⋮ offers.
enum _MemberAction { share, invite, remove, promote, removeViewer }

/// U-47: what an invitation card's ⋮ offers.
enum _InvitationAction { copyLink, resend, addEmail, revoke, help }

/// F-62: the one question an admin answers to give a legacy invitation its
/// placeholder — the name. E-mail and role are already the invitation's; the
/// sheet hands the name back and the page attaches the placeholder to THAT
/// invitation, token untouched.
class _AttachPendingSheet extends StatefulWidget {
  final String title;

  const _AttachPendingSheet({required this.title});

  @override
  State<_AttachPendingSheet> createState() => _AttachPendingSheetState();
}

class _AttachPendingSheetState extends State<_AttachPendingSheet> {
  final _name = TextEditingController();
  String? _errorKey;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final errorKey = InviteFormRules.nameErrorKey(_name.text);
    if (errorKey != null) {
      setState(() => _errorKey = errorKey);
      return;
    }
    Navigator.of(context).pop(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    // U-49: the shared frame — title, hint, the action pair pinned and the
    // keyboard inset handled once. The field's error stays on the field.
    return AppSheetFrame(
      title: widget.title,
      subtitle: l[KApp.famAttachHint],
      primaryLabel: l[KApp.famAttachInvite],
      onPrimary: _submit,
      secondaryLabel: l[K.commonCancel],
      onSecondary: () => Navigator.of(context).pop(),
      children: [
        AppTextField(
          label: l[KApp.famInviteName],
          hint: l[KApp.famInviteNameHint],
          controller: _name,
          maxLength: RegisterRules.maxNameLength,
          errorText: _errorKey == null ? null : l[_errorKey!],
          autofocus: true,
          onSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}

/// F-56: the one question an admin answers to invite a placeholder — the
/// address. Name and role are already the member's; the sheet hands the
/// e-mail back and the page issues the invitation FOR that profile.
class _InvitePendingSheet extends StatefulWidget {
  final String title;
  final String? myEmail;

  const _InvitePendingSheet({required this.title, required this.myEmail});

  @override
  State<_InvitePendingSheet> createState() => _InvitePendingSheetState();
}

class _InvitePendingSheetState extends State<_InvitePendingSheet> {
  final _email = TextEditingController();
  String? _errorKey;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final clean = _email.text.trim();
    final errorKey = clean.isEmpty
        ? K.famErrInvalidEmail
        : InviteFormRules.emailErrorKey(email: clean, myEmail: widget.myEmail);
    if (errorKey != null) {
      setState(() => _errorKey = errorKey);
      return;
    }
    Navigator.of(context).pop(clean);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    // U-49: same frame as the attach sheet above.
    return AppSheetFrame(
      title: widget.title,
      primaryLabel: l[K.famSendInvite],
      onPrimary: _submit,
      secondaryLabel: l[K.commonCancel],
      onSecondary: () => Navigator.of(context).pop(),
      children: [
        AppTextField(
          label: l[K.commonEmail],
          hint: l[K.famInviteEmailPlaceholder],
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          errorText: _errorKey == null ? null : l[_errorKey!],
          autofocus: true,
          onSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}
