class NotificationModel {
  final String? id;
  final String userId;
  final String? relatedMedicationId;
  final String? relatedRecordId;
  final String notiType; // "AbnormalReading", "MedicationReminder", "MissedDose", "DailyReminder"
  final String notiTitle;
  final String notiMessage;
  final bool notiRead;
  final DateTime createdAt;

  NotificationModel({
    this.id,
    required this.userId,
    this.relatedMedicationId,
    this.relatedRecordId,
    required this.notiType,
    required this.notiTitle,
    required this.notiMessage,
    this.notiRead = false,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'relatedMedicationId': relatedMedicationId,
      'relatedRecordId': relatedRecordId,
      'notiType': notiType,
      'notiTitle': notiTitle,
      'notiMessage': notiMessage,
      'notiRead': notiRead,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory NotificationModel.fromMap(Map<String, dynamic> map, String docId) {
    return NotificationModel(
      id: docId,
      userId: map['userId'] ?? '',
      relatedMedicationId: map['relatedMedicationId'],
      relatedRecordId: map['relatedRecordId'],
      notiType: map['notiType'] ?? 'General',
      notiTitle: map['notiTitle'] ?? '',
      notiMessage: map['notiMessage'] ?? '',
      notiRead: map['notiRead'] ?? false,
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}