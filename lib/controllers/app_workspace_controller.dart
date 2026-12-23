import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../models/admin_user_model.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';
import '../repositories/api_workspace_repository.dart';
import '../repositories/sqlite_workspace_repository.dart';
import '../repositories/workspace_repository.dart';
import '../services/excel_export_service.dart';

class AppWorkspaceController extends ChangeNotifier {
  final WorkspaceRepository? _repository;
  final WorkspaceRepository? _localFallbackRepository;
  final List<AdminUserModel> _users;
  final List<StoreModel> _stores;
  final List<OrderModel> _orders;
  final List<ProjectStudyModel> _studies;
  AdminUserModel? _currentAdmin;

  bool _isLoading = false;
  String? _lastError;

  AppWorkspaceController({
    WorkspaceRepository? repository,
    WorkspaceRepository? localFallbackRepository,
    List<AdminUserModel>? initialUsers,
    List<StoreModel>? initialStores,
    List<OrderModel>? initialOrders,
    List<ProjectStudyModel>? initialStudies,
    AdminUserModel? currentAdmin,
  })  : _repository = repository,
        _localFallbackRepository = localFallbackRepository,
        _users = List<AdminUserModel>.from(initialUsers ?? const []),
        _stores = List<StoreModel>.from(initialStores ?? const []),
        _orders = List<OrderModel>.from(initialOrders ?? const []),
        _studies = List<ProjectStudyModel>.from(initialStudies ?? const []),
        _currentAdmin = currentAdmin;

  bool get isLoading => _isLoading;
  String? get lastError => _lastError;

  UnmodifiableListView<AdminUserModel> get users =>
      UnmodifiableListView(_users);
  UnmodifiableListView<StoreModel> get stores => UnmodifiableListView(_stores);
  UnmodifiableListView<OrderModel> get orders => UnmodifiableListView(_orders);
  UnmodifiableListView<ProjectStudyModel> get studies =>
      UnmodifiableListView(_studies);

  AdminUserModel? get currentAdmin => _currentAdmin;

  List<StoreModel> get activeStores =>
      _stores.where((store) => store.isActive).toList();

  List<StoreModel> get visibleStores {
    final admin = _currentAdmin;
    if (admin == null || !admin.isActive) return const [];
    if (admin.role == 'store') {
      return _stores.where((store) => store.id == admin.storeId).toList();
    }
    return List<StoreModel>.from(_stores);
  }

  List<StoreModel> get visibleActiveStores =>
      visibleStores.where((store) => store.isActive).toList();

  List<OrderModel> ordersForStudy(String studyId) =>
      _orders.where((order) => order.linkedStudyId == studyId).toList();

  OrderModel? findPendingOrderForStudyAndStore({
    required String studyId,
    required String storeId,
  }) {
    for (final order in _orders) {
      if (order.linkedStudyId == studyId &&
          order.storeId == storeId &&
          order.status == OrderStatus.pending) {
        return order;
      }
    }
    return null;
  }

  bool canManageUsers() {
    final admin = _currentAdmin;
    if (admin == null || !admin.isActive) return false;
    return admin.hasPermission('manage_users');
  }

  bool canCreateStore() {
    final admin = _currentAdmin;
    if (admin == null || !admin.isActive) return false;
    return admin.role == 'admin' ||
        admin.role == 'super_admin' ||
        admin.hasPermission('create_store');
  }

  bool canManageStore(String storeId) {
    final admin = _currentAdmin;
    if (admin == null || !admin.isActive) return false;
    return admin.canManageStoreProducts(storeId);
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  void setCurrentAdmin(AdminUserModel? admin) {
    _currentAdmin = admin;
    notifyListeners();
  }

  WorkspaceSnapshot _currentSnapshot() => WorkspaceSnapshot(
        users: List<AdminUserModel>.from(_users),
        stores: List<StoreModel>.from(_stores),
        orders: List<OrderModel>.from(_orders),
        studies: List<ProjectStudyModel>.from(_studies),
      );

  bool _isSnapshotEmpty(WorkspaceSnapshot s) =>
      s.users.isEmpty && s.stores.isEmpty && s.orders.isEmpty && s.studies.isEmpty;

  Future<void> loadFromDatabase() async {
    final repo = _repository;
    if (repo == null) return;

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final snapshot = await repo.loadAll();

      // Protect local data if server memory restarted and returned completely empty
      if (repo is ApiWorkspaceRepository && _isSnapshotEmpty(snapshot)) {
        final localRepo = _localFallbackRepository;
        if (localRepo != null) {
          final localSnap = await localRepo.loadAll();
          if (!_isSnapshotEmpty(localSnap)) {
            _users
              ..clear()
              ..addAll(localSnap.users);
            _stores
              ..clear()
              ..addAll(localSnap.stores);
            _orders
              ..clear()
              ..addAll(localSnap.orders);
            _studies
              ..clear()
              ..addAll(localSnap.studies);

            // Auto-push local workspace back to server after login/restart
            try {
              await repo.syncAll(localSnap);
            } catch (_) {}
            return;
          }
        }
      }

      _users
        ..clear()
        ..addAll(snapshot.users);
      _stores
        ..clear()
        ..addAll(snapshot.stores);
      _orders
        ..clear()
        ..addAll(snapshot.orders);
      _studies
        ..clear()
        ..addAll(snapshot.studies);

      final localRepo = _localFallbackRepository;
      if (localRepo != null && repo is ApiWorkspaceRepository) {
        try {
          await localRepo.syncAll(snapshot);
        } catch (_) {}
      }
    } catch (e) {
      _lastError = 'تعذر تحميل بيانات النظام: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> syncWorkspaceToServer() async {
    final repo = _repository;
    if (repo == null) return;

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final snap = _currentSnapshot();
      if (repo is ApiWorkspaceRepository) {
        await repo.syncAll(snap);
        await repo.syncStores(snap.stores);
      } else {
        await repo.syncAll(snap);
      }
      final localRepo = _localFallbackRepository;
      if (localRepo != null) {
        try {
          await localRepo.syncAll(snap);
        } catch (_) {}
      }
    } catch (e) {
      _lastError = 'تعذر مزامنة البيانات مع الخادم: $e';
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String> exportDatabaseBackup() async {
    final repo = _repository;
    if (repo is SqliteWorkspaceRepository) {
      return repo.exportBackupFile();
    }
    final localRepo = _localFallbackRepository;
    if (localRepo is SqliteWorkspaceRepository) {
      return localRepo.exportBackupFile();
    }
    throw Exception('المستودع الحالي لا يدعم تصدير ملفات SQLite المحلية.');
  }

  Future<void> restoreBackupAndReload(String backupFilePath) async {
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final repo = _repository;
      if (repo is SqliteWorkspaceRepository) {
        await repo.restoreFromBackupFile(backupFilePath);
        await loadFromDatabase();
        return;
      }

      final localRepo = _localFallbackRepository;
      if (localRepo is SqliteWorkspaceRepository) {
        await localRepo.restoreFromBackupFile(backupFilePath);
        final restoredSnap = await localRepo.loadAll();

        _users
          ..clear()
          ..addAll(restoredSnap.users);
        _stores
          ..clear()
          ..addAll(restoredSnap.stores);
        _orders
          ..clear()
          ..addAll(restoredSnap.orders);
        _studies
          ..clear()
          ..addAll(restoredSnap.studies);

        if (repo is ApiWorkspaceRepository) {
          await repo.syncAll(restoredSnap);
        }
        return;
      }

      throw Exception('المستودع الحالي لا يدعم استعادة ملفات SQLite المحلية.');
    } catch (e) {
      _lastError = 'تعذر استعادة النسخة الاحتياطية: $e';
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _persistSafe(Future<void> Function() task) async {
    try {
      _lastError = null;
      await task();
    } catch (e) {
      _lastError = 'تعذر حفظ التغيير في قاعدة البيانات أو الخادم: $e';
      notifyListeners();
    }
  }

  Future<bool> createUser({
    required AdminUserModel user,
    required String password,
  }) async {
    if (!canManageUsers()) {
      _lastError = 'عذراً، لا تملك صلاحية إنشاء حسابات جديدة.';
      notifyListeners();
      return false;
    }

    try {
      final repo = _repository;
      if (repo != null) {
        if (repo is ApiWorkspaceRepository) {
          await repo.createUserAccount(
            user: user,
            password: password,
          );
        } else {
          await repo.saveUser(user);
        }
      }
      _users.add(user);
      _lastError = null;
      notifyListeners();

      final localRepo = _localFallbackRepository;
      if (localRepo != null) {
        try {
          await localRepo.saveUser(user);
        } catch (_) {}
      }
      return true;
    } catch (e) {
      _lastError = 'تعذر إنشاء الحساب: $e';
      notifyListeners();
      return false;
    }
  }

  bool setUserActive(String userId, bool isActive) {
    if (!canManageUsers()) {
      _lastError = 'عذراً، لا تملك صلاحية تفعيل أو إيقاف حسابات المستخدمين.';
      notifyListeners();
      return false;
    }
    final index = _users.indexWhere((u) => u.id == userId);
    if (index == -1) {
      _lastError = 'المستخدم المطلوب غير موجود.';
      notifyListeners();
      return false;
    }

    final updated = _users[index].copyWith(isActive: isActive);
    _users[index] = updated;
    notifyListeners();

    final repo = _repository;
    if (repo != null) {
      _persistSafe(() => repo.saveUser(updated));
    }
    final localRepo = _localFallbackRepository;
    if (localRepo != null) {
      _persistSafe(() => localRepo.saveUser(updated));
    }
    return true;
  }

  bool updateUserPermissionsAndRole({
    required String userId,
    required String role,
    required bool isActive,
    required List<String> permissions,
    String? storeId,
  }) {
    if (!canManageUsers()) {
      _lastError = 'عذراً، لا تملك صلاحية تعديل الأدوار والصلاحيات.';
      notifyListeners();
      return false;
    }
    final index = _users.indexWhere((u) => u.id == userId);
    if (index == -1) {
      _lastError = 'المستخدم المطلوب غير موجود.';
      notifyListeners();
      return false;
    }

    final updated = _users[index].copyWith(
      role: role,
      isActive: isActive,
      permissions: List<String>.from(permissions),
      storeId: storeId ?? _users[index].storeId,
    );
    _users[index] = updated;
    notifyListeners();

    final repo = _repository;
    if (repo != null) {
      _persistSafe(() => repo.saveUser(updated));
    }
    final localRepo = _localFallbackRepository;
    if (localRepo != null) {
      _persistSafe(() => localRepo.saveUser(updated));
    }
    return true;
  }

  bool addOrUpdateStore(StoreModel store) {
    final exists = _stores.any((s) => s.id == store.id);
    if (!exists && !canCreateStore()) {
      _lastError = 'عذراً، لا تملك صلاحية إضافة متجر جديد.';
      notifyListeners();
      return false;
    }
    if (exists && !canManageStore(store.id)) {
      _lastError =
          'عذراً، يمكنك التحكم بمنتجات وأسعار متجرك فقط ولا يحق لك تعديل متجر آخر.';
      notifyListeners();
      return false;
    }

    final index = _stores.indexWhere((s) => s.id == store.id);
    if (index != -1) {
      _stores[index] = store;
    } else {
      _stores.add(store);
    }
    notifyListeners();

    final repo = _repository;
    if (repo != null) {
      _persistSafe(() async {
        await repo.saveStore(store);
        if (repo is ApiWorkspaceRepository) {
          await repo.syncStores(List<StoreModel>.from(_stores));
        }
      });
    }
    final localRepo = _localFallbackRepository;
    if (localRepo != null) {
      _persistSafe(() => localRepo.saveStore(store));
    }
    return true;
  }

  bool setStoreActive(String storeId, bool isActive) {
    if (!canManageStore(storeId)) {
      _lastError = 'عذراً، لا تملك صلاحية تغيير حالة هذا المتجر.';
      notifyListeners();
      return false;
    }
    final index = _stores.indexWhere((s) => s.id == storeId);
    if (index == -1) {
      _lastError = 'المتجر المطلوب غير موجود.';
      notifyListeners();
      return false;
    }

    final updated = _stores[index].copyWith(isActive: isActive);
    _stores[index] = updated;
    notifyListeners();

    final repo = _repository;
    if (repo != null) {
      _persistSafe(() async {
        await repo.saveStore(updated);
        if (repo is ApiWorkspaceRepository) {
          await repo.syncStores(List<StoreModel>.from(_stores));
        }
      });
    }
    final localRepo = _localFallbackRepository;
    if (localRepo != null) {
      _persistSafe(() => localRepo.saveStore(updated));
    }
    return true;
  }

  bool addOrUpdateStudy(ProjectStudyModel study) {
    final admin = _currentAdmin;
    if (admin == null ||
        !admin.isActive ||
        !(admin.isAdminOrAbove ||
            admin.hasPermission('create_study') ||
            admin.role == 'supervisor' ||
            admin.role == 'user' ||
            admin.role == 'customer')) {
      _lastError = 'عذراً، لا تملك صلاحية إنشاء أو حفظ الدراسات.';
      notifyListeners();
      return false;
    }

    final index = _studies.indexWhere((s) => s.id == study.id);
    if (index != -1) {
      _studies[index] = study;
    } else {
      _studies.insert(0, study);
    }
    notifyListeners();

    final repo = _repository;
    if (repo != null) {
      _persistSafe(() => repo.saveStudy(study));
    }
    final localRepo = _localFallbackRepository;
    if (localRepo != null) {
      _persistSafe(() => localRepo.saveStudy(study));
    }
    return true;
  }

  bool createOrder(OrderModel newOrder) {
    final admin = _currentAdmin;
    if (admin == null ||
        !admin.isActive ||
        !(admin.canManageOrders() ||
            admin.hasPermission('submit_order') ||
            admin.role == 'user' ||
            admin.role == 'customer')) {
      _lastError = 'عذراً، لا تملك صلاحية إرسال فاتورة الشراء أو إنشاء الطلب.';
      notifyListeners();
      return false;
    }

    _orders.insert(0, newOrder);

    StoreModel? updatedStore;
    final storeIndex = _stores.indexWhere((s) => s.id == newOrder.storeId);
    if (storeIndex != -1) {
      final targetStore = _stores[storeIndex];
      updatedStore = targetStore.copyWith(
        ordersCount: targetStore.ordersCount + 1,
      );
      _stores[storeIndex] = updatedStore;
    }
    notifyListeners();

    final repo = _repository;
    if (repo != null) {
      _persistSafe(() async {
        await repo.saveOrder(newOrder);
        if (updatedStore != null) {
          await repo.saveStore(updatedStore);
        }
      });
    }
    final localRepo = _localFallbackRepository;
    if (localRepo != null) {
      _persistSafe(() async {
        await localRepo.saveOrder(newOrder);
        if (updatedStore != null) {
          await localRepo.saveStore(updatedStore);
        }
      });
    }
    return true;
  }

  bool updateOrderStatus(String orderId, OrderStatus newStatus) {
    final admin = _currentAdmin;
    if (admin == null || !admin.isActive) {
      _lastError = 'عذراً، الحساب غير نشط.';
      notifyListeners();
      return false;
    }

    final orderIndex = _orders.indexWhere((o) => o.id == orderId);
    if (orderIndex == -1) {
      _lastError = 'الطلب المطلوب غير موجود.';
      notifyListeners();
      return false;
    }

    final targetOrder = _orders[orderIndex];
    final canUpdate = admin.role == 'admin' ||
        admin.role == 'super_admin' ||
        admin.hasPermission('manage_orders') ||
        admin.canManageStoreProducts(targetOrder.storeId);
    if (!canUpdate) {
      _lastError = 'عذراً، لا تملك صلاحية تحديث حالة هذا الطلب.';
      notifyListeners();
      return false;
    }

    final updated = targetOrder.copyWith(status: newStatus);
    _orders[orderIndex] = updated;
    notifyListeners();

    final repo = _repository;
    if (repo != null) {
      _persistSafe(() => repo.saveOrder(updated));
    }
    final localRepo = _localFallbackRepository;
    if (localRepo != null) {
      _persistSafe(() => localRepo.saveOrder(updated));
    }
    return true;
  }

  Future<String> exportFilteredUsersToExcel(List<AdminUserModel> filteredUsers) {
    return ExcelExportService.exportUsers(filteredUsers);
  }

  Future<String> exportFilteredStoresToExcel(List<StoreModel> filteredStores) {
    return ExcelExportService.exportStores(filteredStores);
  }

  Future<String> exportFilteredOrdersToExcel(
    List<OrderModel> filteredOrders,
    String Function(OrderStatus) statusLabelBuilder,
  ) {
    return ExcelExportService.exportOrders(filteredOrders, statusLabelBuilder);
  }

  Future<String> exportFilteredStudiesToExcel(
    List<ProjectStudyModel> filteredStudies,
  ) {
    return ExcelExportService.exportStudies(filteredStudies, orders: _orders);
  }

  void addStudy(ProjectStudyModel study) {
    _studies.insert(0, study);
    notifyListeners();
  }

  void addOrder(OrderModel order) {
    _orders.insert(0, order);
    notifyListeners();
  }
}
