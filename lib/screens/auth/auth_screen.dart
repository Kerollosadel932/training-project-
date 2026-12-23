import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../data/repositories/auth_repository.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/auth_header.dart';
import '../../widgets/auth_tabs.dart';
import '../../widgets/brand_name.dart';
import '../../widgets/social_icons_row.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isLogin = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _switchTab(bool isLogin) {
    if (_isLogin == isLogin) return;
    _formKey.currentState?.reset();
    _nameController.clear();
    _emailController.clear();
    _passwordController.clear();
    setState(() => _isLogin = isLogin);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    final AuthService auth = AppScope.of(context).auth;
    final String email = _emailController.text.trim();
    final String password = _passwordController.text;

    if (_isLogin) {
      final AuthResult result =
          await auth.login(email: email, password: password);
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (!result.success) {
        _showMessage(result.message ?? 'Login failed');
        return;
      }
      if (result.user != null) {
        await AppScope.of(context).bindUser(result.user!.id);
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
      setState(() => _isLoading = false);
      if (!result.success) {
        _showMessage(result.message ?? 'Registration failed');
        return;
      }
      _showMessage(AppStrings.accountCreated);
      _switchTab(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            AuthHeader(
              title: _isLogin
                  ? BrandName(
                      prefix: AppStrings.welcomeTo,
                      guideColor: AppColors.white,
                      style: theme.textTheme.headlineSmall,
                    )
                  : Text(
                      AppStrings.createAccount,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: AppColors.white,
                      ),
                    ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppDimens.maxContentWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppDimens.padding),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        AuthTabs(isLogin: _isLogin, onChanged: _switchTab),
                        const SizedBox(height: 20),
                        if (!_isLogin) ...[
                          AppTextField(
                            label: AppStrings.fullName,
                            icon: Icons.person_outline,
                            controller: _nameController,
                            validator: Validators.name,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppDimens.gap),
                        ],
                        AppTextField(
                          label: AppStrings.email,
                          icon: Icons.email_outlined,
                          controller: _emailController,
                          validator: Validators.email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: AppDimens.gap),
                        AppTextField(
                          label: AppStrings.password,
                          icon: Icons.lock_outline,
                          controller: _passwordController,
                          validator: Validators.password,
                          isPassword: true,
                          textInputAction: TextInputAction.done,
                        ),
                        if (_isLogin)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => Navigator.pushNamed(
                                context,
                                AppRoutes.forgotPassword,
                              ),
                              child: Text(
                                AppStrings.forgotPassword,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          )
                        else
                          const SizedBox(height: AppDimens.gap),
                        AppButton(
                          label: _isLogin
                              ? AppStrings.login
                              : AppStrings.register,
                          isLoading: _isLoading,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 16),
                        SocialIconsRow(
                          onTap: (provider) => _showMessage(
                            '$provider sign-in is not configured for this local build. Please use email and password.',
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
    );
  }
}
