enum OrderStatus { pending, approved, rejected, completed }

class OrderModel {
  final String id;
  final String storeId;
  final String storeName;
  final String requesterName;
  final String? linkedStudyId;
  final double totalAmount;
  final OrderStatus status;
  final DateTime createdAt;

  OrderModel({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.requesterName,
    this.linkedStudyId,
    required this.totalAmount,
    required this.status,
    required this.createdAt,
  });

  OrderModel copyWith({
    String? id,
    String? storeId,
    String? storeName,
    String? requesterName,
    String? linkedStudyId,
    double? totalAmount,
    OrderStatus? status,
    DateTime? createdAt,
  }) {
    return OrderModel(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      storeName: storeName ?? this.storeName,
      requesterName: requesterName ?? this.requesterName,
      linkedStudyId: linkedStudyId ?? this.linkedStudyId,
      totalAmount: totalAmount ?? this.totalAmount,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
