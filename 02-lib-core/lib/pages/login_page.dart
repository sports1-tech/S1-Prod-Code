import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config/app_config.dart';
import '../services/auth_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/google_sign_in_button.dart';
import '../utils/return_to.dart';
import '../widgets/brand_logo.dart';
import '../widgets/common.dart';
import '../widgets/how_it_works.dart';
import '../widgets/app_shell.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool loading = false;
  bool _googleButtonReady = false;
  String? _googleInitError;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _googleSub;

  /// Web Firebase uses GIS [renderButton]; other platforms use authenticate().
  bool get _useWebGoogleButton =>
      AppConfig.useFirebase && kIsWeb && !AppConfig.emailOnlySignIn;

  @override
  void initState() {
    super.initState();
    if (_useWebGoogleButton) {
      unawaited(_prepareWebGoogleButton());
    }
  }

  @override
  void dispose() {
    _googleSub?.cancel();
    super.dispose();
  }

  Future<void> _prepareWebGoogleButton() async {
    try {
      // Wait for Firebase bootstrap so GIS init does not race SDK load.
      final deadline = DateTime.now().add(const Duration(seconds: 45));
      while (!AppState.instance.authReady &&
          AppState.instance.authError == null &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (!mounted) return;
      }
      if (AppState.instance.authError != null) {
        setState(() {
          _googleButtonReady = false;
          _googleInitError = AppState.instance.authError;
        });
        return;
      }

      final auth = AuthService.instance;
      await auth.ensureGoogleInitialized();
      if (!mounted) return;

      _googleSub?.cancel();
      _googleSub = auth.googleAuthenticationEvents.listen(
        _onGoogleAuthEvent,
        onError: (Object e) {
          if (!mounted) return;
          setState(() => loading = false);
          final message = AuthService.userFacingAuthError(e);
          if (message != null) _showError(message);
        },
      );

      // Restore a previous Google session when one exists. A missing session
      // reports "canceled" — that is not a visitor-facing error.
      try {
        await GoogleSignIn.instance.attemptLightweightAuthentication();
      } catch (e) {
        debugPrint('sports1 auth: lightweight sign-in skipped → $e');
      }

      setState(() {
        _googleButtonReady = true;
        _googleInitError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _googleButtonReady = false;
        _googleInitError = AuthService.userFacingAuthError(e);
      });
    }
  }

  Future<void> _onGoogleAuthEvent(GoogleSignInAuthenticationEvent event) async {
    switch (event) {
      case GoogleSignInAuthenticationEventSignIn(:final user):
        // Already in Firebase — auth stream / redirect restore handles the rest.
        if (AuthService.instance.firebaseUser != null) return;
        if (!mounted) return;
        setState(() => loading = true);
        try {
          final appUser =
              await AuthService.instance.signInFromGoogleAccount(user);
          if (!mounted) return;
          if (appUser != null) {
            AppState.instance.setCurrentUser(appUser);
            _goAfterSignIn();
            return;
          }
          setState(() => loading = false);
        } catch (e) {
          if (!mounted) return;
          final message = AuthService.userFacingAuthError(e);
          if (message != null) _showError(message);
          setState(() => loading = false);
        }
      case GoogleSignInAuthenticationEventSignOut():
        break;
    }
  }

  void _goAfterSignIn() {
    final from = GoRouterState.of(context).uri.queryParameters['from'];
    final dest = (from != null &&
            from.isNotEmpty &&
            from != '/login' &&
            !from.startsWith('/login?'))
        ? from
        : ReturnTo.take();
    if (dest != null && dest.isNotEmpty && dest != '/login') {
      ReturnTo.take();
      context.go(dest);
    } else {
      context.go('/');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF7F1D1D),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 8),
      ),
    );
  }

  Future<void> _signIn() async {
    setState(() => loading = true);
    try {
      final user = await AppState.instance.signInWithGoogle();
      if (!mounted) return;
      if (user != null) {
        _goAfterSignIn();
        return;
      }
      // User closed the Google account picker — quiet cancel.
      setState(() => loading = false);
    } catch (e) {
      if (!mounted) return;
      final message = AuthService.userFacingAuthError(e);
      if (message != null) _showError(message);
      setState(() => loading = false);
    }
  }

  Widget _buildSignInControl(AppState state) {
    final bootError = state.authError;

    if (AppConfig.useFirebase && !state.authReady && bootError == null) {
      return Column(
        children: [
          SizedBox(
            height: 44,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Connecting secure sign-in…',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
        ],
      );
    }

    if (bootError != null && AppConfig.useFirebase) {
      return Column(
        children: [
          Text(
            bootError,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF7F1D1D),
              fontSize: 13,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () {
              state.recordAuthError(null);
              unawaited(state.retryAuthBootstrap());
              if (_useWebGoogleButton) unawaited(_prepareWebGoogleButton());
            },
            child: const Text('Retry connection'),
          ),
        ],
      );
    }

    if (AppConfig.emailOnlySignIn) {
      return const SizedBox(
        height: 44,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }

    if (_useWebGoogleButton) {
      if (_googleInitError != null) {
        return Column(
          children: [
            Text(
              _googleInitError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF7F1D1D), fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                setState(() => _googleInitError = null);
                unawaited(_prepareWebGoogleButton());
              },
              child: const Text('Retry'),
            ),
          ],
        );
      }
      if (!_googleButtonReady || loading) {
        return const SizedBox(
          height: 44,
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
        );
      }
      return Center(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.clamp(240.0, 400.0);
            return buildGoogleSignInButton(width: width);
          },
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        onPressed: loading ? null : _signIn,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: BorderSide(color: AppColors.divider),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _GoogleLogo(),
                  SizedBox(width: 12),
                  Text(
                    'Continue with Google',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
              child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.black,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final minHeight =
                    (constraints.maxHeight - 104).clamp(0.0, double.infinity);
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 72, 24, 32),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: minHeight),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 420),
                              child: SoftCard(
                                padding:
                                    const EdgeInsets.fromLTRB(28, 36, 28, 32),
                                child: ListenableBuilder(
                                  listenable: AppState.instance,
                                  builder: (context, _) {
                                    final state = AppState.instance;
                                    return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const BrandLockup(
                                          logoHeight: 56,
                                          taglineSize: 20,
                                        ),
                                        const SizedBox(height: 22),
                                        Text(
                                          'Sign in to sports1',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 22,
                                            color: AppColors.navy,
                                            height: 1.2,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          AppConfig.emailOnlySignIn
                                              ? 'Opening the testing site…'
                                              : AppConfig.useFirebase
                                              ? 'Tournaments, live scores, and the leaderboard '
                                                  'stay open without an account. Google is only '
                                                  'for registering, messaging an organiser, or hosting.'
                                              : 'Local testing mode — one click signs you in '
                                                  'as a test user (no Google account needed).',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 13.5,
                                            height: 1.4,
                                          ),
                                        ),
                                        const SizedBox(height: 22),
                                        const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceEvenly,
                                          children: [
                                            _Pill(
                                              icon: Icons.emoji_events_outlined,
                                              label: 'Host',
                                            ),
                                            _Pill(
                                              icon: Icons.how_to_reg_outlined,
                                              label: 'Register',
                                            ),
                                            _Pill(
                                              icon: Icons.bolt,
                                              label: 'Live',
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 28),
                                        _buildSignInControl(state),
                                        const SizedBox(height: 8),
                                        TextButton(
                                          onPressed: () => context.go('/'),
                                          child: const Text(
                                              'Browse without an account'),
                                        ),
                                        if (AppConfig.useFirebase &&
                                            !AppConfig.emailOnlySignIn) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'We only use your Google name, email, and photo '
                                            'for your sports1 profile. We never post on '
                                            'your behalf.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: AppColors.textSecondary,
                                              fontSize: 11.5,
                                              height: 1.4,
                                            ),
                                          ),
                                        ],
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            const HowItWorksSection(),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          )),
          const Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: AppBackButton(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _Pill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _GooglePainter()),
    );
  }
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = size.width * 0.18;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect.deflate(stroke / 2), -2.35, 1.55, false, paint);
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect.deflate(stroke / 2), 2.35, 1.55, false, paint);
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect.deflate(stroke / 2), 0.8, 1.55, false, paint);
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect.deflate(stroke / 2), -0.35, 1.15, false, paint);
    canvas.drawRect(
      Rect.fromLTWH(
        size.width / 2,
        size.height / 2 - stroke / 2,
        size.width / 2 - stroke / 4,
        stroke,
      ),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
