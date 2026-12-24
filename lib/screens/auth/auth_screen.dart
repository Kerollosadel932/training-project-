import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../data/repositories/auth_repository.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/auth_header.dart';
import '../../widgets/auth_tabs.dart';
import '../../widgets/social_icons_row.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const String _rememberMeKey = 'guidepath_remember_me';
  static const String _rememberedEmailKey = 'guidepath_remembered_email';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isLogin = true;
  bool _isLoading = false;
  bool _rememberMe = false;

  @override
  void initState() {
    super.initState();
    _loadRememberedEmail();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadRememberedEmail() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool remember = prefs.getBool(_rememberMeKey) ?? false;
      final String email = prefs.getString(_rememberedEmailKey) ?? '';
      if (!mounted) return;
      setState(() {
        _rememberMe = remember;
        if (remember && email.isNotEmpty && _emailController.text.isEmpty) {
          _emailController.text = email;
        }
      });
    } catch (_) {
      // Ignore preference read errors and keep defaults.
    }
  }

  Future<void> _persistRememberMe(String email) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_rememberMeKey, _rememberMe);
      if (_rememberMe) {
        await prefs.setString(_rememberedEmailKey, email);
      } else {
        await prefs.remove(_rememberedEmailKey);
      }
    } catch (_) {
      // Ignore preference write errors.
    }
  }

  void _switchTab(bool isLogin) {
    if (_isLogin == isLogin) return;
    _formKey.currentState?.reset();
    _nameController.clear();
    if (!(isLogin && _rememberMe)) {
      _emailController.clear();
    }
    _passwordController.clear();
    setState(() => _isLogin = isLogin);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final AppServices services = AppScope.of(context);
      final AuthService auth = services.auth;
      final String email = _emailController.text.trim();
      final String password = _passwordController.text;

      if (_isLogin) {
        final AuthResult result =
            await auth.login(email: email, password: password);
        if (!mounted) return;
        if (!result.success) {
          _showMessage(result.message ?? 'Login failed');
          return;
        }
        await _persistRememberMe(email);
        if (!mounted) return;
        if (result.user != null) {
          await services.bindUser(result.user!.id);
          if (!mounted) return;
        }
        _showMessage(AppStrings.welcomeBack);
        Navigator.pushReplacementNamed(context, AppRoutes.home);
      } else {
        final AuthResult result = await auth.register(
          name: _nameController.text.trim(),
          email: email,
          password: password,
        );
        if (!mounted) return;
        if (!result.success) {
          _showMessage(result.message ?? 'Registration failed');
          return;
        }
        _showMessage(AppStrings.accountCreated);
        _switchTab(true);
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage(
        _isLogin ? 'Login failed' : 'Registration failed',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final AppServices services = AppScope.of(context);
      final AuthResult result = await services.auth.signInWithGoogle();
      if (!mounted) return;
      if (result.cancelled) return;
      if (!result.success) {
        _showMessage(
          result.message ?? 'Google sign-in failed. Please try again.',
        );
        return;
      }
      if (result.user != null) {
        await services.bindUser(result.user!.id);
        if (!mounted) return;
      }
      _showMessage(AppStrings.welcomeBack);
      Navigator.pushReplacementNamed(context, AppRoutes.home);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Google sign-in failed. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _speakVoiceGuidance() {
    final String message = _isLogin
        ? AppStrings.authVoiceGuidanceMessage
        : AppStrings.authRegisterVoiceGuidanceMessage;
    AppScope.of(context).tts.speak(message);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final bool highContrast =
        theme.extension<AppThemeFlags>()?.highContrast ?? false;

    final Color mutedColor = isLight && !highContrast
        ? const Color(0xFF6B7792)
        : scheme.onSurfaceVariant;
    final Color linkColor =
        isLight && !highContrast ? const Color(0xFF0B3C8F) : scheme.primary;
    final Color primaryButtonText =
        isLight && !highContrast ? AppColors.navy : scheme.onSecondary;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Column(
                    children: [
                      AuthHeader(
                        topPadding: 36,
                        subtitleGap: 16,
                        bottomPadding: 48,
                        subtitle: Text(
                          _isLogin
                              ? AppStrings.signInSubtitle
                              : AppStrings.createAccountSubtitle,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 15,
                            color: AppColors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                    ],
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AppDimens.maxContentWidth,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppDimens.padding,
                          ),
                          child: AuthTabs(
                            isLogin: _isLogin,
                            onChanged: _switchTab,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppDimens.maxContentWidth,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimens.padding,
                      24,
                      AppDimens.padding,
                      14,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          if (!_isLogin) ...[
                            AppTextField(
                              key: const ValueKey<String>('auth_name_field'),
                              label: AppStrings.fullName,
                              hintText: AppStrings.fullNameHint,
                              icon: Icons.person_outline,
                              controller: _nameController,
                              validator: Validators.name,
                              textInputAction: TextInputAction.next,
                              borderRadius: 12,
                              subtleChrome: true,
                            ),
                            const SizedBox(height: 12),
                          ],
                          AppTextField(
                            key: const ValueKey<String>('auth_email_field'),
                            label: AppStrings.emailAddress,
                            hintText: AppStrings.emailHint,
                            icon: Icons.mail_outline,
                            controller: _emailController,
                            validator: Validators.email,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            borderRadius: 12,
                            subtleChrome: true,
                          ),
                          SizedBox(height: _isLogin ? 14 : 12),
                          AppTextField(
                            key: const ValueKey<String>('auth_password_field'),
                            label: AppStrings.password,
                            hintText: AppStrings.passwordHint,
                            icon: Icons.lock_outline,
                            controller: _passwordController,
                            validator: Validators.password,
                            isPassword: true,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            borderRadius: 12,
                            subtleChrome: true,
                          ),
                          if (_isLogin) ...[
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.forgotPassword,
                                ),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 6,
                                  ),
                                  minimumSize: const Size(0, 36),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  AppStrings.forgotPassword,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: linkColor,
                                  ),
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: InkWell(
                                onTap: () => setState(
                                  () => _rememberMe = !_rememberMe,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                    horizontal: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: Checkbox(
                                          value: _rememberMe,
                                          onChanged: (bool? value) => setState(
                                            () => _rememberMe = value ?? false,
                                          ),
                                          activeColor: linkColor,
                                          checkColor: scheme.onPrimary,
                                          side: BorderSide(
                                            color: isLight && !highContrast
                                                ? const Color(0xFFA0AABB)
                                                : scheme.outline,
                                            width: 1.5,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(5),
                                          ),
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        AppStrings.rememberMe,
                                        style:
                                            theme.textTheme.bodyMedium?.copyWith(
                                          fontSize: 14,
                                          color: scheme.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                          ] else
                            const SizedBox(height: 16),
                          AppButton(
                            label: _isLogin
                                ? AppStrings.logIn
                                : AppStrings.register,
                            trailingIcon: Icons.arrow_forward,
                            foregroundColor: primaryButtonText,
                            elevation: highContrast ? 0 : 2,
                            borderRadius: 12,
                            isLoading: _isLoading,
                            onPressed: _submit,
                          ),
                          SizedBox(height: _isLogin ? 18 : 14),
                          SocialIconsRow(
                            isLoading: _isLoading,
                            onTap: (_) => _signInWithGoogle(),
                          ),
                          SizedBox(height: _isLogin ? 22 : 14),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                _isLogin
                                    ? AppStrings.newToGuidePath
                                    : AppStrings.alreadyHaveAccount,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: 13.5,
                                  color: scheme.onSurface,
                                ),
                              ),
                              InkWell(
                                onTap: () => _switchTab(!_isLogin),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    _isLogin
                                        ? AppStrings.createAnAccount
                                        : AppStrings.logIn,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: linkColor,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: _isLogin ? 10 : 6),
                          Semantics(
                            button: true,
                            label: AppStrings.voiceGuidanceAvailable,
                            child: InkWell(
                              onTap: _speakVoiceGuidance,
                              borderRadius: BorderRadius.circular(20),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.headphones_outlined,
                                      size: 18,
                                      color: mutedColor,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      AppStrings.voiceGuidanceAvailable,
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        fontSize: 13,
                                        color: mutedColor,
                                      ),
                                    ),
                                  ],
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
            ],
          ),
        ),
      ),
    );
  }
}
