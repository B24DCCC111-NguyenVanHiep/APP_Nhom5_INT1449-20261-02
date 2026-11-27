import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/auth_repository.dart';
import '../logic/auth_controller.dart';
import '../models/app_user.dart';
import 'stepflow_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    this.repository,
    this.initialRegisterMode = false,
  });

  final AuthRepository? repository;
  final bool initialRegisterMode;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  late bool _isRegister;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _localBusy = false;
  String? _localError;

  AuthRepository? get _repo {
    if (widget.repository != null) return widget.repository;
    try {
      return Provider.of<AuthRepository>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  AuthController? get _controller {
    try {
      return Provider.of<AuthController>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _isRegister = widget.initialRegisterMode;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _switchMode(bool toRegister) {
    final busy = _controller?.busy ?? _localBusy;
    if (_isRegister == toRegister || busy) return;
    _controller?.clearError();
    setState(() {
      _isRegister = toRegister;
      _localError = null;
    });
  }

  void _onManualAuthSuccess(AppUser? user) {
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop<AppUser?>(user);
    }
  }

  Future<void> _submitForm() async {
    final ctrl = _controller;
    if ((ctrl?.busy ?? false) || _localBusy) return;

    ctrl?.clearError();
    setState(() => _localError = null);

    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirmPassword = _confirmCtrl.text;

    if (ctrl != null) {
      if (_isRegister) {
        await ctrl.signUp(
          displayName: name,
          email: email,
          password: password,
          confirmPassword: confirmPassword,
        );
      } else {
        await ctrl.signIn(
          email: email,
          password: password,
        );
      }
      return;
    }

    final repo = _repo;
    if (repo == null) return;

    setState(() => _localBusy = true);
    try {
      final account = _isRegister
          ? await repo.register(
              name: name,
              email: email,
              password: password,
            )
          : await repo.login(
              email: email,
              password: password,
            );
      if (!mounted) return;
      setState(() => _localBusy = false);
      _onManualAuthSuccess(account);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _localBusy = false;
        _localError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _localBusy = false;
        _localError = 'Đã có lỗi xảy ra. Vui lòng thử lại.';
      });
    }
  }

  InputDecoration _buildInputDecoration({
    required String label,
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(
        fontSize: 13,
        color: StepFlowTheme.textSecondary,
      ),
      hintStyle: const TextStyle(
        fontSize: 13,
        color: Color(0xFF94A3B8),
      ),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      prefixIcon: Icon(
        prefixIcon,
        size: 20,
        color: StepFlowTheme.primaryDark,
      ),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: StepFlowTheme.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: StepFlowTheme.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: StepFlowTheme.primary,
          width: 1.6,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.red.shade600),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.red.shade600, width: 1.6),
      ),
    );
  }

  Widget _buildTopHeader(bool isBusy) {
    final canPop = Navigator.of(context).canPop();
    return Row(
      children: [
        if (canPop) ...[
          IconButton(
            tooltip: 'Quay lại',
            onPressed: isBusy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: StepFlowTheme.textPrimary,
              side: const BorderSide(color: StepFlowTheme.border),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'STEPFLOW',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                  color: StepFlowTheme.primaryDark,
                ),
              ),
              Text(
                _isRegister ? 'Tạo tài khoản' : 'Đăng nhập',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: StepFlowTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModeSwitcher() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: StepFlowTheme.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTabButton(
              label: 'Đăng nhập',
              selected: !_isRegister,
              onTap: () => _switchMode(false),
            ),
          ),
          Expanded(
            child: _ModeTabButton(
              label: 'Đăng ký',
              selected: _isRegister,
              onTap: () => _switchMode(true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoticeBanner({
    required String message,
    required bool isWarning,
  }) {
    final bg = isWarning ? Colors.amber.shade50 : Colors.red.shade50;
    final border = isWarning ? Colors.amber.shade300 : Colors.red.shade200;
    final fg = isWarning ? Colors.amber.shade900 : Colors.red.shade700;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(
            isWarning
                ? Icons.info_outline_rounded
                : Icons.error_outline_rounded,
            size: 18,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthCard({
    required bool isBusy,
    required String? errorMessage,
    required String? kickOutMessage,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: StepFlowTheme.border),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: const BoxDecoration(
                    color: StepFlowTheme.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isRegister
                        ? Icons.person_add_alt_1_rounded
                        : Icons.verified_user_rounded,
                    size: 20,
                    color: StepFlowTheme.primaryDark,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tài khoản StepFlow',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: StepFlowTheme.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Đăng nhập để theo dõi bước chân, tạo nhóm & xem bảng xếp hạng',
                        style: TextStyle(
                          fontSize: 12,
                          color: StepFlowTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            if (kickOutMessage != null && kickOutMessage.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildNoticeBanner(message: kickOutMessage, isWarning: true),
            ],

            const SizedBox(height: 16),
            _buildModeSwitcher(),
            const SizedBox(height: 18),

            if (_isRegister) ...[
              TextFormField(
                controller: _nameCtrl,
                enabled: !isBusy,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => _controller?.clearError(),
                decoration: _buildInputDecoration(
                  label: 'Tên hiển thị',
                  hint: 'VD: Nguyễn Minh Anh',
                  prefixIcon: Icons.person_outline_rounded,
                ),
                validator: (val) =>
                    _isRegister ? AuthController.validateName(val) : null,
              ),
              const SizedBox(height: 12),
            ],

            TextFormField(
              controller: _emailCtrl,
              enabled: !isBusy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              onChanged: (_) => _controller?.clearError(),
              decoration: _buildInputDecoration(
                label: 'Email',
                hint: 'tenban@email.com',
                prefixIcon: Icons.mail_outline_rounded,
              ),
              validator: AuthController.validateEmail,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _passwordCtrl,
              enabled: !isBusy,
              obscureText: _obscurePassword,
              textInputAction:
                  _isRegister ? TextInputAction.next : TextInputAction.done,
              onChanged: (_) => _controller?.clearError(),
              onFieldSubmitted: _isRegister ? null : (_) => _submitForm(),
              decoration: _buildInputDecoration(
                label: 'Mật khẩu',
                hint: _isRegister
                    ? 'Ít nhất ${AuthController.minPasswordLength} ký tự'
                    : 'Nhập mật khẩu của bạn',
                prefixIcon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  onPressed: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: StepFlowTheme.textSecondary,
                  ),
                ),
              ),
              validator: (val) {
                if (!_isRegister) {
                  return (val == null || val.isEmpty)
                      ? 'Vui lòng nhập mật khẩu'
                      : null;
                }
                return AuthController.validatePassword(val);
              },
            ),

            if (_isRegister) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmCtrl,
                enabled: !isBusy,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                onChanged: (_) => _controller?.clearError(),
                onFieldSubmitted: (_) => _submitForm(),
                decoration: _buildInputDecoration(
                  label: 'Xác nhận mật khẩu',
                  hint: 'Nhập lại mật khẩu',
                  prefixIcon: Icons.lock_reset_rounded,
                  suffixIcon: IconButton(
                    tooltip: _obscureConfirm ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    onPressed: () {
                      setState(() => _obscureConfirm = !_obscureConfirm);
                    },
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: StepFlowTheme.textSecondary,
                    ),
                  ),
                ),
                validator: (val) =>
                    AuthController.validateConfirm(_passwordCtrl.text, val),
              ),
            ],

            if (errorMessage != null && errorMessage.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildNoticeBanner(message: errorMessage, isWarning: false),
            ],

            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: StepFlowTheme.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
                elevation: 0,
              ),
              onPressed: isBusy ? null : _submitForm,
              child: isBusy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _isRegister ? 'Tạo tài khoản' : 'Đăng nhập',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AuthController? watchedCtrl;
    try {
      watchedCtrl = context.watch<AuthController>();
    } catch (_) {}

    final isBusy = watchedCtrl?.busy ?? _localBusy;
    final errorMessage = watchedCtrl?.formError ?? _localError;
    final kickOutMessage = watchedCtrl?.kickOutMessage;

    return Scaffold(
      backgroundColor: StepFlowTheme.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _buildTopHeader(isBusy),
            const SizedBox(height: 16),
            _buildAuthCard(
              isBusy: isBusy,
              errorMessage: errorMessage,
              kickOutMessage: kickOutMessage,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
            color: selected
                ? StepFlowTheme.primaryDark
                : StepFlowTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}
