import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config/app_config.dart';
import '../services/auth_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/google_sign_in_button.dart';
import 'brand_logo.dart';
import 'email_sign_in_form.dart';

/// Asks a guest to continue with Google. Returns true once they are signed in.
///
/// Shown when a visitor tries to register. Browsing the site does not call this.
Future<bool> showContinueWithGoogleDialog(BuildContext context) {
  if (AppState.instance.currentUser != null) return Future.value(true);
  if (AppConfig.emailOnlySignIn) return _continueAsGuest();
  return _openContinue(context);
}

Future<bool> _continueAsGuest() async {
  try {
    final user = await AuthService.instance.signInAnonymously();
    if (user != null) {
      AppState.instance.setCurrentUser(user);
      return true;
    }
  } catch (e) {
    debugPrint('sports1 auth: guest sign-in failed → $e');
  }
  return AppState.instance.currentUser != null;
}

Future<bool> _openContinue(BuildContext context) {
  // A dialog overlay draws the Google button but, on Safari, the tap hits
  // the barrier instead of Google's iframe. A real page receives the tap,
  // which is why Profile sign-in already works. No transition: a leftover
  // scale/fade transform also makes Safari drop the iframe click.
  if (kIsWeb) return _openContinuePage(context);
  return _openContinueDialog(context);
}

Future<bool> _openContinuePage(BuildContext context) async {
  final signedIn = await Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      fullscreenDialog: true,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => const _ContinuePage(),
    ),
  );
  return signedIn == true || AppState.instance.currentUser != null;
}

Future<bool> _openContinueDialog(BuildContext context) async {
  final signedIn = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const Center(child: _ContinueCard()),
  );
  return signedIn == true || AppState.instance.currentUser != null;
}

class _ContinuePage extends StatelessWidget {
  const _ContinuePage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFF3F7FB),
      body: SafeArea(
        child: Center(child: _ContinueCard()),
      ),
    );
  }
}

class _ContinueCard extends StatefulWidget {
  const _ContinueCard();

  @override
  State<_ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<_ContinueCard> {
  bool _ready = false;
  bool _busy = false;
  String? _error;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _sub;

  bool get _webButton =>
      AppConfig.useFirebase && kIsWeb && !AppConfig.emailOnlySignIn;

  @override
  void initState() {
    super.initState();
    if (_webButton) {
      unawaited(_prepare());
    } else {
      _ready = true;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _prepare() async {
    try {
      final deadline = DateTime.now().add(const Duration(seconds: 45));
      while (!AppState.instance.authReady &&
          AppState.instance.authError == null &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (!mounted) return;
      }
      if (AppState.instance.authError != null) {
        setState(() => _error = AppState.instance.authError);
        return;
      }
      final auth = AuthService.instance;
      await auth.ensureGoogleInitialized();
      if (!mounted) return;
      _sub = auth.googleAuthenticationEvents.listen((event) {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          unawaited(_finish(event.user));
        }
      }, onError: (Object e) {
        if (!mounted) return;
        final message = AuthService.userFacingAuthError(e);
        if (message == null) return;
        setState(() => _error = message);
      });
      setState(() => _ready = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AuthService.userFacingAuthError(e));
    }
  }

  Future<void> _finish(GoogleSignInAccount account) async {
    if (AuthService.instance.firebaseUser != null) {
      if (mounted) Navigator.of(context).pop(true);
      return;
    }
    setState(() => _busy = true);
    try {
      final user = await AuthService.instance.signInFromGoogleAccount(account);
      if (!mounted) return;
      if (user != null) {
        AppState.instance.setCurrentUser(user);
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = AuthService.userFacingAuthError(e);
      });
    }
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await AppState.instance.signInWithGoogle();
      if (!mounted) return;
      if (user != null) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = AuthService.userFacingAuthError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                  const BrandLockup(logoHeight: 48, taglineSize: 16),
                  const SizedBox(height: 16),
                  Text(
                    AppConfig.emailOnlySignIn
                        ? 'Continue with your email'
                        : 'Continue with Google to register',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      color: AppColors.navy,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You can browse tournaments and live scores without an account. '
                    'Sign in only when you register.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF7F1D1D),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  if (AppConfig.emailOnlySignIn)
                    EmailSignInForm(
                      onSignedIn: () => Navigator.of(context).pop(true),
                    )
                  else if (!_ready || _busy)
                    const SizedBox(
                      height: 44,
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      ),
                    )
                  else if (_webButton)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth.clamp(240.0, 400.0);
                        return buildGoogleSignInButton(width: width);
                      },
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: _signIn,
                        child: const Text('Continue with Google'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
