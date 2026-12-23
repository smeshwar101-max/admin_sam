import 'package:flutter/material.dart';
import '../../controllers/app_workspace_controller.dart';
import '../../repositories/api_workspace_repository.dart';
import '../../services/audit_log_service.dart';
import '../../widgets/sam_brand_logo.dart';

class AdminLoginScreen extends StatefulWidget {
  final AppWorkspaceController controller;
  final ApiWorkspaceRepository apiRepository;
  final VoidCallback onLoginSuccess;

  const AdminLoginScreen({
    super.key,
    required this.controller,
    required this.apiRepository,
    required this.onLoginSuccess,
  });

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final audit = AuditLogService(
      baseUrl: widget.apiRepository.baseUrl,
      authToken: widget.apiRepository.authToken,
    );

    try {
      final user = await widget.apiRepository.loginWithCredentials(
        phoneOrEmail: _identifierCtrl.text.trim(),
        password: _passwordCtrl.text,
      );

      widget.controller.setCurrentAdmin(user);
      await audit.record(
        actionType: AuditActionType.login,
        actorId: user.id,
        details: {'identifier': _identifierCtrl.text.trim()},
      );

      if (!mounted) return;
      widget.onLoginSuccess();
    } catch (e) {
      await audit.record(
        actionType: AuditActionType.loginFailed,
        actorId: _identifierCtrl.text.trim(),
        details: {'error': e.toString()},
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('HttpException: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: SamBrandLogo(size: 72)),
                        const SizedBox(height: 16),
                        Text(
                          'تسجيل الدخول - إدارة سام إنرجي',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _identifierCtrl,
                          decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني أو رقم الهاتف',
                            prefixIcon: Icon(Icons.person_outline),
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'يرجى إدخال البريد الإلكتروني أو رقم الهاتف'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _passwordCtrl,
                          obscureText: _obscurePassword,
                          decoration: InputDecoration(
                            labelText: 'كلمة المرور',
                            prefixIcon: const Icon(Icons.lock_outline),
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'يرجى إدخال كلمة المرور'
                              : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            style: TextStyle(color: Colors.red.shade800),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _isSubmitting ? null : _submit,
                          child: _isSubmitting
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text('تسجيل الدخول'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
