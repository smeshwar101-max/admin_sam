class StoreModel {
  final String id;
  final String name;
  final String cityOrBranch;
  final String managerName;
  final bool isActive;
  final int ordersCount;

  StoreModel({
    required this.id,
    required this.name,
    required this.cityOrBranch,
    required this.managerName,
    required this.isActive,
    this.ordersCount = 0,
  });

  StoreModel copyWith({
    String? id,
    String? name,
    String? cityOrBranch,
    String? managerName,
    bool? isActive,
    int? ordersCount,
  }) {
    return StoreModel(
      id: id ?? this.id,
      name: name ?? this.name,
      cityOrBranch: cityOrBranch ?? this.cityOrBranch,
      managerName: managerName ?? this.managerName,
      isActive: isActive ?? this.isActive,
      ordersCount: ordersCount ?? this.ordersCount,
    );
  }
}
