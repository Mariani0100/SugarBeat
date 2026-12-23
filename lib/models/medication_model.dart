class MedicationModel {
  final String? id;
  final String userId;
  final String medName;
  final String medType; // Tablet, Capsule, Liquid, Other
  final double medDosage;
  final String medDosageUnit; // mg, ml, g, units
  final int amountPerDose; // e.g., 1 tablet, 2 capsules
  final String medFrequency; // Once daily, Twice daily, 3 times daily
  final String medReminderTime; // Dose 1 time, e.g., "08:00 AM"
  final String? medSecondReminderTime; // Dose 2 time, e.g., "02:00 PM" or "08:00 PM"
  final String? medThirdReminderTime; // Dose 3 time (for 3 times daily), e.g., "08:00 PM"
  final String medCondition; // "Hypertension" or "Diabetes"
  final List<String> medDays; // ['Mon', 'Tue', 'Wed', ...]
  final String? medImageUrl; // Base64 data URI or network URL
  final DateTime? createdAt;
  final bool isActive;

  MedicationModel({
    this.id,
    required this.userId,
    required this.medName,
    required this.medType,
    required this.medDosage,
    required this.medDosageUnit,
    this.amountPerDose = 1,
    required this.medFrequency,
    required this.medReminderTime,
    this.medSecondReminderTime,
    this.medThirdReminderTime,
    required this.medCondition,
    required this.medDays,
    this.medImageUrl,
    this.createdAt,
    this.isActive = true,
  });

  bool get isTwiceDaily => medFrequency == 'Twice daily';

  bool get isThreeTimesDaily =>
      medFrequency == '3 times daily' || medFrequency == '3 times';

  int get doseCount {
    if (isThreeTimesDaily) return 3;
    if (isTwiceDaily) return 2;
    return 1;
  }

  List<String> get reminderTimesList {
    final List<String> times = [];
    if (medReminderTime.trim().isNotEmpty) {
      times.add(medReminderTime.trim());
    }
    if (doseCount >= 2 &&
        medSecondReminderTime != null &&
        medSecondReminderTime!.trim().isNotEmpty) {
      times.add(medSecondReminderTime!.trim());
    }
    if (doseCount >= 3 &&
        medThirdReminderTime != null &&
        medThirdReminderTime!.trim().isNotEmpty) {
      times.add(medThirdReminderTime!.trim());
    }
    return times;
  }

  String get formattedReminderSchedule {
    final times = reminderTimesList;
    if (times.isEmpty) return medReminderTime;
    if (times.length == 1) return times.first;
    if (times.length == 2) return '${times[0]} & ${times[1]}';
    return '${times[0]}, ${times[1]} & ${times[2]}';
  }

  String get formattedAmountPerDose {
    final qty = amountPerDose < 1 ? 1 : amountPerDose;
    switch (medType) {
      case 'Tablet':
        return qty == 1 ? '1 tablet' : '$qty tablets';
      case 'Capsule':
        return qty == 1 ? '1 capsule' : '$qty capsules';
      case 'Liquid':
        return qty == 1 ? '1 dose' : '$qty doses';
      default:
        return qty == 1 ? '1 dose' : '$qty doses';
    }
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    try {
      final dynamic converted = (value as dynamic).toDate();
      if (converted is DateTime) return converted;
    } catch (_) {}
    return null;
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'medName': medName,
      'medType': medType,
      'medDosage': medDosage,
      'medDosageUnit': medDosageUnit,
      'amountPerDose': amountPerDose < 1 ? 1 : amountPerDose,
      'medFrequency': medFrequency,
      'medReminderTime': medReminderTime,
      'medSecondReminderTime': medSecondReminderTime ?? '',
      'medThirdReminderTime': medThirdReminderTime ?? '',
      'medCondition': medCondition,
      'medDays': medDays,
      'medImageUrl': medImageUrl ?? '',
      'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      'isActive': isActive,
    };
  }

  factory MedicationModel.fromMap(Map<String, dynamic> map, String docId) {
    final secondRaw = map['medSecondReminderTime']?.toString().trim();
    final thirdRaw = map['medThirdReminderTime']?.toString().trim();
    final parsedAmount = (map['amountPerDose'] as num?)?.toInt() ?? 1;

    return MedicationModel(
      id: docId,
      userId: map['userId'] ?? '',
      medName: map['medName'] ?? '',
      medType: map['medType'] ?? 'Tablet',
      medDosage: (map['medDosage'] as num?)?.toDouble() ?? 0.0,
      medDosageUnit: map['medDosageUnit'] ?? 'mg',
      amountPerDose: parsedAmount < 1 ? 1 : parsedAmount,
      medFrequency: map['medFrequency'] ?? 'Once daily',
      medReminderTime: map['medReminderTime'] ?? '',
      medSecondReminderTime:
      (secondRaw != null && secondRaw.isNotEmpty) ? secondRaw : null,
      medThirdReminderTime:
      (thirdRaw != null && thirdRaw.isNotEmpty) ? thirdRaw : null,
      medCondition: map['medCondition'] ?? 'Hypertension',
      medDays: List<String>.from(map['medDays'] ?? []),
      medImageUrl: map['medImageUrl']?.toString(),
      createdAt: _parseDateTime(map['createdAt']),
      isActive: map['isActive'] ?? true,
    );
  }
}