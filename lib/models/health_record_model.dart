class HealthRecordModel {
  final String? id;
  final String userId;
  final DateTime recordTime;
  final String period; // e.g., "Morning", "After Lunch"

  // Blood Pressure fields (Nullable in case user logs only Glucose)
  final int? systolic;
  final int? diastolic;
  final int? pulse;

  // Glucose fields (Nullable in case user logs only BP)
  final double? glucoseValue;
  final String? glucoseType; // "Fasting", "Post-meal (2h)", "Random"

  final String riskLevel; // "Low", "Moderate", "High" (Calculated later in Level 4)
  final bool isSynced;

  HealthRecordModel({
    this.id,
    required this.userId,
    required this.recordTime,
    required this.period,
    this.systolic,
    this.diastolic,
    this.pulse,
    this.glucoseValue,
    this.glucoseType,
    this.riskLevel = 'Pending',
    this.isSynced = false,
  });

  // Convert to Map for Firestore and SQLite
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'recordTime': recordTime.toIso8601String(),
      'period': period,
      'systolic': systolic,
      'diastolic': diastolic,
      'pulse': pulse,
      'glucoseValue': glucoseValue,
      'glucoseType': glucoseType,
      'riskLevel': riskLevel,
      'isSynced': isSynced ? 1 : 0, // SQLite stores boolean as 1 or 0
    };
  }

  // Convert from Map
  factory HealthRecordModel.fromMap(Map<String, dynamic> map, {String? docId}) {
    return HealthRecordModel(
      id: docId ?? map['id'],
      userId: map['userId'] ?? '',
      recordTime: DateTime.tryParse(map['recordTime']?.toString() ?? '') ?? DateTime.now(),
      period: map['period'] ?? '',
      systolic: map['systolic'],
      diastolic: map['diastolic'],
      pulse: map['pulse'],
      glucoseValue: map['glucoseValue']?.toDouble(),
      glucoseType: map['glucoseType'],
      riskLevel: map['riskLevel'] ?? 'Pending',
      isSynced: map['isSynced'] == 1 || map['isSynced'] == true,
    );
  }
}