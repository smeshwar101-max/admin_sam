class ProjectStudyModel {
  final String id;
  final String title;
  final String studyType;
  final double estimatedTotal;
  final String notes;
  final DateTime? createdAt;

  ProjectStudyModel({
    required this.id,
    required this.title,
    required this.studyType,
    required this.estimatedTotal,
    this.notes = '',
    this.createdAt,
  });

  ProjectStudyModel copyWith({
    String? id,
    String? title,
    String? studyType,
    double? estimatedTotal,
    String? notes,
    DateTime? createdAt,
  }) {
    return ProjectStudyModel(
      id: id ?? this.id,
      title: title ?? this.title,
      studyType: studyType ?? this.studyType,
      estimatedTotal: estimatedTotal ?? this.estimatedTotal,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'study_type': studyType,
        'estimated_total': estimatedTotal,
        'notes': notes,
        'created_at': (createdAt ?? DateTime.now()).toIso8601String(),
      };

  factory ProjectStudyModel.fromJson(Map<String, dynamic> json) {
    final rawDate = json['created_at'] as String?;
    return ProjectStudyModel(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'دراسة منظومة',
      studyType: (json['study_type'] as String?) ?? 'home',
      estimatedTotal: (json['estimated_total'] as num?)?.toDouble() ?? 0.0,
      notes: (json['notes'] as String?) ?? '',
      createdAt: rawDate != null ? DateTime.tryParse(rawDate) : null,
    );
  }
}
