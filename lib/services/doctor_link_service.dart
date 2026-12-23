import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';
import 'notification_service.dart';

class DoctorProfile {
  final String doctorId;
  final String doctorCode;
  final String fullName;
  final String clinicName;
  final String mmcNumber;
  final String status;

  DoctorProfile({
    required this.doctorId,
    required this.doctorCode,
    required this.fullName,
    required this.clinicName,
    required this.mmcNumber,
    required this.status,
  });

  factory DoctorProfile.fromMap(Map<String, dynamic> data, String docId) {
    return DoctorProfile(
      doctorId: docId,
      doctorCode: (data['doctorCode'] ?? '').toString(),
      fullName: (data['fullName'] ?? data['name'] ?? 'Doctor').toString(),
      clinicName:
      (data['clinicName'] ?? data['clinic'] ?? 'Registered Clinic').toString(),
      mmcNumber: (data['mmcNumber'] ?? '').toString(),
      status: (data['status'] ?? 'Pending').toString(),
    );
  }
}

class DoctorAlertModel {
  final String id;
  final String patientId;
  final String patientName;
  final String patientCondition;
  final String doctorId;
  final String doctorName;
  final String clinicName;
  final String? recordId;
  final int? systolic;
  final int? diastolic;
  final double? glucoseValue;
  final String? glucoseType;
  final String riskLevel;
  final String clinicalSummary;
  final String? symptomNote;
  final String status; // 'Sent', 'Seen', 'Reviewed', 'Resolved'
  final String? doctorNotes;
  final DateTime createdAt;
  final DateTime updatedAt;

  DoctorAlertModel({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.patientCondition,
    required this.doctorId,
    required this.doctorName,
    required this.clinicName,
    this.recordId,
    this.systolic,
    this.diastolic,
    this.glucoseValue,
    this.glucoseType,
    required this.riskLevel,
    required this.clinicalSummary,
    this.symptomNote,
    required this.status,
    this.doctorNotes,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'patientId': patientId,
      'patientName': patientName,
      'patientCondition': patientCondition,
      'doctorId': doctorId,
      'doctorName': doctorName,
      'clinicName': clinicName,
      'recordId': recordId,
      'systolic': systolic,
      'diastolic': diastolic,
      'glucoseValue': glucoseValue,
      'glucoseType': glucoseType,
      'riskLevel': riskLevel,
      'clinicalSummary': clinicalSummary,
      'symptomNote': symptomNote,
      'status': status,
      'doctorNotes': doctorNotes ?? '',
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory DoctorAlertModel.fromMap(Map<String, dynamic> data, String docId) {
    DateTime parseDt(dynamic val) {
      if (val is DateTime) return val;
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      try {
        final d = (val as dynamic).toDate();
        if (d is DateTime) return d;
      } catch (_) {}
      return DateTime.now();
    }

    return DoctorAlertModel(
      id: docId,
      patientId: (data['patientId'] ?? '').toString(),
      patientName: (data['patientName'] ?? '').toString(),
      patientCondition: (data['patientCondition'] ?? '').toString(),
      doctorId: (data['doctorId'] ?? '').toString(),
      doctorName: (data['doctorName'] ?? '').toString(),
      clinicName: (data['clinicName'] ?? '').toString(),
      recordId: data['recordId']?.toString(),
      systolic: (data['systolic'] as num?)?.toInt(),
      diastolic: (data['diastolic'] as num?)?.toInt(),
      glucoseValue: (data['glucoseValue'] as num?)?.toDouble(),
      glucoseType: data['glucoseType']?.toString(),
      riskLevel: (data['riskLevel'] ?? 'HIGH').toString(),
      clinicalSummary: (data['clinicalSummary'] ?? '').toString(),
      symptomNote: data['symptomNote']?.toString(),
      status: (data['status'] ?? 'Sent').toString(),
      doctorNotes: data['doctorNotes']?.toString(),
      createdAt: parseDt(data['createdAt']),
      updatedAt: parseDt(data['updatedAt']),
    );
  }
}

class DoctorLinkService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Extracts normalized Doctor Code from typed input or QR payload
  static String normalizeDoctorCode(String raw) {
    String cleaned = raw.trim();
    if (cleaned.isEmpty) return '';

    // Handle JSON QR payload e.g. {"doctorCode":"DR-123456"}
    if (cleaned.startsWith('{') && cleaned.endsWith('}')) {
      try {
        final decoded = jsonDecode(cleaned);
        if (decoded is Map && decoded['doctorCode'] != null) {
          cleaned = decoded['doctorCode'].toString().trim();
        }
      } catch (_) {}
    }

    // Handle URI QR payload e.g. SugarBeat://doctor/DR-123456
    if (cleaned.contains('/')) {
      cleaned = cleaned.split('/').last.trim();
    }

    return cleaned.toUpperCase();
  }

  /// Looks up a Verified doctor by Doctor Code (matches firestore.rules constraint)
  Future<DoctorProfile?> lookupDoctorByCode(String rawCode) async {
    final code = normalizeDoctorCode(rawCode);
    if (code.isEmpty) return null;

    final query = await _firestore
        .collection('doctors')
        .where('status', isEqualTo: 'Verified')
        .where('doctorCode', isEqualTo: code)
        .limit(1)
        .get()
        .timeout(const Duration(seconds: 6));

    if (query.docs.isEmpty) return null;

    final doc = query.docs.first;
    final profile = DoctorProfile.fromMap(doc.data(), doc.id);
    if (profile.status != 'Verified') {
      throw Exception('Doctor account is pending verification.');
    }
    return profile;
  }

  /// Links the current patient to the verified doctor with consent timestamp
  Future<void> linkToDoctor({
    required DoctorProfile doctor,
    required bool shareConsentAccepted,
  }) async {
    if (!shareConsentAccepted) {
      throw Exception('Sharing consent is required.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('User not logged in.');

    final nowIso = DateTime.now().toIso8601String();

    await _firestore.collection('users').doc(user.uid).set({
      'linkedDoctorId': doctor.doctorId,
      'linkedDoctorCode': doctor.doctorCode,
      'linkedDoctorName': doctor.fullName,
      'linkedClinicName': doctor.clinicName,
      'doctorShareConsent': true,
      'doctorShareConsentTimestamp': nowIso,
      'doctorLinkedAt': nowIso,
    }, SetOptions(merge: true)).timeout(const Duration(seconds: 5));

    // Mirror link under doctor's linked_patients subcollection for portal queries
    try {
      await _firestore
          .collection('doctors')
          .doc(doctor.doctorId)
          .collection('linked_patients')
          .doc(user.uid)
          .set({
        'patientId': user.uid,
        'linkedAt': nowIso,
        'consentAccepted': true,
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  /// Immediately revokes doctor access to patient data
  Future<void> unlinkDoctor({String? currentDoctorId}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('User not logged in.');

    await _firestore.collection('users').doc(user.uid).set({
      'linkedDoctorId': null,
      'linkedDoctorCode': null,
      'linkedDoctorName': null,
      'linkedClinicName': null,
      'doctorShareConsent': false,
      'doctorUnlinkedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true)).timeout(const Duration(seconds: 5));

    if (currentDoctorId != null && currentDoctorId.isNotEmpty) {
      try {
        await _firestore
            .collection('doctors')
            .doc(currentDoctorId)
            .collection('linked_patients')
            .doc(user.uid)
            .delete()
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  /// Submits a high-risk reading alert to the patient's linked doctor
  Future<DoctorAlertModel> submitHighRiskAlert({
    required UserModel patient,
    String? recordId,
    int? systolic,
    int? diastolic,
    double? glucose,
    String? glucoseType,
    required String riskLevel,
    required String clinicalSummary,
    String? symptomNote,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('User not logged in.');
    if (!patient.hasLinkedDoctor) {
      throw Exception('No linked doctor found.');
    }

    final now = DateTime.now();
    final docRef = _firestore.collection('doctor_alerts').doc();

    final alert = DoctorAlertModel(
      id: docRef.id,
      patientId: user.uid,
      patientName: patient.userName,
      patientCondition: patient.activeConditionLabel,
      doctorId: patient.linkedDoctorId!,
      doctorName: patient.linkedDoctorName ?? 'Doctor',
      clinicName: patient.linkedClinicName ?? '',
      recordId: recordId,
      systolic: systolic,
      diastolic: diastolic,
      glucoseValue: glucose,
      glucoseType: glucoseType,
      riskLevel: riskLevel,
      clinicalSummary: clinicalSummary,
      symptomNote:
      (symptomNote != null && symptomNote.trim().isNotEmpty)
          ? symptomNote.trim()
          : null,
      status: 'Sent',
      doctorNotes: '',
      createdAt: now,
      updatedAt: now,
    );

    await docRef.set(alert.toMap()).timeout(const Duration(seconds: 5));

    await NotificationService().sendDoctorAlertSubmittedNotification(
      recordId: recordId ?? docRef.id,
      doctorName: alert.doctorName,
    );

    return alert;
  }

  /// Streams all high-risk alerts submitted by the current patient
  Stream<List<DoctorAlertModel>> streamPatientAlerts() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value([]);

    return _firestore
        .collection('doctor_alerts')
        .where('patientId', isEqualTo: user.uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => DoctorAlertModel.fromMap(d.data(), d.id))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Streams a specific alert document to reflect live Sent / Seen / Reviewed updates
  Stream<DoctorAlertModel?> streamAlertById(String alertId) {
    if (alertId.isEmpty) return Stream.value(null);
    return _firestore
        .collection('doctor_alerts')
        .doc(alertId)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return DoctorAlertModel.fromMap(doc.data()!, doc.id);
    });
  }
}