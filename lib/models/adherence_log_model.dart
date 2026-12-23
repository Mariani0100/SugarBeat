class AdherenceLogModel {
  final String? id;
  final String userId;
  final String medicationId;
  final String medName;
  final DateTime scheduledDate;
  final String status; // "Taken", "Missed", "Skipped"
  final DateTime acknowledgedAt;

  AdherenceLogModel({
    this.id,
    required this.userId,
    required this.medicationId,
    required this.medName,
    required this.scheduledDate,
    required this.status,
    required this.acknowledgedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'medicationId': medicationId,
      'medName': medName,
      'scheduledDate': scheduledDate.toIso8601String(),
      'status': status,
      'acknowledgedAt': acknowledgedAt.toIso8601String(),
    };
  }

  factory AdherenceLogModel.fromMap(Map<String, dynamic> map, String docId) {
    return AdherenceLogModel(
      id: docId,
      userId: map['userId'] ?? '',
      medicationId: map['medicationId'] ?? '',
      medName: map['medName'] ?? '',
      scheduledDate: DateTime.tryParse(map['scheduledDate']?.toString() ?? '') ?? DateTime.now(),
      status: map['status'] ?? 'Missed',
      acknowledgedAt: DateTime.tryParse(map['acknowledgedAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}