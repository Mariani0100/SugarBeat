import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/adherence_log_model.dart';
import '../models/health_record_model.dart';
import '../models/medication_model.dart';
import '../models/user_model.dart';
import 'clinical_risk_engine.dart';
import 'health_data_service.dart';

class PdfReportService {
  final HealthDataService _healthDataService = HealthDataService();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<Uint8List> generatePatientReport({
    required UserModel user,
    DateTime? startDate,
    DateTime? endDate,
    String languageCode = 'en',
  }) async {
    final bool isMalay = languageCode == 'ms';
    final bool showBp = user.isHypertensionActive;
    final bool showGlucose = user.isDiabetesActive;

    final DateTime? effectiveEnd = endDate != null
        ? DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59)
        : null;

    final rawRecords = await _healthDataService.fetchRecordsForRange(
      startDate: startDate,
      endDate: effectiveEnd,
      descending: true,
    );

    final filteredRecords = HealthDataService.filterByActiveConditions(
      rawRecords,
      isHypertensionActive: showBp,
      isDiabetesActive: showGlucose,
    );

    final List<MedicationModel> medications = await _fetchMedications(user.uid,
        showBp: showBp, showGlucose: showGlucose);
    final List<AdherenceLogModel> adherenceLogs = await _fetchAdherenceLogs(
        user.uid,
        startDate: startDate,
        endDate: effectiveEnd);

    return _buildPdfBytes(
      user: user,
      records: filteredRecords,
      medications: medications,
      adherenceLogs: adherenceLogs,
      startDate: startDate,
      endDate: effectiveEnd,
      isMalay: isMalay,
    );
  }

  Future<List<MedicationModel>> _fetchMedications(
      String uid, {
        required bool showBp,
        required bool showGlucose,
      }) async {
    try {
      final snap = await _firestore
          .collection('users')
          .doc(uid)
          .collection('medications')
          .where('isActive', isEqualTo: true)
          .get()
          .timeout(const Duration(seconds: 3));

      return snap.docs
          .map((d) => MedicationModel.fromMap(d.data(), d.id))
          .where((m) {
        if (m.medCondition == 'Hypertension') return showBp;
        if (m.medCondition == 'Diabetes') return showGlucose;
        return true;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<AdherenceLogModel>> _fetchAdherenceLogs(
      String uid, {
        DateTime? startDate,
        DateTime? endDate,
      }) async {
    try {
      final snap = await _firestore
          .collection('users')
          .doc(uid)
          .collection('adherence_logs')
          .get()
          .timeout(const Duration(seconds: 3));

      return snap.docs
          .map((d) => AdherenceLogModel.fromMap(d.data(), d.id))
          .where((log) {
        if (startDate != null && log.scheduledDate.isBefore(startDate)) {
          return false;
        }
        if (endDate != null && log.scheduledDate.isAfter(endDate)) {
          return false;
        }
        return true;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<Uint8List> _buildPdfBytes({
    required UserModel user,
    required List<HealthRecordModel> records,
    required List<MedicationModel> medications,
    required List<AdherenceLogModel> adherenceLogs,
    DateTime? startDate,
    DateTime? endDate,
    required bool isMalay,
  }) async {
    final doc = pw.Document();
    final bool showBp = user.isHypertensionActive;
    final bool showGlucose = user.isDiabetesActive;
    final now = DateTime.now();

    final baseTheme = pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );

    int highCount = 0;
    int modCount = 0;
    int lowCount = 0;

    final List<int> sysList = [];
    final List<int> diaList = [];
    final List<double> gluList = [];

    final List<List<String>> tableRows = [];

    for (final rec in records) {
      final assess = HealthDataService.assessForActiveConditions(
        rec,
        isHypertensionActive: showBp,
        isDiabetesActive: showGlucose,
      );

      if (assess.combinedRisk == RiskLevel.high) {
        highCount++;
      } else if (assess.combinedRisk == RiskLevel.moderate) {
        modCount++;
      } else if (assess.combinedRisk == RiskLevel.low) {
        lowCount++;
      }

      if (showBp && rec.systolic != null && rec.diastolic != null) {
        sysList.add(rec.systolic!);
        diaList.add(rec.diastolic!);
      }
      if (showGlucose && rec.glucoseValue != null) {
        gluList.add(rec.glucoseValue!);
      }

      final dateStr = DateFormat('dd/MM/yy HH:mm').format(rec.recordTime);
      final riskStr = _riskText(assess.combinedRisk, isMalay);

      if (showBp && showGlucose) {
        tableRows.add([
          dateStr,
          rec.period,
          rec.systolic != null ? '${rec.systolic}/${rec.diastolic}' : '-',
          rec.glucoseValue != null
              ? rec.glucoseValue!.toStringAsFixed(1)
              : '-',
          rec.glucoseType ?? '-',
          riskStr,
        ]);
      } else if (showBp) {
        tableRows.add([
          dateStr,
          rec.period,
          rec.systolic != null ? '${rec.systolic}/${rec.diastolic}' : '-',
          riskStr,
        ]);
      } else {
        tableRows.add([
          dateStr,
          rec.period,
          rec.glucoseValue != null
              ? rec.glucoseValue!.toStringAsFixed(1)
              : '-',
          rec.glucoseType ?? '-',
          riskStr,
        ]);
      }
    }

    String bpAvg = '-';
    String bpHigh = '-';
    String bpLow = '-';
    if (sysList.isNotEmpty) {
      final avgS = (sysList.reduce((a, b) => a + b) / sysList.length).round();
      final avgD = (diaList.reduce((a, b) => a + b) / diaList.length).round();
      final sSorted = [...sysList]..sort();
      final dSorted = [...diaList]..sort();
      bpAvg = '$avgS/$avgD mmHg';
      bpHigh = '${sSorted.last}/${dSorted.last} mmHg';
      bpLow = '${sSorted.first}/${dSorted.first} mmHg';
    }

    String gluAvg = '-';
    String gluHigh = '-';
    String gluLow = '-';
    if (gluList.isNotEmpty) {
      final avgG = gluList.reduce((a, b) => a + b) / gluList.length;
      final gSorted = [...gluList]..sort();
      gluAvg = '${avgG.toStringAsFixed(1)} mmol/L';
      gluHigh = '${gSorted.last.toStringAsFixed(1)} mmol/L';
      gluLow = '${gSorted.first.toStringAsFixed(1)} mmol/L';
    }

    int takenCount = 0;
    int missedCount = 0;
    int skippedCount = 0;
    for (final log in adherenceLogs) {
      if (log.status == 'Taken') {
        takenCount++;
      } else if (log.status == 'Missed') {
        missedCount++;
      } else if (log.status == 'Skipped') {
        skippedCount++;
      }
    }
    final int totalDoses = takenCount + missedCount + skippedCount;
    final double adherencePct =
    totalDoses > 0 ? (takenCount / totalDoses) * 100.0 : 100.0;

    final String dateRangeText = (startDate == null && endDate == null)
        ? (isMalay
        ? 'Semua bacaan sejak mula digunakan'
        : 'All readings since first use')
        : '${startDate != null ? DateFormat('dd MMM yyyy').format(startDate) : (isMalay ? 'Mula' : 'Start')} - ${endDate != null ? DateFormat('dd MMM yyyy').format(endDate) : DateFormat('dd MMM yyyy').format(now)}';

    String conditionDetail = user.activeConditionLabel;
    if (showBp && user.hypertensionStage != null) {
      conditionDetail += ' (${user.hypertensionStage}';
      if (showGlucose && user.diabetesType != null) {
        conditionDetail += ', ${user.diabetesType})';
      } else {
        conditionDetail += ')';
      }
    } else if (showGlucose && user.diabetesType != null) {
      conditionDetail += ' (${user.diabetesType})';
    }

    final List<String> tableHeaders = (showBp && showGlucose)
        ? [
      isMalay ? 'Tarikh & Masa' : 'Date & Time',
      isMalay ? 'Tempoh' : 'Period',
      'BP (mmHg)',
      isMalay ? 'Glukosa' : 'Glucose',
      isMalay ? 'Jenis' : 'Type',
      isMalay ? 'Risiko' : 'Risk',
    ]
        : showBp
        ? [
      isMalay ? 'Tarikh & Masa' : 'Date & Time',
      isMalay ? 'Tempoh' : 'Period',
      'BP (mmHg)',
      isMalay ? 'Risiko' : 'Risk',
    ]
        : [
      isMalay ? 'Tarikh & Masa' : 'Date & Time',
      isMalay ? 'Tempoh' : 'Period',
      isMalay ? 'Glukosa (mmol/L)' : 'Glucose (mmol/L)',
      isMalay ? 'Jenis' : 'Type',
      isMalay ? 'Risiko' : 'Risk',
    ];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: baseTheme,
        margin: const pw.EdgeInsets.all(28),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'SugarBeat — ${isMalay ? 'Laporan Kesihatan Pesakit' : 'Patient Health Report'}',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromInt(0xFF17105C),
                  ),
                ),
                pw.Text(
                  DateFormat('dd MMM yyyy, h:mm a').format(now),
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.Divider(color: PdfColor.fromInt(0xFFD7DAE6), thickness: 1),
            pw.SizedBox(height: 6),
          ],
        ),
        footer: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Divider(color: PdfColors.grey300),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    isMalay
                        ? 'Penafian: Tahap risiko mengikut CPG KKM Malaysia. Laporan ini untuk pemantauan kendiri dan rujukan doktor, bukan diagnosis perubatan.'
                        : 'Disclaimer: Risk levels follow Malaysian MOH CPG guidelines. For self-monitoring and doctor consultation only, not a medical diagnosis.',
                    style: const pw.TextStyle(
                      fontSize: 8,
                      color: PdfColors.grey600,
                    ),
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Text(
                  '${isMalay ? 'Halaman' : 'Page'} ${context.pageNumber} / ${context.pagesCount}',
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ],
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF3F4F8),
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColor.fromInt(0xFFD7DAE6)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  isMalay ? 'PROFIL PESAKIT' : 'PATIENT PROFILE',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromInt(0xFF17105C),
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        '${isMalay ? 'Nama' : 'Name'}: ${user.userName}',
                        style: pw.TextStyle(
                            fontSize: 10, fontWeight: pw.FontWeight.bold),
                      ),
                    ),
                    pw.Text(
                      '${isMalay ? 'Umur / Jantina' : 'Age / Gender'}: ${user.calculatedAge ?? '-'} / ${user.userGender ?? '-'}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
                pw.SizedBox(height: 4),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'BMI: ${user.calculatedBmi != null ? user.calculatedBmi!.toStringAsFixed(1) : '-'}'
                          '${user.userWeight != null ? ' (${user.userWeight} kg, ${user.userHeight ?? '-'} cm)' : ''}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      '${isMalay ? 'Penyakit' : 'Condition'}: $conditionDetail',
                      style: pw.TextStyle(
                          fontSize: 10, fontWeight: pw.FontWeight.bold),
                    ),
                  ],
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  '${isMalay ? 'Julat Tarikh Laporan' : 'Report Date Range'}: $dateRangeText',
                  style: const pw.TextStyle(
                      fontSize: 9, color: PdfColors.grey700),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          pw.Text(
            isMalay ? 'RINGKASAN STATISTIK' : 'STATISTICAL SUMMARY',
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF17105C),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '${isMalay ? 'Jumlah Bacaan' : 'Total Readings'}: ${records.length}   |   '
                      '${isMalay ? 'Rendah' : 'Low'}: $lowCount   |   '
                      '${isMalay ? 'Sederhana' : 'Moderate'}: $modCount   |   '
                      '${isMalay ? 'Tinggi' : 'High'}: $highCount',
                  style: pw.TextStyle(
                      fontSize: 9.5, fontWeight: pw.FontWeight.bold),
                ),
                if (showBp) ...[
                  pw.SizedBox(height: 6),
                  pw.Text(
                    '${isMalay ? 'Tekanan Darah' : 'Blood Pressure'}: '
                        '${isMalay ? 'Purata' : 'Avg'} $bpAvg   |   '
                        '${isMalay ? 'Tertinggi' : 'Highest'} $bpHigh   |   '
                        '${isMalay ? 'Terendah' : 'Lowest'} $bpLow',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                ],
                if (showGlucose) ...[
                  pw.SizedBox(height: 6),
                  pw.Text(
                    '${isMalay ? 'Glukosa Darah' : 'Blood Glucose'}: '
                        '${isMalay ? 'Purata' : 'Avg'} $gluAvg   |   '
                        '${isMalay ? 'Tertinggi' : 'Highest'} $gluHigh   |   '
                        '${isMalay ? 'Terendah' : 'Lowest'} $gluLow',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          pw.Text(
            isMalay
                ? 'RINGKASAN KEPATUHAN UBAT'
                : 'MEDICATION ADHERENCE SUMMARY',
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF17105C),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '${isMalay ? 'Kadar Kepatuhan' : 'Adherence Rate'}: ${adherencePct.toStringAsFixed(0)}%   '
                      '($takenCount ${isMalay ? 'Diambil' : 'Taken'}, '
                      '$missedCount ${isMalay ? 'Terlepas' : 'Missed'}, '
                      '$skippedCount ${isMalay ? 'Dilangkau' : 'Skipped'})',
                  style: pw.TextStyle(
                      fontSize: 9.5, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 4),
                if (medications.isEmpty)
                  pw.Text(
                    isMalay
                        ? 'Tiada ubat aktif direkodkan untuk penyakit ini.'
                        : 'No active medications listed for active condition(s).',
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey700),
                  )
                else
                  pw.Text(
                    '${isMalay ? 'Ubat Aktif' : 'Active Medications'}: '
                        '${medications.map((m) => '${m.medName} ${m.medDosage.toStringAsFixed(m.medDosage == m.medDosage.roundToDouble() ? 0 : 1)}${m.medDosageUnit} (${m.medFrequency} @ ${m.formattedReminderSchedule})').join('; ')}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          pw.Text(
            isMalay ? 'JADUAL BACAAN KESIHATAN' : 'HEALTH READINGS TABLE',
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF17105C),
            ),
          ),
          pw.SizedBox(height: 6),
          if (tableRows.isEmpty)
            pw.Text(
              isMalay
                  ? 'Tiada rekod bacaan dalam julat tarikh yang dipilih.'
                  : 'No readings recorded in the selected date range.',
              style:
              const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
            )
          else
            pw.TableHelper.fromTextArray(
              headers: tableHeaders,
              data: tableRows,
              headerStyle: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFF17105C)),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding:
              const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              rowDecoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                ),
              ),
            ),
        ],
      ),
    );

    return doc.save();
  }

  String _riskText(RiskLevel level, bool isMalay) {
    switch (level) {
      case RiskLevel.low:
        return isMalay ? 'Rendah' : 'Low';
      case RiskLevel.moderate:
        return isMalay ? 'Sederhana' : 'Moderate';
      case RiskLevel.high:
        return isMalay ? 'Tinggi' : 'High';
      case RiskLevel.unknown:
        return '-';
    }
  }

  Future<void> previewOrSavePdf(Uint8List bytes, String fileName) async {
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
      name: fileName,
    );
  }

  Future<void> sharePdf(Uint8List bytes, String fileName) async {
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  }

  static UserModel fallbackUserFromAuth() {
    final authUser = FirebaseAuth.instance.currentUser;
    return UserModel(
      uid: authUser?.uid ?? '',
      userName: authUser?.displayName ?? 'Patient',
      userEmail: authUser?.email ?? '',
      userConditions: ['Hypertension', 'Diabetes'],
    );
  }
}