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

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'city_or_branch': cityOrBranch,
        'manager_name': managerName,
        'is_active': isActive,
        'orders_count': ordersCount,
      };

  factory StoreModel.fromJson(Map<String, dynamic> json) {
    return StoreModel(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      cityOrBranch: (json['city_or_branch'] as String?) ?? '',
      managerName: (json['manager_name'] as String?) ?? '',
      isActive: (json['is_active'] as bool?) ?? true,
      ordersCount: (json['orders_count'] as int?) ?? 0,
    );
  }
}
