import '../models/admin_user_model.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';

class WorkspaceSnapshot {
  final List<AdminUserModel> users;
  final List<StoreModel> stores;
  final List<OrderModel> orders;
  final List<ProjectStudyModel> studies;

  const WorkspaceSnapshot({
    this.users = const [],
    this.stores = const [],
    this.orders = const [],
    this.studies = const [],
  });
}

abstract class WorkspaceRepository {
  Future<WorkspaceSnapshot> loadAll();
  Future<void> saveUser(AdminUserModel user);
  Future<void> saveStore(StoreModel store);
  Future<void> saveOrder(OrderModel order);
  Future<void> saveStudy(ProjectStudyModel study);

  Future<void> deleteStudy(String studyId) async {}
  Future<void> syncAll(WorkspaceSnapshot snapshot) async {}
  Future<void> syncStores(List<StoreModel> stores) async {}
}
