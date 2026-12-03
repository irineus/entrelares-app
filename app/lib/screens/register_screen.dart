import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import '../widgets/ui/ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:entrelares_db_contracts/models/invite_info.dart';
import '../services/analytics_service.dart';
import '../services/custody_data_source.dart';
import '../services/install_referrer.dart';
import '../widgets/resend_confirmation_button.dart';
import '../widgets/app_l10n.dart';
import '../widgets/consent_row.dart';
import '../widgets/google_sign_in_button.dart';
import '../widgets/invite_preview_view.dart';
import '../deep_link_urls.dart';
import '../widgets/role_picker.dart';

/// `/register` — port of `Register.razor`.
///
/// One screen, two branches, and the branch is decided by ONE thing: whether
/// the URL carried an `invite` token.
///
/// * **Founder** — names the family, picks a role, and ends on "confirm your
///   e-mail": GoTrue will not let them in until the link is clicked. The family
///   and the profile are created by the `handle_new_user` trigger in a single
///   transaction, so there is no half-created account to clean up. Since U-44
///   in two steps — the account first, then the family and the role.
/// * **Invitee** (U-17) — auto-confirmed by the `register-invitee` Edge
///   Function, so the screen signs them in and lands them on the calendar. The
///   e-mail is read-only (the invitation names it, and the trigger refuses a
///   mismatch), and there is no family/role to choose: the invitation carries
///   both.
///
/// The S-15 consent is ONE checkbox covering policy, terms and the
/// path-specific declaration (A-1.1 decided the form) — and the declaration
/// text differs per branch, which is exactly why [ConsentDeclarations] is
/// shared with the re-consent gate.
class RegisterScreen extends StatefulWidget {
  /// The token from `/register?invite=…`, when this visitor arrived through an
  /// invitation (App Link or a pasted link).
  final String? inviteToken;

  /// F-113 — the e-mail's "Não quero participar" link (`decline=1`): the page
  /// opens on the question instead of the preview.
  final bool declineRequested;

  final CustodyDataSource dataSource;

  /// T-37 — optional: the sign-up funnel is instrumentation, never a step.
  final AnalyticsService? analytics;

  /// Signs the freshly created invitee in — the founder never reaches it.
  final Future<void> Function(String email, String password) onSignIn;

  final VoidCallback onBackToLogin;

  /// F-87: re-sends the confirmation e-mail from the sign-up's last screen.
  final Future<void> Function(String email)? onResendConfirmation;

  /// F-57 — the Google door on BOTH branches. Consent is NOT collected here
  /// for that path: the redirect leaves this form behind, and the onboarding
  /// screen collects it where the profile is actually created (S-13). The
  /// invite branch hands its token over so `main.dart` can stash it across
  /// the browser round-trip. Null keeps the screen pre-F-57.
  final Future<bool>? googleEnabled;
  final Future<void> Function({String? inviteToken})? onSignInWithGoogle;

  /// F-71 — where the web's GIS button delivers its ID token (native flow),
  /// with this screen's invitation, if any.
  final Future<void> Function(String idToken, {String? inviteToken})?
      onGoogleIdToken;

  /// U-58 — the invitation was claimed: `main.dart` raises the welcome the
  /// calendar shows before the tour. Called before the sign-in that lands.
  final void Function(InviteInfo invite)? onInviteeJoined;

  /// F-80 — the referral code the sign-up link carried (`?ref=`), already
  /// shaped by [ReferralRules.parseCode]; null for almost everyone. Read by
  /// `main.dart` from the boot URL, never from analytics. It reaches the
  /// server ONLY on the founder branch and only when `referral_enabled`
  /// answered true — dark, nothing leaves.
  final String? referralCode;

  /// F-80 PR 2 — the Android door: the code the Play install carried, read
  /// through the Install Referrer API. Non-null only on an Android build
  /// (`main.dart`), and asked only on the founder branch, with no `?ref=`
  /// code, AFTER `referral_enabled` answered true — dark, nothing is read.
  /// Read before the sign-up because the e-mail founder has no session until
  /// the address is confirmed; the code rides in the sign-up metadata with
  /// `referral_channel: 'android'`, which the PR 1 triggers accept.
  final InstallReferrer? installReferrer;

  /// T-101 — where a WEB founder came from, read by `main.dart` from the boot
  /// URL (`/register?src=…&cmp=…`, or `?ref=`) through
  /// [AcquisitionRules.fromUri]. Null on Android — there the source is the
  /// Install Referrer's ([installReferrer]) — and on a web boot that did not
  /// open `/register`, which is `organic`.
  final Acquisition? acquisition;

  const RegisterScreen({
    this.analytics,
    this.onInviteeJoined,
    super.key,
    required this.dataSource,
    required this.onSignIn,
    required this.onBackToLogin,
    this.onResendConfirmation,
    this.googleEnabled,
    this.onSignInWithGoogle,
    this.onGoogleIdToken,
    this.inviteToken,
    this.declineRequested = false,
    this.referralCode,
    this.installReferrer,
    this.acquisition,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _familyName = TextEditingController();

  /// U-61: the child's first name, OPTIONAL — the one child datum the policy
  /// allows (S-15) and the field F-55's Crianças page keeps.
  final _childName = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();

  String? _role;
  bool _acceptedTerms = false;
  bool _obscured = true;

  bool _loadingInvite = false;
  bool _inviteInvalid = false;

  /// F-88: the invitation could not be checked (no answer) — retry, never
  /// "inválido".
  bool _inviteUnreachable = false;

  /// F-88: the invitation was already accepted — "é só entrar".
  bool _inviteAccepted = false;
  InviteInfo? _invite;

  bool _busy = false;
  bool _signUpDone = false;

  /// The catalog KEY of the current error, so a language switch re-renders it.
  String? _errorKey;

  /// U-64 — the account step's errors, each on its own field and all at once,
  /// instead of the first one as a sentence under the button.
  Map<AccountField, String> _fieldErrors = const {};

  /// A message the SERVER wrote (the Edge Function's PT-BR text) — shown
  /// verbatim instead of a key, never collapsed into a generic sentence.
  String? _errorText;

  /// S-11: set while the visitor is being asked to confirm leaving another
  /// family behind.
  bool _migrationWarning = false;
  String? _migrationFamilyName;

  /// U-44 — the founder answers in two steps: 0 is the account (who you are),
  /// 1 is the family (what you are creating). The invitee has no second step
  /// — the invitation carries family and role — and never reads this.
  int _step = 0;
  static const int _stepCount = 2;

  /// The step change is counted once per visit: going back and forth is the
  /// same person reaching the family step, not two.
  bool _familyStepTracked = false;

  bool get _isInvited => _invite != null;

  /// U-69 — the warm page a caregiver invitation for a pending member opens
  /// on, before any field. Null for every other invitation (and on any
  /// failure): the form then shows exactly as before.
  InvitationPreview? _preview;

  /// U-69 — which face of the preview is up: the page itself, the calm
  /// "Agora não" line, or neither (the form, after "Aceitar e entrar"). Not a
  /// URL, like U-44's steps: the system back on the form returns here.
  bool _previewOpen = false;
  bool _previewLater = false;

  /// F-113 — the invitee's "no": the question is up ([_declineAsk]), the call
  /// is running or failed, and, once it went through, the inviter's first name
  /// for the calm line ([_declinedBy]). [_declinedBefore] is a link opened
  /// again after a decline: the calm page with "peça um novo convite a Ana".
  bool _declineAsk = false;
  bool _declineBusy = false;
  bool _declineFailed = false;
  String? _declinedBy;
  String? _declinedBefore;

  /// F-80 — the code to send with the founder's sign-up, resolved once: the
  /// flag is asked first and the code (the link's, or the Install Referrer's
  /// on Android) only counts when it answered "on". Null means there was
  /// nothing to ask; a slow or failed answer is "no code".
  Future<String?>? _referralCode;

  /// The server's word for where [_referralCode] came from.
  String _referralChannel = ReferralRules.channel(isWeb: kIsWeb);

  bool get _onFamilyStep => !_isInvited && _step == 1;

  /// T-101 — where this founder came from, resolved once at mount: the web
  /// link's verdict, or the Android install's. Null where there is nothing to
  /// say (an invitee, a host with neither door).
  Future<Acquisition?>? _acquisition;

  @override
  void initState() {
    super.initState();
    final token = widget.inviteToken;
    final invited = token != null && token.trim().isNotEmpty;
    if (invited) {
      _loadingInvite = true;
      _resolveInvite(token.trim());
    }
    if (!invited) {
      _referralCode = _resolveReferral();
      _acquisition = _resolveAcquisition();
    }
  }

  /// T-101 — on the web the boot URL decided ([RegisterScreen.acquisition];
  /// none is `organic`); on Android the Install Referrer decides, read for
  /// every founder whatever `feature.referral` says. Never throws.
  Future<Acquisition?>? _resolveAcquisition() {
    if (kIsWeb) return Future.value(widget.acquisition ?? Acquisition.organic);
    // A referral code in hand wins without asking Play (the precedence).
    if (widget.referralCode != null) return Future.value(Acquisition.referral);
    final link = widget.acquisition;
    if (link != null) return Future.value(link);
    final install = widget.installReferrer;
    if (install == null) return null;
    return install.acquisition();
  }

  /// The source to send with the sign-up — a slow answer is no answer (the
  /// server then records `organic`); a sign-up never waits on it.
  Future<Acquisition?> _acquisitionToSend() async {
    final pending = _acquisition;
    if (pending == null) return null;
    try {
      return await pending.timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  /// F-80 — null when there is nothing to ask (no `?ref=` code and no
  /// Install Referrer reader); otherwise the flag first, then the code.
  Future<String?>? _resolveReferral() {
    final linkCode = widget.referralCode;
    final install = widget.installReferrer;
    if (linkCode == null && install == null) return null;
    if (linkCode == null) {
      _referralChannel = ReferralRules.channel(isWeb: false);
    }
    return () async {
      try {
        if (!await widget.dataSource.fetchReferralEnabled()) return null;
        return linkCode ?? await install!.code();
      } catch (_) {
        return null;
      }
    }();
  }

  @override
  void dispose() {
    _fullName.dispose();
    _email.dispose();
    _familyName.dispose();
    _childName.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _resolveInvite(String token) async {
    InviteInfo? info;
    try {
      info = await widget.dataSource.fetchInviteInfo(token);
    } on InviteUnreachable {
      if (!mounted) return;
      setState(() {
        _loadingInvite = false;
        _inviteUnreachable = true;
      });
      return;
    }
    // F-88: an unusable token is told apart only when it was ACCEPTED.
    // F-113: or DECLINED — the calm page, never "inválido".
    final status =
        info == null ? await widget.dataSource.fetchInviteTokenStatus(token) : null;
    final accepted = status == 'accepted';
    final declinedBefore = status == 'declined'
        ? (await widget.dataSource.fetchDeclinedInviter(token) ?? '')
        : null;
    // U-69: only a caregiver invitation for a pending member has a preview
    // (`bindsAddress` is exactly the viewer and the legacy ones); the server
    // refuses the rest anyway, so this only saves the round trip.
    final preview = info != null && !info.bindsAddress
        ? await widget.dataSource.fetchInvitationPreview(token)
        : null;
    if (!mounted) return;
    setState(() {
      _loadingInvite = false;
      _inviteUnreachable = false;
      _inviteAccepted = accepted;
      if (info == null) {
        _declinedBefore = declinedBefore;
        _inviteInvalid = declinedBefore == null;
        return;
      }
      _invite = info;
      _preview = preview;
      _previewOpen = preview != null;
      // F-113: the e-mail's decline link opens on the question — only for an
      // invitation the invitee can decline (the ones with a preview).
      _declineAsk = preview != null && widget.declineRequested;
      // The invitation's address, when it has one. F-108: a caregiver
      // invitation for a pending member takes another address too (it then
      // confirms first); a viewer's or a legacy one still refuses any other.
      _email.text = info.invitedEmail;
      // F-56: the name the admin gave the placeholder is a suggestion — the
      // person's own typing wins, at sign-up and forever after.
      final suggested = info.inviteeName?.trim() ?? '';
      if (_fullName.text.trim().isEmpty && suggested.isNotEmpty) {
        _fullName.text = suggested;
      }
    });
    if (preview != null) {
      // T-76: an impression once per app session, where the answer is known.
      unawaited(widget.analytics?.trackEventOnce(
          AnalyticsEvents.invitePreviewView,
          props: {'channel': InvitePreviewRules.channelProp(isWeb: kIsWeb)}));
    }
  }

  /// U-69 — "Aceitar e entrar": the existing invitee form, Google first.
  void _acceptPreview() {
    unawaited(widget.analytics?.trackEvent(AnalyticsEvents.invitePreviewAccept,
        props: {'channel': InvitePreviewRules.channelProp(isWeb: kIsWeb)}));
    setState(() {
      _previewOpen = false;
      _previewLater = false;
    });
  }

  /// U-69 — back to the page from the form (system back) or from "Agora não".
  /// F-113: and from the decline question.
  void _backToPreview() => setState(() {
        _previewOpen = true;
        _previewLater = false;
        _declineAsk = false;
        _declineFailed = false;
      });

  /// F-113 — "Não quero participar" on the page: the question, nothing more.
  void _askDecline() => setState(() {
        _declineAsk = true;
        _declineFailed = false;
      });

  /// F-113 — the confirmed "no". The server closes the invitation and tells
  /// the inviter; a token that stopped being open meanwhile reads as invalid.
  Future<void> _confirmDecline() async {
    final token = widget.inviteToken?.trim();
    if (token == null || _declineBusy) return;
    setState(() {
      _declineBusy = true;
      _declineFailed = false;
    });
    String? inviter;
    try {
      inviter = await widget.dataSource.declineInvitation(token);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _declineBusy = false;
        _declineFailed = true;
      });
      return;
    }
    if (!mounted) return;
    if (inviter != null) {
      unawaited(widget.analytics?.trackEvent(
          AnalyticsEvents.invitePreviewDecline,
          props: {'channel': InvitePreviewRules.channelProp(isWeb: kIsWeb)}));
    }
    setState(() {
      _declineBusy = false;
      _declineAsk = false;
      if (inviter == null) {
        _inviteInvalid = true;
      } else {
        _declinedBy = inviter;
      }
    });
  }

  void _openInvitedPage() => _openWebPage(
      DeepLinkUrls.invitedPage(AppL10n.of(context).l.current));

  Future<void> _submit() async {
    if (_busy) return;
    final l = AppL10n.of(context).l;

    final errorKey = RegisterRules.validationErrorKey(
      fullName: _fullName.text,
      email: _email.text,
      familyName: _familyName.text,
      role: _role,
      password: _password.text,
      confirmPassword: _confirmPassword.text,
      acceptedTerms: _acceptedTerms,
      isInvited: _isInvited,
    );
    if (errorKey != null) {
      setState(() {
        _errorKey = errorKey;
        _errorText = null;
        _fieldErrors = RegisterRules.accountStepFieldErrors(
          fullName: _fullName.text,
          email: _email.text,
          password: _password.text,
          confirmPassword: _confirmPassword.text,
        );
        _returnToAccountStepFor(errorKey);
      });
      return;
    }

    setState(() {
      _busy = true;
      _errorKey = null;
      _errorText = null;
      _fieldErrors = const {};
    });

    // T-37: funnel entry — the sign-up TYPE and nothing else.
    widget.analytics?.trackEvent(AnalyticsEvents.signupStarted,
        props: {'type': _isInvited ? 'invitee' : 'founder'});

    if (_isInvited) {
      await _submitInvite(confirmMigration: false, l: l);
    } else {
      await _submitFounder(l);
    }
  }

  /// F-80 — the code to send with the founder's sign-up, or null: only when
  /// one came in AND the server said the module is on. A slow or failed
  /// answer is "off" — the sign-up never waits on a referral.
  Future<String?> _referralToSend() async {
    final pending = _referralCode;
    if (pending == null) return null;
    try {
      return await pending.timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  Future<void> _submitFounder(Localization l) async {
    // U-61: an optional field, validated only when filled — the RPC's own
    // sentence, on this step, before anything reaches the server.
    final childName = ChildRules.normalize(_childName.text);
    final childError =
        childName.isEmpty ? null : ChildRules.validateName(childName);
    if (childError != null) {
      setState(() {
        _busy = false;
        _errorKey = null;
        _errorText = childError;
      });
      return;
    }
    try {
      final referral = await _referralToSend();
      final acquisition = await _acquisitionToSend();
      await widget.dataSource.signUpFounder(
        email: _email.text.trim(),
        password: _password.text,
        fullName: _fullName.text.trim(),
        role: _role!,
        familyName: _familyName.text.trim(),
        languageCode: l.current.code,
        referralCode: referral,
        referralChannel: referral == null ? null : _referralChannel,
        acquisition: acquisition,
        childFirstName: childName.isEmpty ? null : childName,
      );
      if (!mounted) return;
      // T-37: a founder created a new family (activation funnel). U-61:
      // whether the child was named — never the name.
      widget.analytics?.trackEvent(AnalyticsEvents.familyCreated,
          props: {'child': childName.isEmpty ? 'none' : 'named'});
      // F-80: the account was created carrying a referral (the server
      // attributed it in the same transaction). The channel, never the code.
      if (referral != null) {
        widget.analytics?.trackEvent(AnalyticsEvents.referralSignup,
            props: {'channel': _referralChannel});
      }
      // The account exists but is unusable until the e-mail is confirmed —
      // this screen is the end of the founder's flow, not a step in it.
      setState(() {
        _busy = false;
        _signUpDone = true;
      });
    } on SignUpFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorKey = e.errorKey;
        _returnToAccountStepFor(e.errorKey);
      });
    }
  }

  /// U-44 — "Continuar": the account step's own checks, and only those.
  void _continueToFamily() {
    final errors = RegisterRules.accountStepFieldErrors(
      fullName: _fullName.text,
      email: _email.text,
      password: _password.text,
      confirmPassword: _confirmPassword.text,
    );
    setState(() {
      _fieldErrors = errors;
      _errorKey = null;
      _errorText = null;
      if (errors.isEmpty) _step = 1;
    });
    if (errors.isEmpty && !_familyStepTracked) {
      _familyStepTracked = true;
      // T-37: where the founder funnel loses people between the two steps —
      // the step's NAME, nothing typed on it.
      widget.analytics
          ?.trackEvent(AnalyticsEvents.signupStep, props: {'step': 'family'});
    }
  }

  void _backToAccount() => setState(() {
        _step = 0;
        _errorKey = null;
        _errorText = null;
      });

  /// U-44 — an error about the address or the password (a local check, or
  /// GoTrue refusing it after the submit) is fixed on the first step, so the
  /// person is taken to it with the sentence, instead of being shown a
  /// sentence about a field that is not on screen. Called inside `setState`.
  void _returnToAccountStepFor(String errorKey) {
    if (!_isInvited && RegisterRules.accountStepErrorKeys.contains(errorKey)) {
      _step = 0;
    }
    // U-64: an error that belongs to a field is said ON the field — a GoTrue
    // refusal of the address on the e-mail, a short password on the password
    // — and the sentence under the button goes.
    final field = RegisterRules.accountFieldFor(errorKey);
    if (field != null) {
      _errorKey = null;
      _fieldErrors = {..._fieldErrors, field: errorKey};
    }
  }

  String? _fieldError(Localization l, AccountField field) {
    final key = _fieldErrors[field];
    return key == null ? null : l[key];
  }

  /// Typing in a field answers its error; the others stay until the next try.
  void _clearFieldError(AccountField field) {
    if (!_fieldErrors.containsKey(field)) return;
    setState(() => _fieldErrors = {..._fieldErrors}..remove(field));
  }

  Future<void> _submitInvite(
      {required bool confirmMigration, required Localization l}) async {
    final invite = _invite;
    if (invite != null &&
        !invite.bindsAddress &&
        RegisterRules.inviteeNeedsConfirmation(
            typedEmail: _email.text, invitedEmail: invite.invitedEmail)) {
      await _signUpInviteeWithConfirmation(l);
      return;
    }
    final result = await widget.dataSource.registerInvitee(
      token: widget.inviteToken!.trim(),
      fullName: _fullName.text.trim(),
      password: _password.text,
      confirmMigration: confirmMigration,
    );
    if (!mounted) return;

    switch (result) {
      case InviteeRegistered():
        // T-37: viral loop closed — an invited caregiver joined a family.
        widget.analytics?.trackEvent(AnalyticsEvents.inviteeJoined);
        final invite = _invite;
        if (invite != null) widget.onInviteeJoined?.call(invite);
        // U-17: already confirmed — sign in and let the router land them.
        try {
          await widget.onSignIn(_email.text.trim(), _password.text);
        } catch (_) {
          // The account exists; only the automatic sign-in failed. Send them
          // to the login screen rather than leaving them on a dead form.
          if (mounted) widget.onBackToLogin();
        }
      case InviteeNeedsMigration(:final previousFamilyName):
        setState(() {
          _busy = false;
          _migrationWarning = true;
          _migrationFamilyName = previousFamilyName;
          _errorKey = null;
          _errorText = null;
        });
      case InviteeFailed(:final message):
        setState(() {
          _busy = false;
          _errorText = message;
          _errorKey = message == null ? K.authErrSignUpFailed : null;
        });
    }
  }

  /// F-108: an address the invitation was not mailed to signs up like a
  /// founder — the confirmation e-mail, then the seat. Ends on the same
  /// "confirme seu e-mail" page, which says which family it leads to.
  Future<void> _signUpInviteeWithConfirmation(Localization l) async {
    try {
      await widget.dataSource.signUpInvitee(
        email: _email.text.trim(),
        password: _password.text,
        fullName: _fullName.text.trim(),
        inviteToken: widget.inviteToken!.trim(),
        languageCode: l.current.code,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _signUpDone = true;
      });
    } on SignUpFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorKey = e.errorKey;
        _errorText = null;
        _returnToAccountStepFor(e.errorKey);
      });
    }
  }

  Future<void> _openWebPage(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final showsForm = !_loadingInvite &&
        !_inviteInvalid &&
        !_inviteUnreachable &&
        !_signUpDone &&
        !_migrationWarning;
    // U-44: the system back on the family step returns to the account step
    // instead of leaving the form and everything typed on it. The step is
    // not a URL on purpose — the browser's own back leaves /register, as it
    // always did.
    // U-69: the same for the invitee who accepted the preview — the system
    // back on the form returns to the page, and "Agora não" back to it too.
    final formOverPreview = showsForm && _preview != null && !_previewOpen;
    final askingDecline = _declineAsk && _declinedBy == null;
    return PopScope(
      canPop: !(showsForm && _onFamilyStep) &&
          !formOverPreview &&
          !_previewLater &&
          !askingDecline,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _busy || _declineBusy) return;
        if (formOverPreview || _previewLater || askingDecline) {
          _backToPreview();
        } else {
          _backToAccount();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _body(l),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(Localization l) {
    if (_loadingInvite) return _loadingInviteState(l);
    if (_inviteUnreachable) return _inviteUnreachableState(l);
    if (_inviteInvalid && _inviteAccepted) return _inviteAcceptedState(l);
    if (_inviteInvalid) return _inviteInvalidState(l);
    if (_declinedBefore case final inviter?) {
      return InviteDeclineView(
          face: InviteDeclineFace.again, inviterName: inviter);
    }
    if (_declinedBy case final inviter?) {
      return InviteDeclineView(face: InviteDeclineFace.done, inviterName: inviter);
    }
    if (_preview case final preview? when _declineAsk) {
      return InviteDeclineView(
        face: InviteDeclineFace.ask,
        inviterName: preview.inviterName,
        onConfirm: _confirmDecline,
        onBack: _backToPreview,
        busy: _declineBusy,
        failed: _declineFailed,
      );
    }
    if (_signUpDone) return _confirmEmailState(l);
    if (_migrationWarning) return _migrationState(l);
    if (_preview case final preview? when _previewLater) {
      return InvitePreviewLaterView(
        expiresAt: preview.expiresAt,
        onBack: _backToPreview,
        onLearnMore: _openInvitedPage,
      );
    }
    if (_preview case final preview? when _previewOpen) {
      return InvitePreviewView(
        preview: preview,
        onAccept: _acceptPreview,
        onLater: () => setState(() => _previewLater = true),
        onLearnMore: _openInvitedPage,
        onDecline: _askDecline,
      );
    }
    return _form(l);
  }

  Widget _loadingInviteState(Localization l) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(l[K.registerCheckingInvite], textAlign: TextAlign.center),
        ],
      );

  Widget _inviteUnreachableState(Localization l) => Column(
        key: const ValueKey('invite-unreachable'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l[KApp.inviteUnreachableTitle],
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(l[KApp.inviteUnreachableBody], textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () {
              final token = widget.inviteToken;
              if (token == null) return;
              setState(() {
                _inviteUnreachable = false;
                _loadingInvite = true;
              });
              _resolveInvite(token);
            },
            child: Text(l[KApp.inviteRetry]),
          ),
        ],
      );

  Widget _inviteAcceptedState(Localization l) => Column(
        key: const ValueKey('invite-accepted'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l[KApp.inviteAcceptedTitle],
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(l[KApp.inviteAcceptedBody], textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: widget.onBackToLogin,
            child: Text(l[K.registerGoToLogin]),
          ),
        ],
      );

  Widget _inviteInvalidState(Localization l) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l[K.registerInviteInvalidTitle],
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(l[K.registerInviteInvalidBody], textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: widget.onBackToLogin,
            child: Text(l[K.registerBackToLogin]),
          ),
        ],
      );

  Widget _confirmEmailState(Localization l) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l[K.registerConfirmEmailTitle],
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          // The catalog sentence ends before the address on purpose (the web
          // emphasises it separately) — it carries no placeholder.
          Text(l[K.registerConfirmEmailSentTo], textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(_email.text.trim(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Text(l[K.registerConfirmEmailBody], textAlign: TextAlign.center),
          // F-108: the invitee on the confirmation path learns the family is
          // on the other side of the link — not a second sign-up to do.
          if (_invite case final invite?) ...[
            const SizedBox(height: 8),
            Text(
                l.format(KApp.registerInviteConfirmJoins, [invite.familyName]),
                key: const ValueKey('register-invite-confirm-joins'),
                textAlign: TextAlign.center),
          ],
          const SizedBox(height: 8),
          // F-87: the e-mail that never arrives is usually in spam.
          Text(l[KApp.registerCheckSpam],
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: widget.onBackToLogin,
            child: Text(l[K.registerGoToLogin]),
          ),
          if (widget.onResendConfirmation != null) ...[
            const SizedBox(height: 12),
            ResendConfirmationButton(
              email: _email.text,
              onResend: widget.onResendConfirmation!,
            ),
          ],
          // F-87: a mistyped address is a dead end without this — back to
          // the account step with everything typed kept.
          TextButton(
            key: const ValueKey('register-fix-email'),
            onPressed: () => setState(() {
              _signUpDone = false;
              _step = 0;
              _errorKey = null;
              _errorText = null;
            }),
            child: Text(l[KApp.registerFixEmail]),
          ),
        ],
      );

  /// S-11 — one e-mail belongs to one family. Joining this one hard-deletes the
  /// previous registration, so it is a question with a named consequence, not
  /// an error banner.
  Widget _migrationState(Localization l) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l[K.registerMigrationTitle],
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(l.format(K.registerMigrationBody1,
              [_migrationFamilyName ?? '', _invite?.familyName ?? ''])),
          const SizedBox(height: 8),
          Text(l[K.registerMigrationBody2]),
          const SizedBox(height: 8),
          // F-101: the way to keep BOTH families, said before the only button
          // that erases one (F-30 stays deferred).
          Text(l[KApp.registerMigrationOtherEmail]),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy
                ? null
                : () {
                    setState(() => _busy = true);
                    _submitInvite(confirmMigration: true, l: l);
                  },
            child: Text(_busy
                ? l[K.registerMigrationConfirming]
                : l[K.registerMigrationConfirm]),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _migrationWarning = false;
                      _migrationFamilyName = null;
                    }),
            child: Text(l[K.commonCancel]),
          ),
        ],
      );

  Widget _form(Localization l) {
    final invite = _invite;
    if (invite != null) return _inviteForm(l, invite);
    return _step == 0 ? _accountStep(l) : _familyStep(l);
  }

  /// The invitee's single page (U-44 left it as it was): no family to name,
  /// no role to pick, so there is nothing a second step would hold.
  Widget _inviteForm(Localization l, InviteInfo invite) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l[K.registerInvitedTitle],
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          // Family and inviter names are free text: rendered as TEXT, never
          // as markup (U-13 rule inherited from the web).
          // F-50: a viewer is told, before signing up, that it only follows.
          invite.isViewer
              ? l.format(KApp.viewerInvitedBody,
                  [invite.inviterName, invite.familyName])
              : l.format(K.registerInvitedBody, [
                  invite.inviterName,
                  invite.familyName,
                  RoleCatalog.translate(invite.roleName, l.current),
                ]),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        _nameField(l),
        const SizedBox(height: 12),
        _emailField(l,
            readOnly: invite.bindsAddress,
            helper: invite.bindsAddress
                ? null
                : l[KApp.registerInviteEmailHelper]),
        // F-57: ABOVE the password fields, deliberately. This button exists so
        // the person never has to invent a password, so offering it after the
        // form has already been filled defeats it — by then the cost it saves
        // is already paid.
        _googleButton(),
        const SizedBox(height: 16),
        ..._passwordFields(l),
        const SizedBox(height: 20),
        _consentBlock(l, isInvited: true),
        const SizedBox(height: 20),
        _submitButton(l),
        _errorLine(l),
        const SizedBox(height: 8),
        TextButton(
          onPressed: widget.onBackToLogin,
          child: Text(l[K.registerHaveAccount]),
        ),
        const LanguagePickerRow(),
      ],
    );
  }

  /// U-44, step 1 of the founder — who you are. Google comes FIRST: F-57's
  /// reasoning (the button saves inventing a password, so it goes before the
  /// password) carried to its end — on this step there is nothing else it
  /// could save, and the OAuth path asks the family step on the onboarding
  /// screen anyway.
  Widget _accountStep(Localization l) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._founderHeading(l, step: 1, stepKey: KApp.signupStepAccount),
        const SizedBox(height: 12),
        _googleButton(),
        const SizedBox(height: 16),
        _nameField(l),
        const SizedBox(height: 12),
        _emailField(l, readOnly: false),
        const SizedBox(height: 16),
        ..._passwordFields(l),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _continueToFamily,
          child: Text(l[KApp.signupContinue]),
        ),
        _errorLine(l),
        const SizedBox(height: 8),
        TextButton(
          onPressed: widget.onBackToLogin,
          child: Text(l[K.registerHaveAccount]),
        ),
        const LanguagePickerRow(),
      ],
    );
  }

  /// U-44, step 2 of the founder — what you are creating: the family, your
  /// role in it, and the consent that signs for both.
  Widget _familyStep(Localization l) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._founderHeading(l, step: 2, stepKey: KApp.signupStepFamily),
        const SizedBox(height: 24),
        AppTextField(
          label: l[K.registerFamilyName],
          hint: l[K.registerFamilyNamePlaceholder],
          helper: l[K.registerFamilyNameHint],
          controller: _familyName,
          maxLength: RegisterRules.maxNameLength,
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(l[K.registerYouAre],
              style: Theme.of(context).textTheme.titleSmall),
        ),
        const SizedBox(height: 8),
        RolePicker(
          selected: _role,
          onSelected: (role) => setState(() => _role = role),
        ),
        const SizedBox(height: 16),
        // U-61 (owner, 07/10/2026): optional. It becomes the family's first
        // child (F-55) and the app says the name where it said "a criança".
        // The consent sentence below already names the first name as the
        // only child datum — this field is exactly that datum.
        AppTextField(
          label: l[KApp.registerChildName],
          helper: l[KApp.registerChildNameHint],
          controller: _childName,
          maxLength: ChildRules.maxNameLength,
        ),
        const SizedBox(height: 20),
        _consentBlock(l, isInvited: false),
        const SizedBox(height: 20),
        _submitButton(l),
        _errorLine(l),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _backToAccount,
          child: Text(l[KApp.signupBack]),
        ),
        const LanguagePickerRow(),
      ],
    );
  }

  List<Widget> _founderHeading(Localization l,
          {required int step, required String stepKey}) =>
      [
        Text(l[K.registerCreateTitle],
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(l[K.registerCreateSubtitle],
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Text(
          l.format(KApp.signupStep, [step, _stepCount, l[stepKey]]),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ];

  Widget _nameField(Localization l) => AppTextField(
        label: l[K.registerFullName],
        hint: l[K.registerFullNamePlaceholder],
        controller: _fullName,
        errorText: _fieldError(l, AccountField.name),
        onChanged: (_) => _clearFieldError(AccountField.name),
        maxLength: RegisterRules.maxNameLength,
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.name],
      );

  Widget _emailField(Localization l,
          {required bool readOnly, String? helper}) =>
      AppTextField(
        label: l[K.commonEmail],
        hint: l[K.commonEmailPlaceholder],
        helper: helper,
        controller: _email,
        errorText: _fieldError(l, AccountField.email),
        onChanged: (_) => _clearFieldError(AccountField.email),
        // A viewer's or a legacy invitation names the address and the
        // trigger refuses any other; F-108 unlocks the rest.
        readOnly: readOnly,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
      );

  Widget _googleButton() {
    if (widget.googleEnabled == null || widget.onSignInWithGoogle == null) {
      return const SizedBox.shrink();
    }
    return GoogleSignInButton(
      enabled: widget.googleEnabled!,
      onPressed: () =>
          widget.onSignInWithGoogle!(inviteToken: widget.inviteToken),
      onIdToken: widget.onGoogleIdToken == null
          ? null
          : (idToken) => widget.onGoogleIdToken!(idToken,
              inviteToken: widget.inviteToken),
    );
  }

  List<Widget> _passwordFields(Localization l) => [
        AppTextField(
          label: l[K.commonPassword],
          hint: l[K.registerPasswordPlaceholder],
          controller: _password,
          errorText: _fieldError(l, AccountField.password),
          onChanged: (_) => _clearFieldError(AccountField.password),
          obscureText: _obscured,
          autofillHints: const [AutofillHints.newPassword],
          suffixIcon: IconButton(
            tooltip:
                l[_obscured ? K.commonShowPassword : K.commonHidePassword],
            icon: Icon(_obscured ? Icons.visibility : Icons.visibility_off),
            onPressed: () => setState(() => _obscured = !_obscured),
          ),
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: l[K.commonConfirmPassword],
          hint: l[K.registerConfirmPasswordPlaceholder],
          controller: _confirmPassword,
          errorText: _fieldError(l, AccountField.confirmPassword),
          onChanged: (_) => _clearFieldError(AccountField.confirmPassword),
          obscureText: _obscured,
        ),
      ];

  Widget _submitButton(Localization l) => FilledButton(
        // F-18: the gate is the checkbox, not a validation message.
        onPressed: _busy || !_acceptedTerms ? null : _submit,
        child: Text(_busy ? l[K.registerSubmitting] : l[K.registerSubmit]),
      );

  Widget _errorLine(Localization l) {
    if (_errorKey == null && _errorText == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        _errorText ?? l[_errorKey!],
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }

  /// A-1.1 decided the FORM as much as the text: ONE checkbox covers the
  /// policy, the terms and the path declaration — there is no second art. 14
  /// §1 consent, because the app collects no structured child data to consent
  /// about.
  Widget _consentBlock(Localization l, {required bool isInvited}) {
    final theme = Theme.of(context);
    final bindingNotice = l[K.registerConsentBindingNotice];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          // NOT a catalog entry: the declaration and its courtesy translation
          // live together in core so neither can be edited alone.
          ConsentDeclarations.forPath(isInvited, english: l.isEnglish),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        ConsentRow(
          value: _acceptedTerms,
          onChanged: (v) => setState(() => _acceptedTerms = v),
          onOpen: _openWebPage,
        ),
        // Empty in PT-BR by construction — the binding version IS the
        // Portuguese one, so only an English reader is told so.
        if (bindingNotice.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(bindingNotice, style: theme.textTheme.bodySmall),
        ],
      ],
    );
  }
}
