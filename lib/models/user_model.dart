class EmergencyContactItem {
  final String id;
  final String name;
  final String relationship;
  final String phone;
  final bool isPrimary;

  EmergencyContactItem({
    required this.id,
    required this.name,
    required this.relationship,
    required this.phone,
    this.isPrimary = false,
  });

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'relationship': relationship,
      'phone': phone,
      'isPrimary': isPrimary,
    };
  }

  factory EmergencyContactItem.fromMap(Map<String, dynamic> map) {
    return EmergencyContactItem(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      relationship: (map['relationship'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      isPrimary: map['isPrimary'] == true,
    );
  }

  EmergencyContactItem copyWith({
    String? id,
    String? name,
    String? relationship,
    String? phone,
    bool? isPrimary,
  }) {
    return EmergencyContactItem(
      id: id ?? this.id,
      name: name ?? this.name,
      relationship: relationship ?? this.relationship,
      phone: phone ?? this.phone,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }
}

class UserModel {
  final String uid;
  final String userName;
  final String userEmail;
  final String? profilePictureUrl;

  // Demographics & Auto-calculated Metrics
  final DateTime? dateOfBirth;
  final int? userAge;
  final String? userGender;
  final double? userWeight;
  final double? userHeight;
  final double? userBmi;

  // Diagnosed Condition & Sub-classification
  final List<String>? userConditions; // e.g., ['Hypertension', 'Diabetes']
  final String? hypertensionStage; // e.g., 'Stage 1', 'Stage 2', 'Stage 3'
  final String? diabetesType; // e.g., 'Type 1', 'Type 2', 'Gestational'
  final String? emergencyContact; // Primary phone for legacy & portal compatibility
  final List<EmergencyContactItem> emergencyContacts;

  // Mandatory Consents with Timestamps & Version
  final bool hasConsented;
  final bool dataConsentAccepted;
  final DateTime? dataConsentTimestamp;
  final bool clinicalDisclaimerAccepted;
  final DateTime? clinicalDisclaimerTimestamp;
  final String? consentTextVersion;

  // Doctor Link & Data Sharing Consent
  final String? linkedDoctorId;
  final String? linkedDoctorCode;
  final String? linkedDoctorName;
  final String? linkedClinicName;
  final bool doctorShareConsent;
  final DateTime? doctorShareConsentTimestamp;
  final DateTime? doctorLinkedAt;

  UserModel({
    required this.uid,
    required this.userName,
    required this.userEmail,
    this.profilePictureUrl,
    this.dateOfBirth,
    this.userAge,
    this.userGender,
    this.userWeight,
    this.userHeight,
    this.userBmi,
    this.userConditions,
    this.hypertensionStage,
    this.diabetesType,
    this.emergencyContact,
    this.emergencyContacts = const [],
    this.hasConsented = false,
    this.dataConsentAccepted = false,
    this.dataConsentTimestamp,
    this.clinicalDisclaimerAccepted = false,
    this.clinicalDisclaimerTimestamp,
    this.consentTextVersion,
    this.linkedDoctorId,
    this.linkedDoctorCode,
    this.linkedDoctorName,
    this.linkedClinicName,
    this.doctorShareConsent = false,
    this.doctorShareConsentTimestamp,
    this.doctorLinkedAt,
  });

  // --- CONDITION-BASED FEATURE CONTROL HELPERS ---
  bool get isHypertensionActive =>
      userConditions?.contains('Hypertension') ?? false;

  bool get isDiabetesActive =>
      userConditions?.contains('Diabetes') ?? false;

  bool get isBothActive => isHypertensionActive && isDiabetesActive;

  String get activeConditionLabel {
    if (isBothActive) return 'Both';
    if (isHypertensionActive) return 'Hypertension';
    if (isDiabetesActive) return 'Diabetes';
    return 'None';
  }

  bool get hasLinkedDoctor =>
      linkedDoctorId != null &&
          linkedDoctorId!.isNotEmpty &&
          doctorShareConsent;

  // --- EMERGENCY CONTACTS HELPERS ---
  EmergencyContactItem? get primaryEmergencyContact {
    if (emergencyContacts.isNotEmpty) {
      for (final c in emergencyContacts) {
        if (c.isPrimary) return c;
      }
      return emergencyContacts.first;
    }
    if (emergencyContact != null && emergencyContact!.trim().isNotEmpty) {
      return EmergencyContactItem(
        id: 'legacy_primary',
        name: 'Emergency Contact',
        relationship: 'Primary',
        phone: emergencyContact!.trim(),
        isPrimary: true,
      );
    }
    return null;
  }

  String get primaryEmergencyPhone => primaryEmergencyContact?.phone ?? '';

  // --- AUTOMATIC AGE & BMI CALCULATION HELPERS ---
  static int? computeAge(DateTime? dob) {
    if (dob == null) return null;
    final now = DateTime.now();
    int age = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age < 0 ? 0 : age;
  }

  static double? computeBmi(double? weightKg, double? heightCm) {
    if (weightKg == null ||
        heightCm == null ||
        weightKg <= 0 ||
        heightCm <= 0) {
      return null;
    }
    final heightM = heightCm / 100.0;
    final bmi = weightKg / (heightM * heightM);
    return double.parse(bmi.toStringAsFixed(1));
  }

  int? get calculatedAge => computeAge(dateOfBirth) ?? userAge;

  double? get calculatedBmi => computeBmi(userWeight, userHeight) ?? userBmi;

  // Safely parses ISO-8601 Strings, DateTime, or Firestore Timestamps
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

  // Convert Firestore JSON to UserModel object
  factory UserModel.fromMap(Map<String, dynamic> data, String documentId) {
    final bool legacyConsent = data['hasConsented'] == true;
    final DateTime? parsedDob = _parseDateTime(data['dateOfBirth']);
    final double? weight = (data['userWeight'] as num?)?.toDouble();
    final double? height = (data['userHeight'] as num?)?.toDouble();

    final rawList = data['emergencyContacts'];
    List<EmergencyContactItem> parsedContacts = [];
    if (rawList is List) {
      parsedContacts = rawList
          .whereType<Map>()
          .map((e) => EmergencyContactItem.fromMap(Map<String, dynamic>.from(e)))
          .where((c) => c.phone.trim().isNotEmpty || c.name.trim().isNotEmpty)
          .toList();
    }

    final legacyPhone = data['emergencyContact']?.toString().trim();
    if (parsedContacts.isEmpty &&
        legacyPhone != null &&
        legacyPhone.isNotEmpty) {
      parsedContacts = [
        EmergencyContactItem(
          id: 'legacy_primary',
          name: 'Emergency Contact',
          relationship: 'Primary',
          phone: legacyPhone,
          isPrimary: true,
        ),
      ];
    }

    String? resolvedPrimaryPhone = legacyPhone;
    if (parsedContacts.isNotEmpty) {
      final primary = parsedContacts.firstWhere(
            (c) => c.isPrimary,
        orElse: () => parsedContacts.first,
      );
      resolvedPrimaryPhone = primary.phone;
    }

    return UserModel(
      uid: documentId,
      userName: data['userName'] ?? '',
      userEmail: data['userEmail'] ?? '',
      profilePictureUrl: data['profilePictureUrl'],
      dateOfBirth: parsedDob,
      userAge: computeAge(parsedDob) ?? (data['userAge'] as num?)?.toInt(),
      userGender: data['userGender'],
      userWeight: weight,
      userHeight: height,
      userBmi:
      computeBmi(weight, height) ?? (data['userBmi'] as num?)?.toDouble(),
      userConditions: List<String>.from(data['userConditions'] ?? []),
      hypertensionStage: data['hypertensionStage'],
      diabetesType: data['diabetesType'],
      emergencyContact: resolvedPrimaryPhone,
      emergencyContacts: parsedContacts,
      hasConsented: legacyConsent,
      dataConsentAccepted: data['dataConsentAccepted'] ?? legacyConsent,
      dataConsentTimestamp: _parseDateTime(data['dataConsentTimestamp']),
      clinicalDisclaimerAccepted:
      data['clinicalDisclaimerAccepted'] ?? legacyConsent,
      clinicalDisclaimerTimestamp:
      _parseDateTime(data['clinicalDisclaimerTimestamp']),
      consentTextVersion: data['consentTextVersion'],
      linkedDoctorId: data['linkedDoctorId'],
      linkedDoctorCode: data['linkedDoctorCode'],
      linkedDoctorName: data['linkedDoctorName'],
      linkedClinicName: data['linkedClinicName'],
      doctorShareConsent: data['doctorShareConsent'] ?? false,
      doctorShareConsentTimestamp:
      _parseDateTime(data['doctorShareConsentTimestamp']),
      doctorLinkedAt: _parseDateTime(data['doctorLinkedAt']),
    );
  }

  // Convert UserModel object to Firestore JSON
  Map<String, dynamic> toMap() {
    String? primaryPhone = emergencyContact;
    if (emergencyContacts.isNotEmpty) {
      final primary = emergencyContacts.firstWhere(
            (c) => c.isPrimary,
        orElse: () => emergencyContacts.first,
      );
      primaryPhone = primary.phone;
    }

    return {
      'userName': userName,
      'userEmail': userEmail,
      'profilePictureUrl': profilePictureUrl,
      'dateOfBirth': dateOfBirth?.toIso8601String(),
      'userAge': calculatedAge,
      'userGender': userGender,
      'userWeight': userWeight,
      'userHeight': userHeight,
      'userBmi': calculatedBmi,
      'userConditions': userConditions,
      'hypertensionStage': hypertensionStage,
      'diabetesType': diabetesType,
      'emergencyContact': primaryPhone,
      'emergencyContacts': emergencyContacts.map((c) => c.toMap()).toList(),
      'hasConsented': hasConsented,
      'dataConsentAccepted': dataConsentAccepted,
      'dataConsentTimestamp': dataConsentTimestamp?.toIso8601String(),
      'clinicalDisclaimerAccepted': clinicalDisclaimerAccepted,
      'clinicalDisclaimerTimestamp':
      clinicalDisclaimerTimestamp?.toIso8601String(),
      'consentTextVersion': consentTextVersion,
      'linkedDoctorId': linkedDoctorId,
      'linkedDoctorCode': linkedDoctorCode,
      'linkedDoctorName': linkedDoctorName,
      'linkedClinicName': linkedClinicName,
      'doctorShareConsent': doctorShareConsent,
      'doctorShareConsentTimestamp':
      doctorShareConsentTimestamp?.toIso8601String(),
      'doctorLinkedAt': doctorLinkedAt?.toIso8601String(),
    };
  }

  UserModel copyWith({
    String? uid,
    String? userName,
    String? userEmail,
    String? profilePictureUrl,
    DateTime? dateOfBirth,
    int? userAge,
    String? userGender,
    double? userWeight,
    double? userHeight,
    double? userBmi,
    List<String>? userConditions,
    String? hypertensionStage,
    String? diabetesType,
    String? emergencyContact,
    List<EmergencyContactItem>? emergencyContacts,
    bool? hasConsented,
    bool? dataConsentAccepted,
    DateTime? dataConsentTimestamp,
    bool? clinicalDisclaimerAccepted,
    DateTime? clinicalDisclaimerTimestamp,
    String? consentTextVersion,
    String? linkedDoctorId,
    String? linkedDoctorCode,
    String? linkedDoctorName,
    String? linkedClinicName,
    bool? doctorShareConsent,
    DateTime? doctorShareConsentTimestamp,
    DateTime? doctorLinkedAt,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      userName: userName ?? this.userName,
      userEmail: userEmail ?? this.userEmail,
      profilePictureUrl: profilePictureUrl ?? this.profilePictureUrl,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      userAge: userAge ?? this.userAge,
      userGender: userGender ?? this.userGender,
      userWeight: userWeight ?? this.userWeight,
      userHeight: userHeight ?? this.userHeight,
      userBmi: userBmi ?? this.userBmi,
      userConditions: userConditions ?? this.userConditions,
      hypertensionStage: hypertensionStage ?? this.hypertensionStage,
      diabetesType: diabetesType ?? this.diabetesType,
      emergencyContact: emergencyContact ?? this.emergencyContact,
      emergencyContacts: emergencyContacts ?? this.emergencyContacts,
      hasConsented: hasConsented ?? this.hasConsented,
      dataConsentAccepted: dataConsentAccepted ?? this.dataConsentAccepted,
      dataConsentTimestamp: dataConsentTimestamp ?? this.dataConsentTimestamp,
      clinicalDisclaimerAccepted:
      clinicalDisclaimerAccepted ?? this.clinicalDisclaimerAccepted,
      clinicalDisclaimerTimestamp:
      clinicalDisclaimerTimestamp ?? this.clinicalDisclaimerTimestamp,
      consentTextVersion: consentTextVersion ?? this.consentTextVersion,
      linkedDoctorId: linkedDoctorId ?? this.linkedDoctorId,
      linkedDoctorCode: linkedDoctorCode ?? this.linkedDoctorCode,
      linkedDoctorName: linkedDoctorName ?? this.linkedDoctorName,
      linkedClinicName: linkedClinicName ?? this.linkedClinicName,
      doctorShareConsent: doctorShareConsent ?? this.doctorShareConsent,
      doctorShareConsentTimestamp:
      doctorShareConsentTimestamp ?? this.doctorShareConsentTimestamp,
      doctorLinkedAt: doctorLinkedAt ?? this.doctorLinkedAt,
    );
  }
}