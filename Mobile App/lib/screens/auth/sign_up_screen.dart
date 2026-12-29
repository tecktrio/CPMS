import '../../widgets/food_op_auth_layout.dart';
import '../../core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import 'otp_verification_screen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _usernameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _usernameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isLoading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final success = await authProvider.signUp(
      userName: _usernameController.text.trim().toLowerCase(),
      fullName: _nameController.text,
      email: _emailController.text,
      password: _passwordController.text,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration successful! OTP sent to your email.'),
          backgroundColor: Color(0xFF394653),
        ),
      );

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OtpVerificationScreen(
            userName: _usernameController.text.trim().toLowerCase(),
            emailAddress: _emailController.text.trim().toLowerCase(),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(authProvider.errorMessage ?? 'Sign up failed'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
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
        child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(alignment: Alignment.centerLeft, child: Image.asset('assets/images/foodop/logo.png', width: 156, height: 50, fit: BoxFit.contain, semanticLabel: 'Food Op')),
                        const SizedBox(height: 20),
                        // Headline & Subtitle
                        const Text(
                          'Create your account',
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF3F4F6),
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Register to access your organization\'s inventory, store rooms, and production.',
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            color: AppTheme.secondaryInk,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Full Name Field
                        const Text(
                          'FULL NAME',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.secondaryInk,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          onEditingComplete: _usernameFocus.requestFocus,
                          style: TextStyle(
                            fontSize: FoodOpAuthLayout.inputFontSize(context),
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF3F4F6),
                          ),
                          decoration: _buildInputDecoration(
                            hintText: 'Jane Doe',
                            prefixIcon: const Icon(
                              Icons.person_outline,
                              size: 20,
                              color: AppTheme.muted,
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Full name is required';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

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
                          focusNode: _usernameFocus,
                          textInputAction: TextInputAction.next,
                          onEditingComplete: _emailFocus.requestFocus,
                          keyboardType: TextInputType.text,
                          autocorrect: false,
                          style: TextStyle(
                            fontSize: FoodOpAuthLayout.inputFontSize(context),
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF3F4F6),
                          ),
                          decoration: _buildInputDecoration(
                            hintText: 'e.g. janedoe (globally unique)',
                            prefixIcon: const Icon(
                              Icons.alternate_email,
                              size: 20,
                              color: AppTheme.muted,
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Username is required';
                            }
                            if (val.trim().length < 3) {
                              return 'Username must be at least 3 characters';
                            }
                            if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(val.trim())) {
                              return 'Username can only contain letters, numbers, _, ., -';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

                        // Email Address Field
                        const Text(
                          'EMAIL ADDRESS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.secondaryInk,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _emailController,
                          focusNode: _emailFocus,
                          textInputAction: TextInputAction.next,
                          onEditingComplete: _passwordFocus.requestFocus,
                          keyboardType: TextInputType.emailAddress,
                          style: TextStyle(
                            fontSize: FoodOpAuthLayout.inputFontSize(context),
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF3F4F6),
                          ),
                          decoration: _buildInputDecoration(
                            hintText: 'jane@example.com',
                            prefixIcon: const Icon(
                              Icons.mail_outline,
                              size: 20,
                              color: AppTheme.muted,
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Email is required';
                            }
                            if (!val.contains('@')) return 'Enter a valid email';
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

                        // Password Field
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: const [
                            Text(
                              'PASSWORD',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.secondaryInk,
                                letterSpacing: 0.5,
                              ),
                            ),
                            Text(
                              'Min. 6 characters',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.secondaryInk,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _passwordController,
                          focusNode: _passwordFocus,
                          textInputAction: TextInputAction.done,
                          onEditingComplete: _handleSignUp,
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
                          validator: (val) {
                            if (val == null || val.length < 6) {
                              return 'Password must be at least 6 characters';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 28),

                        // Register & Send OTP Button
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
                            onPressed: auth.isLoading ? null : _handleSignUp,
                            child: auth.isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const FittedBox(fit: BoxFit.scaleDown, child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Register & Send OTP',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Icon(
                                        Icons.arrow_forward,
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                    ],
                                  )),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Footer: Already have an account? Sign In & credits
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
                                    'Already have an account? ',
                                    style: TextStyle(
                                      color: AppTheme.secondaryInk,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => Navigator.pop(context),
                                    child: const Text(
                                      'Sign In',
                                      style: TextStyle(
                                        color: AppTheme.ink,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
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
