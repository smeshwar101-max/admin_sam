enum OrderStatus { pending, approved, rejected, completed }

OrderStatus orderStatusFromString(String? raw) {
  switch (raw) {
    case 'approved':
      return OrderStatus.approved;
    case 'rejected':
      return OrderStatus.rejected;
    case 'completed':
      return OrderStatus.completed;
    case 'pending':
    default:
      return OrderStatus.pending;
  }
}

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

  Map<String, dynamic> toJson() => {
        'id': id,
        'store_id': storeId,
        'store_name': storeName,
        'requester_name': requesterName,
        'linked_study_id': linkedStudyId,
        'total_amount': totalAmount,
        'status': status.name,
        'created_at': createdAt.toIso8601String(),
      };

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    return OrderModel(
      id: (json['id'] as String?) ?? '',
      storeId: (json['store_id'] as String?) ?? '',
      storeName: (json['store_name'] as String?) ?? '',
      requesterName: (json['requester_name'] as String?) ?? '',
      linkedStudyId: json['linked_study_id'] as String?,
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      status: orderStatusFromString(json['status'] as String?),
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
