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

  static String _readString(
    dynamic value, {
    String fallback = '',
  }) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  static bool _readBool(
    dynamic value, {
    bool fallback = true,
  }) {
    if (value == null) return fallback;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1' || normalized == 'yes' || normalized == 'active') {
        return true;
      }
      if (normalized == 'false' || normalized == '0' || normalized == 'no' || normalized == 'inactive') {
        return false;
      }
    }
    return fallback;
  }

  static int _readInt(
    dynamic value, {
    int fallback = 0,
  }) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return fallback;
      return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.toInt() ?? fallback;
    }
    return fallback;
  }

  factory StoreModel.fromJson(Map<String, dynamic> json) {
    return StoreModel(
      id: _readString(json['id'] ?? json['store_id'] ?? json['storeId']),
      name: _readString(
        json['name'] ?? json['store_name'] ?? json['storeName'],
        fallback: 'متجر بدون اسم',
      ),
      cityOrBranch: _readString(
        json['city_or_branch'] ?? json['cityOrBranch'] ?? json['city'] ?? json['branch'],
        fallback: 'غير محدد',
      ),
      managerName: _readString(
        json['manager_name'] ?? json['managerName'] ?? json['manager'],
        fallback: 'غير محدد',
      ),
      isActive: _readBool(
        json['is_active'] ?? json['isActive'] ?? json['active'],
        fallback: true,
      ),
      ordersCount: _readInt(
        json['orders_count'] ?? json['ordersCount'] ?? json['orders_total'],
        fallback: 0,
      ),
    );
  }
}
