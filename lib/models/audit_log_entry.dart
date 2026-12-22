class AuditLogEntry {
  final String id;
  final DateTime timestamp;
  final String appName;
  final String actorId;
  final String actorName;
  final String actorRole;
  final AuditActionType actionType;
  final String summary;
  final String? targetId;
  final bool success;

  const AuditLogEntry({
    required this.id,
    required this.timestamp,
    required this.appName,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.actionType,
    required this.summary,
    this.targetId,
    this.success = true,
  });

  String get actionLabel {
    switch (actionType) {
      case AuditActionType.loginSuccess:
        return 'دخول ناجح';
      case AuditActionType.loginFailed:
        return 'دخول فاشل';
      case AuditActionType.logout:
        return 'تسجيل خروج';
      case AuditActionType.sessionRestored:
        return 'استعادة جلسة';
      case AuditActionType.bootstrapLoaded:
        return 'مزامنة ناجحة';
      case AuditActionType.bootstrapFailed:
        return 'فشل مزامنة';
      case AuditActionType.storeSaved:
        return 'حفظ متجر';
      case AuditActionType.studySaved:
        return 'حفظ دراسة';
      case AuditActionType.orderCreated:
        return 'إنشاء فاتورة';
      case AuditActionType.orderStatusUpdated:
        return 'تحديث حالة فاتورة';
      case AuditActionType.userCreated:
        return 'إنشاء مستخدم';
      case AuditActionType.userPermissionsUpdated:
        return 'تعديل صلاحيات';
      case AuditActionType.backupExported:
        return 'تصدير نسخة احتياطية';
      case AuditActionType.backupRestored:
        return 'استعادة نسخة احتياطية';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'app_name': appName,
        'actor_id': actorId,
        'actor_name': actorName,
        'actor_role': actorRole,
        'action_type': actionType.name,
        'summary': summary,
        'target_id': targetId,
        'success': success,
      };

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    final rawType = (json['action_type'] ?? json['actionType'] ?? '').toString();
    final actionType = AuditActionType.values.firstWhere(
      (e) => e.name == rawType,
      orElse: () => AuditActionType.bootstrapLoaded,
    );
    final rawTs = (json['timestamp'] ?? '').toString();
    return AuditLogEntry(
      id: (json['id'] ?? '').toString(),
      timestamp: DateTime.tryParse(rawTs) ?? DateTime.now(),
      appName: (json['app_name'] ?? json['appName'] ?? 'admin_sam').toString(),
      actorId: (json['actor_id'] ?? json['actorId'] ?? '').toString(),
      actorName: (json['actor_name'] ?? json['actorName'] ?? 'غير معروف').toString(),
      actorRole: (json['actor_role'] ?? json['actorRole'] ?? 'unknown').toString(),
      actionType: actionType,
      summary: (json['summary'] ?? '').toString(),
      targetId: (json['target_id'] ?? json['targetId'])?.toString(),
      success: (json['success'] ?? true) == true,
    );
  }
}

enum AuditActionType {
  loginSuccess,
  loginFailed,
  logout,
  sessionRestored,
  bootstrapLoaded,
  bootstrapFailed,
  storeSaved,
  studySaved,
  orderCreated,
  orderStatusUpdated,
  userCreated,
  userPermissionsUpdated,
  backupExported,
  backupRestored,
}
