import 'package:flutter/material.dart';
import '../../controllers/app_workspace_controller.dart';
import '../../models/audit_log_entry.dart';
import '../../repositories/api_workspace_repository.dart';
import '../../services/audit_log_service.dart';
import '../../widgets/bootstrap_debug_helper.dart';
import '../../widgets/sam_brand_logo.dart';

class AdminLoginScreen extends StatefulWidget {
  final AppWorkspaceController controller;
  final ApiWorkspaceRepository apiRepository;
  final AuditLogService? auditService;
  final VoidCallback onLoginSuccess;

  const AdminLoginScreen({
    super.key,
    required this.controller,
    required this.apiRepository,
    this.auditService,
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
    final identifier = _identifierCtrl.text.trim();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final user = await widget.apiRepository.loginWithCredentials(
        phoneOrEmail: identifier,
        password: _passwordCtrl.text,
      );

      widget.controller.setCurrentAdmin(user);
      if (!mounted) return;

      final token = (widget.apiRepository.authToken ?? '').trim();
      await runBootstrapDebug(
        context,
        token,
        onLoaded: (stores, studies, orders) {
          final dynamic dynController = widget.controller;
          try {
            dynController.applyBootstrapData?.call(stores, studies, orders);
          } catch (_) {}
        },
      );

      if (!mounted) return;
      widget.onLoginSuccess();
    } catch (e) {
      final cleanError = e.toString().replaceFirst('HttpException: ', '');

      await widget.auditService?.record(
        appName: 'admin_sam',
        actorId: identifier.isEmpty ? 'unknown' : identifier,
        actorName: identifier.isEmpty ? 'مستخدم غير معروف' : identifier,
        actorRole: 'unauthenticated',
        actionType: AuditActionType.loginFailed,
        summary: 'فشل تسجيل الدخول للحساب ($identifier): $cleanError',
        targetId: identifier.isEmpty ? null : identifier,
        success: false,
      );

      if (!mounted) return;
      setState(() {
        _errorMessage = cleanError;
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
                        const SizedBox(height: 6),
                        Text(
                          'أدخل البريد الإلكتروني أو رقم الهاتف وكلمة المرور للمتابعة',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _identifierCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني أو رقم الهاتف',
                            prefixIcon: Icon(Icons.person_outline),
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'يرجى إدخال البريد الإلكتروني أو رقم الهاتف';
                            }
                            return null;
                          },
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
                              onPressed: () {
                                setState(
                                  () => _obscurePassword = !_obscurePassword,
                                );
                              },
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.isEmpty) {
                              return 'يرجى إدخال كلمة المرور';
                            }
                            return null;
                          },
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.red.shade200),
                            ),
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(color: Colors.red.shade800),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _isSubmitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'تسجيل الدخول',
                                  style: TextStyle(fontSize: 16),
                                ),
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
