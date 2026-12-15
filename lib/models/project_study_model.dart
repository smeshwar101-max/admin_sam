class ProjectStudyModel {
  final String id;
  final String title;
  final String studyType;
  final double estimatedTotal;
  final String notes;

  ProjectStudyModel({
    required this.id,
    required this.title,
    required this.studyType,
    required this.estimatedTotal,
    this.notes = '',
  });

  ProjectStudyModel copyWith({
    String? id,
    String? title,
    String? studyType,
    double? estimatedTotal,
    String? notes,
  }) {
    return ProjectStudyModel(
      id: id ?? this.id,
      title: title ?? this.title,
      studyType: studyType ?? this.studyType,
      estimatedTotal: estimatedTotal ?? this.estimatedTotal,
      notes: notes ?? this.notes,
    );
  }
}
