import '../../widgets/food_op_auth_layout.dart';
import '../../core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';

enum ForgotPasswordStep {
  enterUsername,
  findUsernames,
  verifyAndReset,
}

class ForgotPasswordScreen extends StatefulWidget {
  final String? initialUsername;
  final String? initialEmail;

  const ForgotPasswordScreen({
    super.key,
    this.initialUsername,
    this.initialEmail,
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _usernameFormKey = GlobalKey<FormState>();
  final _emailLookupFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();

  final _usernameController = TextEditingController();
  final _emailLookupController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  ForgotPasswordStep _currentStep = ForgotPasswordStep.enterUsername;
  List<Map<String, dynamic>> _foundUsers = [];
  String? _maskedEmail;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialUsername != null && widget.initialUsername!.isNotEmpty) {
      if (widget.initialUsername!.contains('@')) {
        _emailLookupController.text = widget.initialUsername!;
      } else {
        _usernameController.text = widget.initialUsername!;
      }
    }
    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailLookupController.text = widget.initialEmail!;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailLookupController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSendResetCode([String? usernameToReset]) async {
    final username = (usernameToReset ?? _usernameController.text).trim().toLowerCase();
    if (username.isEmpty) {
      if (!_usernameFormKey.currentState!.validate()) return;
      return;
    }

    _usernameController.text = username;

    final auth = context.read<AuthProvider>();
    final result = await auth.requestPasswordReset(username);
    if (!mounted) return;

    if (result != null) {
      setState(() {
        _maskedEmail = result['masked_email'] ?? result['email_address'];
        _currentStep = ForgotPasswordStep.verifyAndReset;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _maskedEmail != null
                ? 'Verification code sent to registered email ($_maskedEmail)'
                : 'Verification code sent to registered email address for @$username',
          ),
          backgroundColor: Color(0xFF394653),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Failed to send reset code'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _handleFindUsernames() async {
    if (!_emailLookupFormKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final email = _emailLookupController.text.trim().toLowerCase();

    final users = await auth.findUsernamesByEmail(email);
    if (!mounted) return;

    if (users != null && users.isNotEmpty) {
      setState(() {
        _foundUsers = users;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Found ${users.length} username(s) associated with $email'),
          backgroundColor: Color(0xFF394653),
        ),
      );
    } else {
      setState(() => _foundUsers = []);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'No accounts found for this email address'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _handleResetPassword() async {
    if (!_resetFormKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final username = _usernameController.text.trim().toLowerCase();
    final otp = _otpController.text.trim();
    final newPassword = _passwordController.text;

    final success = await auth.resetPassword(
      username: username,
      otpCode: otp,
      newPassword: newPassword,
    );

    if (!mounted) return;

    if (success) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Password reset failed'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: FoodOpAuthLayout.scaffoldBackground(context),
      body: FoodOpAuthLayout(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: Image.asset('assets/images/foodop/logo.png', width: 156, height: 50, fit: BoxFit.contain, semanticLabel: 'Food Op')),
            const SizedBox(height: 20),
            _buildCurrentStep(auth),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStep(AuthProvider auth) {
    switch (_currentStep) {
      case ForgotPasswordStep.enterUsername:
        return _buildUsernameForm(auth);
      case ForgotPasswordStep.findUsernames:
        return _buildFindUsernamesForm(auth);
      case ForgotPasswordStep.verifyAndReset:
        return _buildResetForm(auth);
    }
  }

  // -------------------------------------------------------------
  // STEP 1: Enter Username Form
  // -------------------------------------------------------------
  Widget _buildUsernameForm(AuthProvider auth) {
    return Form(
      key: _usernameFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Reset Password',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: AppTheme.ink,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Enter your username and we will send a 6-digit verification code to the registered email address.',
            style: TextStyle(fontSize: 13.5, color: AppTheme.secondaryInk, height: 1.45),
          ),
          const SizedBox(height: 24),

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
          const SizedBox(height: 6),
          TextFormField(
            controller: _usernameController,
            keyboardType: TextInputType.text,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: FoodOpAuthLayout.inputFontSize(context)),
            decoration: InputDecoration(
              hintText: 'e.g. johndoe',
              prefixIcon: const Icon(Icons.alternate_email, size: 20, color: AppTheme.muted),
              filled: false,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: AppTheme.inputBorder,
              enabledBorder: AppTheme.inputBorder,
              focusedBorder: AppTheme.focusedInputBorder,
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Username is required';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),

          // Option: Forgot Username? Find by email
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              borderRadius: AppTheme.componentCorners,
              onTap: () {
                setState(() {
                  _foundUsers = [];
                  _currentStep = ForgotPasswordStep.findUsernames;
                });
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_rounded, size: 16, color: AppTheme.ink),
                    SizedBox(width: 6),
                    Text(
                      'Forgot your username? Find by email',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Send Reset Code Button
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryActionGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: AppTheme.componentShape,
            ),
            onPressed: auth.isLoading ? null : () => _handleSendResetCode(),
            child: auth.isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Send Reset Code',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
          ),
          const SizedBox(height: 16),

          // Back to Sign In
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Back to Sign In',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // STEP 2: Find Usernames by Email Form
  // -------------------------------------------------------------
  Widget _buildFindUsernamesForm(AuthProvider auth) {
    return Form(
      key: _emailLookupFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Find Your Username',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: AppTheme.ink,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Enter your registered email address to retrieve all usernames associated with your account.',
            style: TextStyle(fontSize: 13.5, color: AppTheme.secondaryInk, height: 1.45),
          ),
          const SizedBox(height: 24),

          // Email Input
          const Text(
            'REGISTERED EMAIL ADDRESS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.secondaryInk,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _emailLookupController,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: FoodOpAuthLayout.inputFontSize(context)),
            decoration: InputDecoration(
              hintText: 'operator@example.com',
              prefixIcon: const Icon(Icons.email_outlined, size: 20, color: AppTheme.muted),
              filled: false,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: AppTheme.inputBorder,
              enabledBorder: AppTheme.inputBorder,
              focusedBorder: AppTheme.focusedInputBorder,
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) return 'Email address is required';
              if (!val.contains('@')) return 'Enter a valid email address';
              return null;
            },
          ),
          const SizedBox(height: 20),

          // Find Usernames Button
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryActionGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: AppTheme.componentShape,
            ),
            onPressed: auth.isLoading ? null : _handleFindUsernames,
            child: auth.isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Find Usernames',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
          ),
          const SizedBox(height: 16),

          // Found Usernames List
          if (_foundUsers.isNotEmpty) ...[
            const Divider(color: AppTheme.workspaceBorder, height: 32),
            Row(
              children: [
                const Icon(Icons.check_circle_outline, size: 18, color: AppTheme.ink),
                const SizedBox(width: 8),
                Text(
                  'Accounts Assigned (${_foundUsers.length}):',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Tap any account below to send a reset code and reset password:',
              style: TextStyle(fontSize: 12, color: AppTheme.secondaryInk),
            ),
            const SizedBox(height: 14),

            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _foundUsers.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (ctx, index) {
                final u = _foundUsers[index];
                final uName = u['user_name'] ?? '';
                final fName = u['full_name'] ?? uName;

                return InkWell(
                  borderRadius: AppTheme.componentCorners,
                  onTap: () => _handleSendResetCode(uName),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.softSurface,
                      borderRadius: AppTheme.componentCorners,
                      border: Border.all(color: AppTheme.strongBorder),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: AppTheme.ink.withValues(alpha: 0.15),
                          child: Text(
                            uName.isNotEmpty ? uName[0].toUpperCase() : '?',
                            style: TextStyle(
                              fontSize: FoodOpAuthLayout.inputFontSize(context),
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '@$uName',
                                style: TextStyle(
                                  fontSize: FoodOpAuthLayout.inputFontSize(context),
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                fName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.secondaryInk,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Color(0xFF394653),
                            borderRadius: AppTheme.componentCorners,
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Reset',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(Icons.arrow_forward, size: 12, color: Colors.white),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],

          const SizedBox(height: 20),

          // Back to Username Screen
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                setState(() => _currentStep = ForgotPasswordStep.enterUsername);
              },
              icon: const Icon(Icons.arrow_back, size: 16, color: Colors.white),
              label: const Text(
                'Back to Username Reset',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // STEP 3: Verify OTP and Set New Password Form
  // -------------------------------------------------------------
  Widget _buildResetForm(AuthProvider auth) {
    final username = _usernameController.text.trim();

    return Form(
      key: _resetFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Set new password', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: AppTheme.ink, letterSpacing: -0.5)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.softSurface,
              borderRadius: AppTheme.componentCorners,
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.mark_email_read_outlined, color: AppTheme.ink, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Resetting Password for: @$username',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _maskedEmail != null
                            ? 'Verification code sent to registered email ($_maskedEmail)'
                            : 'A 6-digit code was sent to the email associated with this username.',
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.ink),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // OTP Code
          const Text(
            '6-DIGIT VERIFICATION CODE *',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.secondaryInk,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.bold),
            decoration: InputDecoration(
              hintText: '••••••',
              counterText: '',
              prefixIcon: const Icon(Icons.password, size: 20, color: AppTheme.muted),
              filled: false,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: AppTheme.inputBorder,
              enabledBorder: AppTheme.inputBorder,
              focusedBorder: AppTheme.focusedInputBorder,
            ),
            validator: (val) {
              if (val == null || val.trim().length != 6) {
                return 'Enter the complete 6-digit code';
              }
              return null;
            },
          ),
          const SizedBox(height: 18),

          // New Password
          const Text(
            'NEW PASSWORD *',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.secondaryInk,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: FoodOpAuthLayout.inputFontSize(context)),
            decoration: InputDecoration(
              hintText: '••••••••',
              prefixIcon: const Icon(Icons.lock_outline, size: 20, color: AppTheme.muted),
              filled: false,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: AppTheme.inputBorder,
              enabledBorder: AppTheme.inputBorder,
              focusedBorder: AppTheme.focusedInputBorder,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 20,
                  color: AppTheme.muted,
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (val) {
              if (val == null || val.length < 6) {
                return 'Password must be at least 6 characters';
              }
              return null;
            },
          ),
          const SizedBox(height: 18),

          // Confirm Password
          const Text(
            'CONFIRM NEW PASSWORD *',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.secondaryInk,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirmPassword,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: FoodOpAuthLayout.inputFontSize(context)),
            decoration: InputDecoration(
              hintText: '••••••••',
              prefixIcon: const Icon(Icons.lock_outline, size: 20, color: AppTheme.muted),
              filled: false,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: AppTheme.inputBorder,
              enabledBorder: AppTheme.inputBorder,
              focusedBorder: AppTheme.focusedInputBorder,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: AppTheme.muted,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
              ),
            ),
            validator: (val) {
              if (val != _passwordController.text) {
                return 'Passwords do not match';
              }
              return null;
            },
          ),
          const SizedBox(height: 26),

          // Submit Reset Button
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryActionGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: AppTheme.componentShape,
            ),
            onPressed: auth.isLoading ? null : _handleResetPassword,
            child: auth.isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Reset Password & Sign In',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
          ),
          const SizedBox(height: 16),

          // Change Username or Resend Code
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: () {
                  setState(() => _currentStep = ForgotPasswordStep.enterUsername);
                },
                child: const Text(
                  'Change Username',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: auth.isLoading ? null : () => _handleSendResetCode(),
                child: const Text(
                  'Resend Code',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
