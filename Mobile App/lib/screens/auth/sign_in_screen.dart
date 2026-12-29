import '../../widgets/auth_inline_notice.dart';
import '../../widgets/food_op_auth_layout.dart';
import '../../core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/tenant_provider.dart';
import '../dashboard/dashboard_screen.dart';
import '../tenant/tenant_selector_screen.dart';
import 'forgot_password_screen.dart';
import 'otp_verification_screen.dart';
import 'sign_up_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  String? _inlineMessage;
  bool _noticeSuccess = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn() async {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isLoading) return;
    final missingUsername = _usernameController.text.trim().isEmpty;
    final missingPassword = _passwordController.text.isEmpty;
    if (missingUsername || missingPassword) {
      setState(() {
        _noticeSuccess = false;
        _inlineMessage = missingUsername && missingPassword ? 'Enter your username and password.' : missingUsername ? 'Enter your username.' : 'Enter your password.';
      });
      return;
    }
    setState(() { _inlineMessage = null; _noticeSuccess = false; });
    FocusScope.of(context).unfocus();
    final success = await authProvider.signIn(
      username: _usernameController.text.trim().toLowerCase(),
      password: _passwordController.text,
    );

    if (!mounted) return;

    if (success) {
      if (authProvider.isAuthenticated) {
        // Direct Login without OTP
        final tenants = authProvider.availableTenants;
        final tenantProvider = context.read<TenantProvider>();
        if (tenants.length == 1) {
          await tenantProvider.selectTenant(tenants.first, waitForPermissions: false);
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const DashboardScreen()),
            (route) => false,
          );
        } else {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const TenantSelectorScreen()),
            (route) => false,
          );
        }
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OtpVerificationScreen(
              userName: _usernameController.text.trim().toLowerCase(),
            ),
          ),
        );
      }
    } else {
      setState(() { _noticeSuccess = false; _inlineMessage = _signInError(authProvider.errorMessage); });
    }
  }

  String _signInError(String? raw) {
    final message = (raw ?? '').toLowerCase();
    if (message.contains('invalid username') || message.contains('invalid credentials') || message.contains('invalid password') || message.contains('unauthorized')) return 'Invalid username or password. Please try again.';
    if (message.contains('deactivated') || message.contains('account is inactive') || message.contains('account is suspended')) return 'This account is inactive. Please contact your administrator.';
    if (message.contains('multiple accounts')) return 'Please sign in using your unique username.';
    if (message.contains('network') || message.contains('connect') || message.contains('socket')) return 'Unable to connect. Check your internet connection and try again.';
    if (message.contains('too long') || message.contains('timeout')) return 'The server took too long to respond. Please try again.';
    return 'Unable to sign in. Please check your details and try again.';
  }

  void _clearError(String _) {
    if (_inlineMessage != null && !_noticeSuccess) setState(() => _inlineMessage = null);
  }

  InputDecoration _buildInputDecoration({
    required String hintText,
    required Widget prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: AppTheme.muted,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: false,
      fillColor: Colors.transparent,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: AppTheme.inputBorder,
      enabledBorder: AppTheme.inputBorder,
      focusedBorder: AppTheme.focusedInputBorder,
      errorBorder: AppTheme.errorInputBorder,
      focusedErrorBorder: AppTheme.focusedErrorInputBorder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: FoodOpAuthLayout.scaffoldBackground(context),
      body: FoodOpAuthLayout(
        desktopMessages: const [
          'Welcome back.',
          'Sign in to manage your production.',
          'Keep inventory and quality in sync.',
          'Your entire operation, together.',
        ],
        child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Image.asset(
                            'assets/images/foodop/logo.png',
                            width: 156,
                            height: 50,
                            fit: BoxFit.contain,
                            semanticLabel: 'Food Op',
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (MediaQuery.sizeOf(context).width < FoodOpAuthLayout.splitWidth) ...[
                        const Text(
                          'Welcome back',
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Sign in to continue to your workspace.',
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppTheme.secondaryInk,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        ] else
                          const Text('Sign in', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: AppTheme.ink, letterSpacing: -0.5)),
                        const SizedBox(height: 20),
                        if (_inlineMessage != null) ...[
                          AuthInlineNotice(message: _inlineMessage!, success: _noticeSuccess),
                          const SizedBox(height: 16),
                        ],
                        if (_inlineMessage == null) const SizedBox(height: 8),

                        // Username Field
                        const Text(
                          'USERNAME',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.secondaryInk,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _usernameController,
                          keyboardType: TextInputType.text,
                          textInputAction: TextInputAction.next,
                          onEditingComplete: _passwordFocus.requestFocus,
                          onChanged: _clearError,
                          autocorrect: false,
                          style: TextStyle(
                            fontSize: FoodOpAuthLayout.inputFontSize(context),
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF3F4F6),
                          ),
                          decoration: _buildInputDecoration(
                            hintText: 'e.g. johndoe',
                            prefixIcon: const Icon(
                              Icons.alternate_email,
                              size: 20,
                              color: AppTheme.muted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Password Field
                        const Text(
                          'PASSWORD',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.secondaryInk,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _passwordController,
                          focusNode: _passwordFocus,
                          textInputAction: TextInputAction.done,
                          onEditingComplete: _handleSignIn,
                          onChanged: _clearError,
                          obscureText: _obscurePassword,
                          style: TextStyle(
                            fontSize: FoodOpAuthLayout.inputFontSize(context),
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF3F4F6),
                          ),
                          decoration: _buildInputDecoration(
                            hintText: '••••••••',
                            prefixIcon: const Icon(
                              Icons.lock_outline,
                              size: 20,
                              color: AppTheme.muted,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 20,
                                color: AppTheme.muted,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Forgot Password Link
                        Align(
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            onTap: () async {
                              final resetSuccessful = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ForgotPasswordScreen(
                                    initialUsername: _usernameController.text.trim(),
                                  ),
                                ),
                              );
                              if (resetSuccessful == true && mounted) {
                                setState(() {
                                  _noticeSuccess = true;
                                  _inlineMessage = 'Password reset successfully. Sign in with your new password.';
                                });
                              }
                            },
                            child: const Text(
                              'Forgot Password?',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Sign In Button
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryActionGreen,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: AppTheme.componentShape,
                            ),
                            onPressed: auth.isLoading ? null : _handleSignIn,
                            child: auth.isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    'Sign In',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Footer: Register link & credits
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.start,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    "Don't have an account? ",
                                    style: TextStyle(
                                      color: AppTheme.secondaryInk,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const SignUpScreen(),
                                        ),
                                      );
                                    },
                                    child: const Text(
                                      'Register',
                                      style: TextStyle(
                                        color: AppTheme.ink,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const SizedBox.shrink(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
      ),
    );
  }
}
