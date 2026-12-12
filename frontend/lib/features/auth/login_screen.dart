import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/theme.dart';
import '../../shared/widgets/pk_animations.dart';
import '../../shared/widgets/pk_button.dart';
import '../../shared/widgets/pk_card.dart';
import '../../shared/widgets/pk_logo.dart';
import '../../shared/widgets/pk_text_field.dart';

enum _AuthAction { none, email, google, facebook }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();

  bool _isSignUp = true;
  _AuthAction _activeAction = _AuthAction.none;
  String? _emailError;
  String? _passwordError;
  String? _bannerError;

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool get _isLoading => _activeAction != _AuthAction.none;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_emailError != null || _passwordError != null || _bannerError != null) {
      setState(() {
        _emailError = null;
        _passwordError = null;
        _bannerError = null;
      });
    }
  }

  String _friendlyError(Object error) {
    if (error is SocketException || error is TimeoutException) {
      return 'No internet connection. Check your network and try again.';
    }
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return 'Incorrect email or password. Please try again.';
      }
      if (msg.contains('email not confirmed')) {
        return 'Please verify your email address before logging in.';
      }
      if (msg.contains('already registered')) {
        return 'An account with this email already exists. Try logging in.';
      }
      if (msg.contains('network') || msg.contains('socket')) {
        return 'No internet connection. Check your network and try again.';
      }
      return error.message;
    }
    final raw = error.toString().toLowerCase();
    if (raw.contains('cancel')) {
      return 'Sign in was cancelled. You can try again anytime.';
    }
    if (raw.contains('socket') || raw.contains('network')) {
      return 'No internet connection. Check your network and try again.';
    }
    return 'Something went wrong. Please try again.';
  }

  bool _validateInputs() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    String? emailErr;
    String? passErr;

    if (email.isEmpty) {
      emailErr = 'Enter your email address.';
    } else if (!_emailRegex.hasMatch(email)) {
      emailErr = 'Enter a valid email address.';
    }

    if (password.isEmpty) {
      passErr = 'Enter your password.';
    } else if (_isSignUp && password.length < 6) {
      passErr = 'Password must be at least 6 characters.';
    }

    setState(() {
      _emailError = emailErr;
      _passwordError = passErr;
      _bannerError = null;
    });

    return emailErr == null && passErr == null;
  }

  Future<void> _submitEmail() async {
    if (_isLoading || !_validateInputs()) return;

    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() {
      _activeAction = _AuthAction.email;
      _bannerError = null;
    });

    try {
      if (_isSignUp) {
        final res = await Supabase.instance.client.auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: 'com.socialmarketing.app://login-callback',
        );
        if (!mounted) return;
        if (res.session == null) {
          await _showVerifyEmailDialog(email);
          if (mounted) setState(() => _isSignUp = false);
        }
      } else {
        await Supabase.instance.client.auth.signInWithPassword(
          email: email,
          password: password,
        );
        // The router sends new accounts through onboarding and returning users home.
      }
    } catch (e) {
      if (mounted) {
        setState(() => _bannerError = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _activeAction = _AuthAction.none);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _activeAction = _AuthAction.google;
      _bannerError = null;
    });

    try {
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'com.socialmarketing.app://login-callback',
      );
      if (!launched && mounted) {
        setState(() {
          _bannerError = 'Google sign in was cancelled or could not open.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _bannerError = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _activeAction = _AuthAction.none);
    }
  }

  Future<void> _signInWithFacebook() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();

    final useForPosting = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.pkColors;
        return AlertDialog(
          title: const Text('Use Facebook for posting too?'),
          content: Text(
            'Besides signing in, would you like to connect your Facebook Pages & Instagram for one-click publishing?',
            style: ctx.pkText.bodyMedium?.copyWith(color: c.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Login only',
                style: TextStyle(color: c.textSecondary),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes, connect'),
            ),
          ],
        );
      },
    );

    if (useForPosting == null) return;

    setState(() {
      _activeAction = _AuthAction.facebook;
      _bannerError = null;
    });

    try {
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.facebook,
        redirectTo: 'com.socialmarketing.app://login-callback',
        scopes: useForPosting
            ? 'email,public_profile,pages_show_list,pages_manage_posts,instagram_basic,instagram_content_publish'
            : 'email,public_profile',
      );
      if (!launched && mounted) {
        setState(() {
          _bannerError = 'Facebook sign in was cancelled or could not open.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _bannerError = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _activeAction = _AuthAction.none);
    }
  }

  Future<void> _showVerifyEmailDialog(String email) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verify your email'),
        content: Text(
          'We sent a confirmation link to $email.\n\nTap the link in your email, then come back and log in.',
          style: ctx.pkText.bodyMedium?.copyWith(
            color: ctx.pkColors.textSecondary,
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(
                horizontal: PkSpacing.lg,
                vertical: PkSpacing.xl,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - (PkSpacing.xl * 2))
                      .clamp(0.0, double.infinity)
                      .toDouble(),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: AutofillGroup(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // 1. PostKit logo mark + name, centered
                          const PkStaggeredEntrance(
                            delay: Duration.zero,
                            child: PkLogo(size: 48, showWordmark: true),
                          ),
                          const SizedBox(height: PkSpacing.sm),

                          // 2. Subtitle
                          PkStaggeredEntrance(
                            delay: const Duration(milliseconds: 50),
                            child: Text(
                              'Create and post with one click',
                              textAlign: TextAlign.center,
                              style: context.pkText.bodyLarge?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(height: PkSpacing.xl),

                          // Inline error banner (wrong credentials, offline, OAuth cancel)
                          if (_bannerError != null) ...[
                            PkCard(
                              color: c.danger.withValues(alpha: 0.12),
                              padding: const EdgeInsets.all(PkSpacing.sm),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    color: c.danger,
                                    size: 20,
                                  ),
                                  const SizedBox(width: PkSpacing.xs),
                                  Expanded(
                                    child: Text(
                                      _bannerError!,
                                      style: context.pkText.bodySmall?.copyWith(
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: PkSpacing.md),
                          ],

                          // 3. Email field
                          PkStaggeredEntrance(
                            delay: const Duration(milliseconds: 100),
                            child: PkTextField(
                              controller: _emailController,
                              hintText: 'Email address',
                              errorText: _emailError,
                              enabled: !_isLoading,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              onChanged: (_) => _clearErrors(),
                              onSubmitted: (_) => _passwordFocus.requestFocus(),
                            ),
                          ),
                          const SizedBox(height: PkSpacing.md),

                          // 4. Password field (show/hide toggle)
                          PkStaggeredEntrance(
                            delay: const Duration(milliseconds: 140),
                            child: PkTextField(
                              controller: _passwordController,
                              focusNode: _passwordFocus,
                              hintText: 'Password',
                              errorText: _passwordError,
                              enabled: !_isLoading,
                              isPassword: true,
                              textInputAction: TextInputAction.done,
                              autofillHints: _isSignUp
                                  ? const [AutofillHints.newPassword]
                                  : const [AutofillHints.password],
                              onChanged: (_) => _clearErrors(),
                              onSubmitted: (_) => _submitEmail(),
                            ),
                          ),
                          const SizedBox(height: PkSpacing.lg),

                          // 5. Primary button
                          PkStaggeredEntrance(
                            delay: const Duration(milliseconds: 180),
                            child: PkPrimaryButton(
                              label: _isSignUp ? 'Sign up' : 'Log in',
                              loading: _activeAction == _AuthAction.email,
                              onPressed: _isLoading ? null : _submitEmail,
                            ),
                          ),
                          const SizedBox(height: PkSpacing.lg),

                          // 6. Small divider with "or"
                          PkStaggeredEntrance(
                            delay: const Duration(milliseconds: 210),
                            child: Row(
                              children: [
                                const Expanded(child: Divider()),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: PkSpacing.md,
                                  ),
                                  child: Text(
                                    'or',
                                    style: context.pkText.bodySmall,
                                  ),
                                ),
                                const Expanded(child: Divider()),
                              ],
                            ),
                          ),
                          const SizedBox(height: PkSpacing.lg),

                          // 7. Social buttons (Google & Facebook)
                          PkStaggeredEntrance(
                            delay: const Duration(milliseconds: 240),
                            child: Column(
                              children: [
                                PkOutlinedButton(
                                  label: 'Continue with Google',
                                  loading: _activeAction == _AuthAction.google,
                                  onPressed: _isLoading
                                      ? null
                                      : _signInWithGoogle,
                                  icon: Text(
                                    'G',
                                    style: context.pkText.titleMedium?.copyWith(
                                      color: c.accent,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: PkSpacing.sm),
                                PkOutlinedButton(
                                  label: 'Continue with Facebook',
                                  loading:
                                      _activeAction == _AuthAction.facebook,
                                  onPressed: _isLoading
                                      ? null
                                      : _signInWithFacebook,
                                  icon: Icon(
                                    Icons.facebook_rounded,
                                    size: 20,
                                    color: c.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: PkSpacing.lg),

                          // 8. Switch between Log in and Sign up
                          PkStaggeredEntrance(
                            delay: const Duration(milliseconds: 270),
                            child: TextButton(
                              onPressed: _isLoading
                                  ? null
                                  : () {
                                      _clearErrors();
                                      setState(() => _isSignUp = !_isSignUp);
                                    },
                              child: Text(
                                _isSignUp
                                    ? 'Already have an account? Log in'
                                    : "Don't have an account? Sign up",
                                style: context.pkText.bodyMedium?.copyWith(
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
