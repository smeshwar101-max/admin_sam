import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../models/admin_user_model.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';
import '../repositories/sqlite_workspace_repository.dart';
import '../repositories/workspace_repository.dart';
import '../services/excel_export_service.dart';

class AppWorkspaceController extends ChangeNotifier {
  final WorkspaceRepository? _repository;
  final List<AdminUserModel> _users;
  final List<StoreModel> _stores;
  final List<OrderModel> _orders;
  final List<ProjectStudyModel> _studies;
  AdminUserModel? _currentAdmin;

  bool _isLoading = false;
  String? _lastError;

  AppWorkspaceController({
    WorkspaceRepository? repository,
    List<AdminUserModel>? initialUsers,
    List<StoreModel>? initialStores,
    List<OrderModel>? initialOrders,
    List<ProjectStudyModel>? initialStudies,
    AdminUserModel? currentAdmin,
  })  : _repository = repository,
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
    if (admin == null) return false;
    return admin.hasPermission('manage_users');
  }

  void setCurrentAdmin(AdminUserModel? admin) {
    _currentAdmin = admin;
    notifyListeners();
  }

  Future<void> loadFromDatabase() async {
    final repo = _repository;
    if (repo == null) return;

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final snapshot = await repo.loadAll();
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
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String> exportDatabaseBackup() async {
    final repo = _repository;
    if (repo is! SqliteWorkspaceRepository) {
      throw Exception('المستودع الحالي لا يدعم تصدير ملفات SQLite المحلية.');
    }
    return repo.exportBackupFile();
  }

  Future<void> restoreBackupAndReload(String backupFilePath) async {
    final repo = _repository;
    if (repo is! SqliteWorkspaceRepository) {
      throw Exception('المستودع الحالي لا يدعم استعادة ملفات SQLite المحلية.');
    }

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      await repo.restoreFromBackupFile(backupFilePath);
      await loadFromDatabase();
    } catch (e) {
      _lastError = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _persistSafe(Future<void> Function() task) async {
    try {
      _lastError = null;
      await task();
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
    }
  }

  bool setUserActive(String userId, bool isActive) {
    if (!canManageUsers()) return false;
    final index = _users.indexWhere((u) => u.id == userId);
    if (index == -1) return false;

    final updated = _users[index].copyWith(isActive: isActive);
    _users[index] = updated;
    notifyListeners();

    if (_repository != null) {
      _persistSafe(() => _repository!.saveUser(updated));
    }
    return true;
  }

  bool updateUserPermissionsAndRole({
    required String userId,
    required String role,
    required bool isActive,
    required List<String> permissions,
  }) {
    if (!canManageUsers()) return false;
    final index = _users.indexWhere((u) => u.id == userId);
    if (index == -1) return false;

    final updated = _users[index].copyWith(
      role: role,
      isActive: isActive,
      permissions: List<String>.from(permissions),
    );
    _users[index] = updated;
    notifyListeners();

    if (_repository != null) {
      _persistSafe(() => _repository!.saveUser(updated));
    }
    return true;
  }

  void addOrUpdateStore(StoreModel store) {
    final index = _stores.indexWhere((s) => s.id == store.id);
    if (index != -1) {
      _stores[index] = store;
    } else {
      _stores.add(store);
    }
    notifyListeners();

    if (_repository != null) {
      _persistSafe(() => _repository!.saveStore(store));
    }
  }

  void setStoreActive(String storeId, bool isActive) {
    final index = _stores.indexWhere((s) => s.id == storeId);
    if (index == -1) return;

    final updated = _stores[index].copyWith(isActive: isActive);
    _stores[index] = updated;
    notifyListeners();

    if (_repository != null) {
      _persistSafe(() => _repository!.saveStore(updated));
    }
  }

  void addOrUpdateStudy(ProjectStudyModel study) {
    final index = _studies.indexWhere((s) => s.id == study.id);
    if (index != -1) {
      _studies[index] = study;
    } else {
      _studies.insert(0, study);
    }
    notifyListeners();

    if (_repository != null) {
      _persistSafe(() => _repository!.saveStudy(study));
    }
  }

  void createOrder(OrderModel newOrder) {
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

    if (_repository != null) {
      _persistSafe(() async {
        await _repository!.saveOrder(newOrder);
        if (updatedStore != null) {
          await _repository!.saveStore(updatedStore);
        }
      });
    }
  }

  void updateOrderStatus(String orderId, OrderStatus newStatus) {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;

    final updated = _orders[index].copyWith(status: newStatus);
    _orders[index] = updated;
    notifyListeners();

    if (_repository != null) {
      _persistSafe(() => _repository!.saveOrder(updated));
    }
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
}
