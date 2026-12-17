import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'widgets/login_session_dialog.dart';

const String kSamApiBaseUrl = String.fromEnvironment(
  'SAM_API_BASE_URL',
  defaultValue: '',
);
const String kSamApiAuthToken = String.fromEnvironment(
  'SAM_API_AUTH_TOKEN',
  defaultValue: '',
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SamEnergyWorkspaceApp());
}

class SamEnergyWorkspaceApp extends StatefulWidget {
  const SamEnergyWorkspaceApp({super.key});

  @override
  State<SamEnergyWorkspaceApp> createState() => _SamEnergyWorkspaceAppState();
}

class _SamEnergyWorkspaceAppState extends State<SamEnergyWorkspaceApp> {
  Map<String, dynamic>? _session;
  bool _dialogShown = false;
  String? _apiStatus;
  bool _loadingApi = false;

  static const Map<String, String> _permissionLabels = {
    'manage_users': 'إدارة المستخدمين والصلاحيات',
    'create_store': 'إضافة متجر جديد',
    'manage_stores': 'إدارة وتعديل المتاجر',
    'manage_own_products': 'إدارة منتجات المتجر الخاص',
    'manage_products': 'إدارة منتجات جميع المتاجر',
    'edit_prices': 'تعديل الأسعار',
    'create_study': 'إجراء وحفظ الدراسات',
    'submit_order': 'إرسال فواتير الشراء',
    'manage_orders': 'اعتماد أو رفض الفواتير',
  };

  final List<Map<String, dynamic>> _stores = [
    {
      'id': 's_sam_energy',
      'name': 'متجر سام إنرجي الرئيسي',
      'city': 'صنعاء',
      'isActive': true,
    },
    {
      'id': 's_taiz_branch',
      'name': 'فرع تعز للطاقة الشمسية',
      'city': 'تعز',
      'isActive': true,
    },
  ];

  final List<Map<String, dynamic>> _users = [
    {
      'id': 'usr_admin_1',
      'name': 'مدير النظام الرئيسي',
      'role': 'admin',
      'storeId': null,
      'isActive': true,
      'permissions': <String>[
        'manage_users',
        'create_store',
        'manage_stores',
        'manage_own_products',
        'manage_products',
        'edit_prices',
        'create_study',
        'submit_order',
        'manage_orders',
      ],
    },
    {
      'id': 'usr_store_1',
      'name': 'صادق مشوار (مسؤول متجر سام)',
      'role': 'store',
      'storeId': 's_sam_energy',
      'isActive': true,
      'permissions': <String>[
        'manage_own_products',
        'edit_prices',
        'manage_orders',
        'create_study',
        'submit_order',
      ],
    },
    {
      'id': 'usr_user_1',
      'name': 'مهندس دراسات الطاقة',
      'role': 'user',
      'storeId': null,
      'isActive': true,
      'permissions': <String>[
        'create_study',
        'submit_order',
      ],
    },
  ];

  final List<Map<String, dynamic>> _studies = [];
  final List<Map<String, dynamic>> _orders = [];

  bool _hasPermission(String perm) {
    final sess = _session;
    if (sess == null || sess['isActive'] != true) return false;
    final role = (sess['role'] ?? 'user').toString();
    if (role == 'admin') return true;
    final perms = (sess['permissions'] as List?)?.map((e) => e.toString()).toList() ?? const [];
    return perms.contains(perm);
  }

  Future<void> _testApiConnection(Map<String, dynamic> session) async {
    final baseUrl = kSamApiBaseUrl.trim();
    if (baseUrl.isEmpty) {
      setState(() {
        _apiStatus =
            'الوضع الحالي: محلي (SQLite / Local) — لم يتم تمرير SAM_API_BASE_URL';
      });
      return;
    }

    setState(() {
      _loadingApi = true;
      _apiStatus = 'جاري الاتصال بالخادم: $baseUrl ...';
    });

    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 8);
      final uri = Uri.parse('$baseUrl/api/workspace/bootstrap');
      final req = await client.getUrl(uri);
      req.headers.set('x-user-role', (session['role'] ?? 'user').toString());
      req.headers.set('x-user-id', (session['id'] ?? '').toString());
      if (session['storeId'] != null) {
        req.headers.set('x-store-id', session['storeId'].toString());
      }
      if (kSamApiAuthToken.trim().isNotEmpty) {
        req.headers.set('Authorization', 'Bearer ${kSamApiAuthToken.trim()}');
      }
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      client.close();

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        setState(() {
          _loadingApi = false;
          _apiStatus = 'متصل بالخادم بنجاح (${resp.statusCode})';
        });
      } else {
        setState(() {
          _loadingApi = false;
          _apiStatus = 'استجابة الخادم (${resp.statusCode}): $body';
        });
      }
    } catch (e) {
      setState(() {
        _loadingApi = false;
        _apiStatus = 'تعذر الوصول إلى الخادم: $e';
      });
    }
  }

  void _openLoginDialog(BuildContext ctx) {
    showDialog<Map<String, dynamic>>(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => LoginSessionDialog(
        initialSession: _session,
        onLoggedIn: (newSession) {
          setState(() {
            _session = newSession;
            final idx = _users.indexWhere((u) => u['id'] == newSession['id']);
            if (idx >= 0) {
              _users[idx] = {..._users[idx], ...newSession};
            } else {
              _users.add({...newSession});
            }
          });
          _testApiConnection(newSession);
        },
      ),
    );
  }

  void _openUserPermissionsEditor(BuildContext ctx, int userIndex) {
    if (!_hasPermission('manage_users') && (_session?['role'] != 'admin')) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text('عذراً، تحديد وتعديل الصلاحيات متاح للأدمن فقط.'),
        ),
      );
      return;
    }

    final target = _users[userIndex];
    String editRole = (target['role'] ?? 'user').toString();
    bool editActive = target['isActive'] == true;
    String editStoreId = (target['storeId'] ?? 's_sam_energy').toString();
    final Set<String> selectedPerms = {
      ...((target['permissions'] as List?)?.map((e) => e.toString()) ?? const []),
    };

    showDialog<void>(
      context: ctx,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (stCtx, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('صلاحيات: ${target['name']}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: ['admin', 'store', 'user'].contains(editRole)
                        ? editRole
                        : 'user',
                    decoration: const InputDecoration(
                      labelText: 'الدور',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'admin', child: Text('مدير النظام (admin)')),
                      DropdownMenuItem(value: 'store', child: Text('تاجر / متجر (store)')),
                      DropdownMenuItem(value: 'user', child: Text('مستخدم (user)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => editRole = v);
                    },
                  ),
                  if (editRole == 'store') ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      initialValue: editStoreId,
                      decoration: const InputDecoration(
                        labelText: 'معرف المتجر المخصص (Store ID)',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => editStoreId = v.trim(),
                    ),
                  ],
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('الحساب نشط'),
                    value: editActive,
                    onChanged: (v) => setDlgState(() => editActive = v),
                  ),
                  const Divider(),
                  ..._permissionLabels.entries.map(
                    (entry) => CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(entry.value, style: const TextStyle(fontSize: 13)),
                      value: selectedPerms.contains(entry.key),
                      onChanged: (checked) {
                        setDlgState(() {
                          if (checked == true) {
                            selectedPerms.add(entry.key);
                          } else {
                            selectedPerms.remove(entry.key);
                          }
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dlgCtx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  final updatedUser = {
                    ...target,
                    'role': editRole,
                    'isActive': editActive,
                    'storeId': editRole == 'store'
                        ? (editStoreId.isEmpty ? 's_sam_energy' : editStoreId)
                        : null,
                    'permissions': selectedPerms.toList(),
                  };
                  setState(() {
                    _users[userIndex] = updatedUser;
                    if (_session != null && _session!['id'] == target['id']) {
                      _session = {..._session!, ...updatedUser};
                    }
                  });
                  Navigator.pop(dlgCtx);
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('تم حفظ صلاحيات ${target['name']}')),
                  );
                },
                child: const Text('حفظ الصلاحيات'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _visibleStores {
    final sess = _session;
    if (sess == null) return const [];
    final role = (sess['role'] ?? 'user').toString();
    if (role == 'admin' || role == 'user') {
      return _stores;
    }
    final assignedStoreId = (sess['storeId'] ?? 's_sam_energy').toString();
    return _stores.where((s) => s['id'] == assignedStoreId).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = (_session?['role'] ?? '').toString() == 'admin';

    return MaterialApp(
      title: 'سام إنرجي - Sam Energy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1B5E20),
        useMaterial3: true,
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (innerCtx) {
            if (!_dialogShown && _session == null) {
              _dialogShown = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _openLoginDialog(innerCtx);
              });
            }

            final role = (_session?['role'] ?? 'غير مسجل').toString();
            final name =
                (_session?['name'] ?? 'بانتظار تسجيل الدخول').toString();
            final storeId = _session?['storeId']?.toString();
            final apiLine = _apiStatus ?? '';
            final permCount = ((_session?['permissions'] as List?)?.length ?? 0);

            return Scaffold(
              appBar: AppBar(
                title: const Text('منصة إدارة سام - Sam Energy'),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.switch_account),
                    tooltip: 'تبديل الحساب / تسجيل الدخول',
                    onPressed: () => _openLoginDialog(innerCtx),
                  ),
                ],
              ),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.verified_user),
                      title: Text('المستخدم: $name'),
                      subtitle: Text(
                        'الدور: $role${storeId != null ? ' • المتجر: $storeId' : ''} • الصلاحيات: $permCount${apiLine.isNotEmpty ? '\n$apiLine' : ''}',
                      ),
                      trailing: _loadingApi
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : TextButton(
                              onPressed: () => _openLoginDialog(innerCtx),
                              child: const Text('تغيير الدور'),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'المتاجر المتاحة حسب الدور:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 6),
                  ..._visibleStores.map(
                    (s) => Card(
                      child: ListTile(
                        leading: const Icon(Icons.storefront),
                        title: Text(s['name'].toString()),
                        subtitle:
                            Text('الفرع: ${s['city']} • المعرف: ${s['id']}'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _hasPermission('create_study')
                        ? () {
                            setState(() {
                              _studies.add({
                                'title': 'دراسة منظومة #${_studies.length + 1}',
                                'by': name,
                              });
                            });
                          }
                        : null,
                    icon: const Icon(Icons.calculate),
                    label: Text('إضافة دراسة جديدة (${_studies.length})'),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _hasPermission('submit_order')
                        ? () {
                            final targetStore = _visibleStores.isNotEmpty
                                ? _visibleStores.first['name'].toString()
                                : 'متجر سام إنرجي الرئيسي';
                            setState(() {
                              _orders.add({
                                'id': 'INV-${_orders.length + 101}',
                                'store': targetStore,
                                'by': name,
                              });
                            });
                          }
                        : null,
                    icon: const Icon(Icons.receipt_long),
                    label: Text('إرسال فاتورة جديدة (${_orders.length})'),
                  ),
                  if (isAdmin) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'إدارة المستخدمين وتحديد الصلاحيات (للأدمن):',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    ...List.generate(_users.length, (idx) {
                      final u = _users[idx];
                      final uPerms = (u['permissions'] as List?)?.length ?? 0;
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.admin_panel_settings),
                          title: Text(u['name'].toString()),
                          subtitle: Text(
                            'الدور: ${u['role']} • صلاحيات مفعّلة: $uPerms${u['storeId'] != null ? ' • متجر: ${u['storeId']}' : ''}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.tune),
                            tooltip: 'تحديد الصلاحيات',
                            onPressed: () => _openUserPermissionsEditor(innerCtx, idx),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
