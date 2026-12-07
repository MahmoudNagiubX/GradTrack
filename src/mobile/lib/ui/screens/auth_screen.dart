import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';
import 'id_scan_screen.dart';

/// Manual Sign In & Student Registration screen.
///
/// Google Sign-In and Email OTP are intentionally excluded per Phase M scope.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.session,
    this.initialRegisterMode = false,
  });

  final SessionController session;
  final bool initialRegisterMode;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _nameController = TextEditingController();
  final _studentNumberController = TextEditingController();
  final _passwordController = TextEditingController();

  late bool _isRegister;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  bool _ocrAppliedBanner = false;
  String? _formError;
  Map<String, String> _serverFieldErrors = const {};
  int _shakeTrigger = 0;

  @override
  void initState() {
    super.initState();
    _isRegister = widget.initialRegisterMode;
  }

  @override
  void didUpdateWidget(covariant AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRegisterMode != oldWidget.initialRegisterMode) {
      setState(() {
        _isRegister = widget.initialRegisterMode;
        _formError = null;
        _serverFieldErrors = const {};
        _ocrAppliedBanner = false;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _nameController.dispose();
    _studentNumberController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _toggleMode() {
    setState(() {
      _isRegister = !_isRegister;
      _formError = null;
      _serverFieldErrors = const {};
      _ocrAppliedBanner = false;
    });
  }

  Future<void> _openIdScanHelper() async {
    if (_isSubmitting) return;
    final selection = await Navigator.of(context).push<OcrPrefillSelection>(
      GtTheme.pageRoute<OcrPrefillSelection>(
        builder: (_) =>
            IdScanScreen(authRepository: widget.session.authRepository),
      ),
    );
    if (!mounted || selection == null) return;
    setState(() {
      _nameController.text = selection.fullName;
      _studentNumberController.text = selection.studentNumber;
      _ocrAppliedBanner = true;
      _formError = null;
      _serverFieldErrors = const {};
    });
  }

  String? _validateEmail(String? value) {
    if (_serverFieldErrors['email'] != null) return _serverFieldErrors['email'];
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter your university email.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
      return 'Enter a valid email address.';
    }
    if (trimmed.length > 320) return 'Email must be 320 characters or fewer.';
    return null;
  }

  String? _validateDisplayName(String? value) {
    if (!_isRegister) return null;
    if (_serverFieldErrors['display_name'] != null) {
      return _serverFieldErrors['display_name'];
    }
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter your full name.';
    if (trimmed.length > 160) return 'Name must be 160 characters or fewer.';
    return null;
  }

  String? _validateStudentNumber(String? value) {
    if (!_isRegister) return null;
    if (_serverFieldErrors['student_number'] != null) {
      return _serverFieldErrors['student_number'];
    }
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 40) {
      return 'Student ID must be 40 characters or fewer.';
    }
    if (!RegExp(r'^[A-Za-z0-9_/-]+$').hasMatch(trimmed)) {
      return 'Use only letters, digits, or (-, _, /).';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (_serverFieldErrors['password'] != null) {
      return _serverFieldErrors['password'];
    }
    // Preserve exact characters/spaces. Only new registrations use the
    // Product Owner's eight-character limit; existing login passwords may be
    // longer.
    final raw = value ?? '';
    final characterCount = raw.runes.length;
    if (raw.isEmpty) return 'Enter your password.';
    if (_isRegister && characterCount != 8) {
      return 'Use exactly 8 characters for a new account ($characterCount/8).';
    }
    if (characterCount > 128) {
      return 'Password must be 128 characters or fewer.';
    }
    return null;
  }

  Future<void> _submit() async {
    setState(() {
      _formError = null;
      _serverFieldErrors = const {};
    });

    if (!_formKey.currentState!.validate()) {
      setState(() => _shakeTrigger++);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (_isRegister) {
        await widget.session.register(
          email: _emailController.text,
          displayName: _nameController.text,
          studentNumber: _studentNumberController.text,
          password: _passwordController.text,
        );
      } else {
        await widget.session.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _formError = e.message;
        _serverFieldErrors = e.fieldErrors;
        _shakeTrigger++;
      });
      _formKey.currentState?.validate();
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _openServerSettings() async {
    final controller = TextEditingController(text: widget.session.apiBaseUrl);
    String? errorText;
    bool checking = false;
    String? healthMessage;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                24 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'API Server Connection',
                    style: GtTheme.display(size: 20),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Configure the FastAPI backend URL for development (for example http://127.0.0.1:8000 with adb reverse, or http://10.0.2.2:8000 on an Android emulator).',
                    style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: 'API base URL',
                      hintText: 'http://127.0.0.1:8000',
                      errorText: errorText,
                    ),
                  ),
                  if (healthMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      healthMessage!,
                      style: GtTheme.body(
                        size: 13,
                        weight: FontWeight.w600,
                        color: healthMessage!.startsWith('Connected')
                            ? GtColors.statusNavy
                            : GtColors.supportingRed,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: checking
                              ? null
                              : () async {
                                  final validation = AppConfig.validateBaseUrl(
                                    controller.text,
                                  );
                                  if (validation != null) {
                                    setSheetState(() => errorText = validation);
                                    return;
                                  }
                                  setSheetState(() {
                                    errorText = null;
                                    checking = true;
                                    healthMessage = null;
                                  });
                                  await widget.session.updateApiBaseUrl(
                                    controller.text,
                                  );
                                  try {
                                    final ok = await widget.session
                                        .checkServerHealth();
                                    setSheetState(() {
                                      healthMessage = ok
                                          ? 'Connected: GET /health returned ok'
                                          : 'Unexpected response from /health';
                                    });
                                  } on ApiException catch (e) {
                                    setSheetState(() {
                                      healthMessage = e.message;
                                    });
                                  } finally {
                                    setSheetState(() => checking = false);
                                  }
                                },
                          child: checking
                              ? const GtRingSpinner(
                                  size: 18,
                                  color: GtColors.burgundy,
                                )
                              : const Text('Test /health'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () async {
                            final validation = AppConfig.validateBaseUrl(
                              controller.text,
                            );
                            if (validation != null) {
                              setSheetState(() => errorText = validation);
                              return;
                            }
                            await widget.session.updateApiBaseUrl(
                              controller.text,
                            );
                            if (context.mounted) Navigator.pop(context);
                          },
                          child: const Text('Save URL'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.auth),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const GtWordmark(markSize: 32, fontSize: 20),
                      Row(
                        children: [
                          IconButton(
                            key: const Key('auth_open_welcome_button'),
                            tooltip: 'Welcome screen',
                            onPressed: _isSubmitting
                                ? null
                                : widget.session.openWelcome,
                            icon: const Icon(
                              Icons.auto_stories_outlined,
                              color: GtColors.mutedInk,
                            ),
                          ),
                          IconButton(
                            tooltip: 'View onboarding',
                            onPressed: widget.session.openOnboarding,
                            icon: const Icon(
                              Icons.help_outline_rounded,
                              color: GtColors.mutedInk,
                            ),
                          ),
                          IconButton(
                            tooltip: 'API server settings',
                            onPressed: _openServerSettings,
                            icon: const Icon(
                              Icons.dns_outlined,
                              color: GtColors.mutedInk,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  GtFeatureCard(
                    padding: const EdgeInsets.all(20),
                    borderRadius: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isRegister
                              ? 'STUDENT ACCOUNT'
                              : 'GRADTRACK COMPANION',
                          style: GtTheme.body(
                            size: 12,
                            weight: FontWeight.w700,
                            color: GtColors.roseText,
                            letterSpacing: 1.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _isRegister
                              ? 'Create your student workspace.'
                              : 'Welcome back to your project.',
                          style: GtTheme.display(
                            size: 26,
                            color: GtColors.surfaceWhite,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isRegister
                              ? 'Use your university email and an 8-character password.'
                              : 'Sign in with your university email and password.',
                          style: GtTheme.body(
                            size: 13,
                            color: GtColors.roseText,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (_formError != null) ...[
                    GtShakeError(
                      shakeTrigger: _shakeTrigger,
                      child: GtErrorBanner(message: _formError!),
                    ),
                    const SizedBox(height: 16),
                  ],
                  GtShakeError(
                    shakeTrigger: _shakeTrigger,
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_isRegister) ...[
                            Container(
                              key: const Key('auth_scan_id_card'),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: GtColors.softBlush,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: GtColors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.badge_outlined,
                                        size: 20,
                                        color: GtColors.burgundy,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Optional university ID scan',
                                          style: GtTheme.body(
                                            size: 14,
                                            weight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Suggests your English name and student ID. Review both before saving; the image is not stored.',
                                    style: GtTheme.body(
                                      size: 12,
                                      color: GtColors.mutedInk,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    key: const Key('auth_scan_id_button'),
                                    onPressed: _isSubmitting
                                        ? null
                                        : _openIdScanHelper,
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: GtColors.surfaceWhite,
                                      minimumSize: const Size(48, 44),
                                    ),
                                    icon: const Icon(
                                      Icons.document_scanner_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Scan university ID'),
                                  ),
                                ],
                              ),
                            ),
                            if (_ocrAppliedBanner) ...[
                              const SizedBox(height: 12),
                              Container(
                                key: const Key('auth_ocr_suggestion_banner'),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: GtColors.statusBlueBg,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.info_outline_rounded,
                                      size: 18,
                                      color: GtColors.statusCobalt,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Suggested values added. Review and edit before creating your account.',
                                        style: GtTheme.body(
                                          size: 12.5,
                                          weight: FontWeight.w600,
                                          color: GtColors.statusNavy,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            _FieldLabel('Full name'),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: const Key('auth_name_field'),
                              controller: _nameController,
                              textInputAction: TextInputAction.next,
                              validator: _validateDisplayName,
                              decoration: const InputDecoration(
                                hintText: 'Your full name',
                              ),
                            ),
                            const SizedBox(height: 14),
                            _FieldLabel('Student ID (optional)'),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: const Key('auth_student_number_field'),
                              controller: _studentNumberController,
                              textInputAction: TextInputAction.next,
                              validator: _validateStudentNumber,
                              decoration: const InputDecoration(
                                hintText: 'University student ID',
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          _FieldLabel('University email'),
                          const SizedBox(height: 6),
                          TextFormField(
                            key: const Key('auth_email_field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            validator: _validateEmail,
                            decoration: const InputDecoration(
                              hintText: 'student@university.edu',
                            ),
                          ),
                          const SizedBox(height: 14),
                          _FieldLabel('Password'),
                          const SizedBox(height: 6),
                          TextFormField(
                            key: const Key('auth_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) =>
                                _isSubmitting ? null : _submit(),
                            validator: _validatePassword,
                            decoration: InputDecoration(
                              hintText: _isRegister
                                  ? '8 characters exactly'
                                  : 'Your password',
                              helperText: _isRegister
                                  ? 'Choose a unique 8-character password.'
                                  : null,
                              helperMaxLines: 1,
                              helperStyle: GtTheme.body(
                                size: 12,
                                color: GtColors.mutedInk,
                              ),
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () {
                                  setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  );
                                },
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: GtColors.mutedInk,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          SizedBox(
                            height: 54,
                            child: FilledButton(
                              key: const Key('auth_submit_button'),
                              onPressed: _isSubmitting ? null : _submit,
                              child: _isSubmitting
                                  ? Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const GtRingSpinner(
                                          size: 20,
                                          color: GtColors.surfaceWhite,
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          _isRegister
                                              ? 'Creating account…'
                                              : 'Signing in…',
                                        ),
                                      ],
                                    )
                                  : Text(
                                      _isRegister
                                          ? 'Create account'
                                          : 'Sign in',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Text(
                        _isRegister
                            ? 'Already have an account?'
                            : 'New to GradTrack?',
                        style: GtTheme.body(size: 14, color: GtColors.mutedInk),
                      ),
                      TextButton(
                        key: const Key('auth_toggle_mode_button'),
                        onPressed: _isSubmitting ? null : _toggleMode,
                        child: Text(
                          _isRegister ? 'Sign in' : 'Create an account',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      'Server: ${widget.session.apiBaseUrl}',
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GtTheme.body(
        size: 14,
        weight: FontWeight.w600,
        color: GtColors.ink,
      ),
    );
  }
}
