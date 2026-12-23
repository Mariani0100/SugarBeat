import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:chronic_care_app/models/adherence_log_model.dart';
import 'package:chronic_care_app/models/health_record_model.dart';
import 'package:chronic_care_app/models/medication_model.dart';
import 'package:chronic_care_app/models/notification_model.dart';
import 'package:chronic_care_app/models/user_model.dart';
import 'package:chronic_care_app/services/clinical_risk_engine.dart';
import 'package:chronic_care_app/services/doctor_link_service.dart';
import 'package:chronic_care_app/services/education_service.dart';
import 'package:chronic_care_app/services/health_data_service.dart';
import 'package:chronic_care_app/utils/app_strings.dart';

class _AuditEntry {
  final String id;
  final String category;
  final String severity; // CRITICAL, MAJOR, MODERATE, MINOR, INFO
  final String title;
  final bool passed;
  final String detail;

  _AuditEntry({
    required this.id,
    required this.category,
    required this.severity,
    required this.title,
    required this.passed,
    required this.detail,
  });
}

final List<_AuditEntry> _results = [];

String _readText(String relativePath) {
  final file = File(relativePath);
  if (!file.existsSync()) {
    throw TestFailure('Missing expected file: $relativePath');
  }
  return file.readAsStringSync();
}

List<File> _dartFilesIn(String dirPath) {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) return [];
  return dir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.dart'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

String _extractJsFunction(String source, String funcName) {
  final sig = 'function $funcName(';
  final start = source.indexOf(sig);
  if (start == -1) return '';
  final bodyStart = source.indexOf('{', start);
  if (bodyStart == -1) return '';
  int depth = 0;
  for (int i = bodyStart; i < source.length; i++) {
    final ch = source[i];
    if (ch == '{') depth++;
    if (ch == '}') {
      depth--;
      if (depth == 0) {
        return source.substring(start, i + 1);
      }
    }
  }
  return '';
}

void _auditTest({
  required String id,
  required String category,
  required String severity,
  required String title,
  required void Function() check,
}) {
  test('[$id][$severity] $category — $title', () {
    try {
      check();
      _results.add(_AuditEntry(
        id: id,
        category: category,
        severity: severity,
        title: title,
        passed: true,
        detail: 'OK',
      ));
    } catch (e) {
      final msg = e.toString().replaceAll('\n', ' | ');
      _results.add(_AuditEntry(
        id: id,
        category: category,
        severity: severity,
        title: title,
        passed: false,
        detail: msg,
      ));
      rethrow;
    }
  });
}

void main() {
  tearDownAll(() {
    final total = _results.length;
    final passed = _results.where((r) => r.passed).length;
    final failed = total - passed;

    final buf = StringBuffer();
    buf.writeln('');
    buf.writeln('========================================================================');
    buf.writeln('  SUGARBEAT FULL-STACK RAW AUDIT REPORT (NO SUGAR COATING)');
    buf.writeln('========================================================================');
    buf.writeln('  TOTAL: $total  |  PASSED: $passed  |  FAILED: $failed');
    buf.writeln('  RAW PASS RATE: ${total == 0 ? 0 : ((passed / total) * 100).toStringAsFixed(1)}%');
    buf.writeln('------------------------------------------------------------------------');

    final categories = _results.map((r) => r.category).toSet().toList();
    for (final cat in categories) {
      final items = _results.where((r) => r.category == cat).toList();
      final catPass = items.where((r) => r.passed).length;
      final catFail = items.length - catPass;
      buf.writeln('');
      buf.writeln('[$cat]  PASS: $catPass  |  FAIL: $catFail');
      for (final r in items) {
        final status = r.passed ? 'PASS' : 'FAIL';
        buf.writeln('  [$status] ${r.id} (${r.severity}) ${r.title}');
        if (!r.passed) {
          buf.writeln('         -> ${r.detail}');
        }
      }
    }

    final critFail = _results.where((r) => !r.passed && r.severity == 'CRITICAL').length;
    final majFail = _results.where((r) => !r.passed && r.severity == 'MAJOR').length;
    final modFail = _results.where((r) => !r.passed && r.severity == 'MODERATE').length;
    final minFail = _results.where((r) => !r.passed && r.severity == 'MINOR').length;

    buf.writeln('');
    buf.writeln('------------------------------------------------------------------------');
    buf.writeln('  FAILED BY SEVERITY: CRITICAL=$critFail | MAJOR=$majFail | MODERATE=$modFail | MINOR=$minFail');
    buf.writeln('========================================================================');
    // ignore: avoid_print
    print(buf.toString());
  });

  // =========================================================================
  // 1. BACKEND & CLINICAL LOGIC (MOBILE APP)
  // =========================================================================
  const catAppBackend = 'APP BACKEND & CLINICAL';

  _auditTest(
    id: 'B01',
    category: catAppBackend,
    severity: 'CRITICAL',
    title: 'MOH CPG 2018 BP staging (all 6 tiers, 120/80 strictly Normal/LOW)',
    check: () {
      final cases = <(int, int, RiskLevel, String)>[
        (115, 75, RiskLevel.low, 'Optimal BP'),
        (120, 80, RiskLevel.low, 'Normal BP'),
        (129, 84, RiskLevel.low, 'Normal BP'),
        (130, 85, RiskLevel.moderate, 'At Risk / Prehypertension'),
        (140, 90, RiskLevel.high, 'Hypertension Stage 1 (Mild)'),
        (148, 82, RiskLevel.high, 'Hypertension Stage 1 (Isolated Systolic)'),
        (160, 100, RiskLevel.high, 'Hypertension Stage 2 (Moderate)'),
        (180, 110, RiskLevel.high, 'Hypertension Stage 3 (Severe)'),
      ];
      for (final c in cases) {
        final res = ClinicalRiskEngine.evaluate(
          systolic: c.$1,
          diastolic: c.$2,
          evaluateBp: true,
          evaluateGlucose: false,
        );
        expect(res.bpRisk, c.$3, reason: 'BP ${c.$1}/${c.$2} risk mismatch');
        expect(res.bpDiagnosis, c.$4, reason: 'BP ${c.$1}/${c.$2} label mismatch');
      }
    },
  );

  _auditTest(
    id: 'B02',
    category: catAppBackend,
    severity: 'CRITICAL',
    title: 'DM CPG 2020 Hypoglycemia & Before-meal targets',
    check: () {
      expect(
        ClinicalRiskEngine.evaluate(
          glucose: 3.8,
          glucoseType: 'Before meal',
          evaluateBp: false,
          evaluateGlucose: true,
        ).glucoseRisk,
        RiskLevel.high,
      );
      expect(
        ClinicalRiskEngine.evaluate(
          glucose: 7.0,
          glucoseType: 'Before meal',
          evaluateBp: false,
          evaluateGlucose: true,
        ).glucoseRisk,
        RiskLevel.low,
      );
      expect(
        ClinicalRiskEngine.evaluate(
          glucose: 7.1,
          glucoseType: 'Before meal',
          evaluateBp: false,
          evaluateGlucose: true,
        ).glucoseRisk,
        RiskLevel.moderate,
      );
      expect(
        ClinicalRiskEngine.evaluate(
          glucose: 10.0,
          glucoseType: 'Before meal',
          evaluateBp: false,
          evaluateGlucose: true,
        ).glucoseRisk,
        RiskLevel.high,
      );
    },
  );

  _auditTest(
    id: 'B03',
    category: catAppBackend,
    severity: 'CRITICAL',
    title: 'Post-meal (2h) 8.0 mmol/L matches UI/Groq/AGENTS.md (<8.5 = LOW)',
    check: () {
      final res = ClinicalRiskEngine.evaluate(
        glucose: 8.0,
        glucoseType: 'Post-meal (2h)',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(
        res.glucoseRisk,
        RiskLevel.low,
        reason:
        'CONTRADICTION: Engine marks 8.0 mmol/L Post-meal (2h) as ${res.glucoseRisk.name.toUpperCase()} (>=7.8), '
            'but Dashboard, Log screen, Trend Charts, GroqService, Web Portal HTML, and AGENTS.md ALL state <8.5 mmol/L is Normal/On-target.',
      );
    },
  );

  _auditTest(
    id: 'B04',
    category: catAppBackend,
    severity: 'CRITICAL',
    title: '3x3 Combined Alert Priority Matrix matches Report Table 4.7.2 (Option B)',
    check: () {
      const bpVals = {
        RiskLevel.low: (118, 76),
        RiskLevel.moderate: (134, 86),
        RiskLevel.high: (150, 95),
      };
      const gluVals = {
        RiskLevel.low: 5.8,
        RiskLevel.moderate: 8.2,
        RiskLevel.high: 10.5,
      };
      final expected = <(RiskLevel, RiskLevel, RiskLevel, bool)>[
        (RiskLevel.low, RiskLevel.low, RiskLevel.low, false),
        (RiskLevel.low, RiskLevel.moderate, RiskLevel.moderate, false),
        (RiskLevel.low, RiskLevel.high, RiskLevel.high, false),
        (RiskLevel.moderate, RiskLevel.low, RiskLevel.moderate, false),
        (RiskLevel.moderate, RiskLevel.moderate, RiskLevel.moderate, true),
        (RiskLevel.moderate, RiskLevel.high, RiskLevel.high, false),
        (RiskLevel.high, RiskLevel.low, RiskLevel.high, false),
        (RiskLevel.high, RiskLevel.moderate, RiskLevel.high, false),
        (RiskLevel.high, RiskLevel.high, RiskLevel.high, true),
      ];
      for (final row in expected) {
        final bp = bpVals[row.$1]!;
        final glu = gluVals[row.$2]!;
        final res = ClinicalRiskEngine.evaluate(
          systolic: bp.$1,
          diastolic: bp.$2,
          glucose: glu,
          glucoseType: 'Before meal',
          evaluateBp: true,
          evaluateGlucose: true,
        );
        expect(res.combinedRisk, row.$3, reason: '${row.$1}+${row.$2}');
        if (row.$4) {
          expect(res.clinicalSummary, contains('Both flagged'));
        }
      }
    },
  );

  _auditTest(
    id: 'B05',
    category: catAppBackend,
    severity: 'MAJOR',
    title: 'Condition isolation (HTN-only ignores glucose; DM-only ignores BP)',
    check: () {
      final dmOnly = ClinicalRiskEngine.evaluate(
        systolic: 190,
        diastolic: 120,
        glucose: 5.5,
        glucoseType: 'Before meal',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(dmOnly.bpRisk, RiskLevel.unknown);
      expect(dmOnly.combinedRisk, RiskLevel.low);

      final htnOnly = ClinicalRiskEngine.evaluate(
        systolic: 118,
        diastolic: 76,
        glucose: 20.0,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(htnOnly.glucoseRisk, RiskLevel.unknown);
      expect(htnOnly.combinedRisk, RiskLevel.low);

      final sample = HealthRecordModel(
        id: 'r1',
        userId: 'u1',
        recordTime: DateTime.now(),
        period: 'Morning',
        systolic: 120,
        diastolic: 80,
      );
      expect(
        HealthDataService.filterByActiveConditions(
          [sample],
          isHypertensionActive: false,
          isDiabetesActive: true,
        ),
        isEmpty,
      );
    },
  );

  _auditTest(
    id: 'B06',
    category: catAppBackend,
    severity: 'MAJOR',
    title: 'LogHealthDataScreen validates systolic > diastolic (blocks e.g. 80/140)',
    check: () {
      final src = _readText('lib/screens/log_health_data_screen.dart');
      final hasComparison = RegExp(
        r'(systolic\s*<=\s*diastolic|diastolic\s*>=\s*systolic|systolic\s*<\s*diastolic|diastolic\s*>\s*systolic)',
      ).hasMatch(src);
      expect(
        hasComparison,
        isTrue,
        reason:
        'log_health_data_screen.dart never checks systolic > diastolic; invalid BP like 80/140 mmHg is accepted.',
      );
    },
  );

  _auditTest(
    id: 'B07',
    category: catAppBackend,
    severity: 'MAJOR',
    title: 'Models handle malformed/null timestamps without crashing StreamBuilder',
    check: () {
      final errors = <String>[];
      try {
        HealthRecordModel.fromMap({'userId': 'u1', 'recordTime': 'NOT_A_DATE'});
      } catch (e) {
        errors.add('HealthRecordModel.fromMap throws ${e.runtimeType}');
      }
      try {
        AdherenceLogModel.fromMap(
          {'userId': 'u1', 'scheduledDate': 'BAD', 'acknowledgedAt': 'BAD'},
          'd1',
        );
      } catch (e) {
        errors.add('AdherenceLogModel.fromMap throws ${e.runtimeType}');
      }
      try {
        NotificationModel.fromMap(
          {'userId': 'u1', 'createdAt': 'BAD'},
          'n1',
        );
      } catch (e) {
        errors.add('NotificationModel.fromMap throws ${e.runtimeType}');
      }
      expect(errors, isEmpty, reason: errors.join('; '));
    },
  );

  _auditTest(
    id: 'B08',
    category: catAppBackend,
    severity: 'MINOR',
    title: 'MedicationModel supports 1x, 2x, 3x daily & amountPerDose formatting',
    check: () {
      final m3 = MedicationModel(
        id: 'm1',
        userId: 'u1',
        medName: 'Metformin',
        medType: 'Tablet',
        medDosage: 500,
        medDosageUnit: 'mg',
        amountPerDose: 2,
        medFrequency: '3 times daily',
        medReminderTime: '08:00 AM',
        medSecondReminderTime: '02:00 PM',
        medThirdReminderTime: '08:00 PM',
        medCondition: 'Diabetes',
        medDays: ['Mon', 'Wed', 'Fri'],
      );
      expect(m3.doseCount, 3);
      expect(m3.reminderTimesList.length, 3);
      expect(m3.formattedAmountPerDose, '2 tablets');
    },
  );

  _auditTest(
    id: 'B09',
    category: catAppBackend,
    severity: 'MINOR',
    title: 'DoctorLinkService.normalizeDoctorCode parses raw, JSON & URI QR payloads',
    check: () {
      expect(DoctorLinkService.normalizeDoctorCode('  dr-ab1234 '), 'DR-AB1234');
      expect(
        DoctorLinkService.normalizeDoctorCode('{"doctorCode":"dr-xy9876"}'),
        'DR-XY9876',
      );
      expect(
        DoctorLinkService.normalizeDoctorCode('SugarBeat://doctor/dr-zz1122'),
        'DR-ZZ1122',
      );
      expect(DoctorLinkService.normalizeDoctorCode('   '), '');
    },
  );

  _auditTest(
    id: 'B10',
    category: catAppBackend,
    severity: 'MAJOR',
    title: 'MedicationService propagates Firestore write errors (no silent catch (_) {})',
    check: () {
      final src = _readText('lib/services/medication_service.dart');
      final silentCatches = RegExp(r'catch\s*\([^)]*\)\s*\{\s*\}').allMatches(src).length;
      expect(
        silentCatches,
        0,
        reason:
        'medication_service.dart has $silentCatches empty catch (_) {} block(s) — add/update/delete silently report success even when Firestore fails.',
      );
    },
  );

  _auditTest(
    id: 'B11',
    category: catAppBackend,
    severity: 'MAJOR',
    title: 'MedicationService queries adherence_logs with date bounds (scalable reads)',
    check: () {
      final src = _readText('lib/services/medication_service.dart');
      final hasUnbounded = RegExp(
        r"collection\('adherence_logs'\)\s*\.(get|snapshots)\(",
      ).allMatches(src).length;
      expect(
        hasUnbounded,
        0,
        reason:
        'medication_service.dart executes $hasUnbounded unbounded adherence_logs query(ies) without .where(...), reading a patient\'s entire lifetime history on every update.',
      );
    },
  );

  _auditTest(
    id: 'B12',
    category: catAppBackend,
    severity: 'MODERATE',
    title: 'HealthDataService offline delete uses pending-delete tombstone sync',
    check: () {
      final src = _readText('lib/services/health_data_service.dart');
      final start = src.indexOf('Future<void> deleteHealthRecord(');
      final end = src.indexOf('// 2. Stream all health records');
      final block = (start != -1 && end != -1) ? src.substring(start, end) : '';
      final hasTombstone = block.contains('pendingDelete') ||
          block.contains('PendingDelete') ||
          block.contains('isDeleted') ||
          block.contains('deleteQueue');
      expect(
        hasTombstone,
        isTrue,
        reason:
        'deleteHealthRecord deletes from SQLite immediately, catches Firestore errors with print() only — offline-deleted records reappear once reconnected.',
      );
    },
  );

  _auditTest(
    id: 'B13',
    category: catAppBackend,
    severity: 'MAJOR',
    title: 'NotificationService avoids unstable String.hashCode for alarm IDs',
    check: () {
      final src = _readText('lib/services/notification_service.dart');
      final usesHashCode = src.contains('medicationId.hashCode');
      expect(
        usesHashCode,
        isFalse,
        reason:
        'notification_service.dart derives alarm IDs from medicationId.hashCode — risk of collisions or ID drift across platforms/rebuilds.',
      );
    },
  );

  _auditTest(
    id: 'B14',
    category: catAppBackend,
    severity: 'MAJOR',
    title: 'NotificationService respects selected medDays (not hardcoded repeatDaily)',
    check: () {
      final src = _readText('lib/services/notification_service.dart');
      final hasMedDaysParam = src.contains('medDays');
      expect(
        hasMedDaysParam,
        isTrue,
        reason:
        'scheduleMedicationWithFollowUp ignores MedicationModel.medDays and schedules repeatDaily: true every day of the week.',
      );
    },
  );

  _auditTest(
    id: 'B15',
    category: catAppBackend,
    severity: 'MODERATE',
    title: 'LogHealthDataScreen re-evaluates HIGH-risk alert when editing a record',
    check: () {
      final src = _readText('lib/screens/log_health_data_screen.dart');
      final start = src.indexOf('if (_isEditing)');
      final end = src.indexOf('final savedRecord =');
      final editBlock = (start != -1 && end != -1) ? src.substring(start, end) : '';
      final triggersAlert = editBlock.contains('HealthAlertScreen') ||
          editBlock.contains('sendAbnormalReadingAlert');
      expect(
        triggersAlert,
        isTrue,
        reason:
        'Editing an existing reading into HIGH risk (e.g. 200/120 mmHg) returns immediately without triggering HealthAlertScreen or sending an alert.',
      );
    },
  );

  _auditTest(
    id: 'B16',
    category: catAppBackend,
    severity: 'MINOR',
    title: 'Daily logging reminder copy adapts to single-condition users',
    check: () {
      final src = _readText('lib/services/notification_service.dart');
      final isConditionAware = src.contains('noti_cond_htn') &&
          src.contains('noti_cond_dm') &&
          src.contains('blood pressure reading today') &&
          src.contains('blood sugar reading today');
      expect(
        isConditionAware,
        isTrue,
        reason:
        'Daily Health Check-in must adapt copy for HTN-only, DM-only, and comorbid patients.',
      );
    },
  );

  _auditTest(
    id: 'B17',
    category: catAppBackend,
    severity: 'MINOR',
    title: 'Education art_3 matches Option B in both EN and BM',
    check: () {
      final en = EducationService.getArticlesForUser(['Hypertension', 'Diabetes'])
          .firstWhere((a) => a.id == 'art_3')
          .fullContent;
      expect(en.contains('HIGH risk'), isFalse, reason: 'English art_3 still claims HIGH escalation');
      final eduUi = _readText('lib/screens/educational_hub_screen.dart');
      expect(
        eduUi.contains('sebagai risiko TINGGI'),
        isFalse,
        reason: 'Malay art_3 still claims HIGH escalation',
      );
    },
  );

  _auditTest(
    id: 'B18',
    category: catAppBackend,
    severity: 'MINOR',
    title: 'UserModel computes Age & BMI accurately and handles legacy emergency contact',
    check: () {
      final bmi = UserModel.computeBmi(65, 165);
      expect(bmi, 23.9);
      final u = UserModel.fromMap({
        'userName': 'Ali',
        'userEmail': 'ali@example.com',
        'emergencyContact': '0123456789',
        'userConditions': ['Hypertension'],
      }, 'uid1');
      expect(u.isHypertensionActive, isTrue);
      expect(u.isDiabetesActive, isFalse);
      expect(u.primaryEmergencyPhone, '0123456789');
      expect(AppStrings.get('login', 'en'), 'Login');
      expect(AppStrings.get('login', 'ms'), 'Log Masuk');
    },
  );

  // =========================================================================
  // 2. BACKEND & PARITY (CLINICIAN WEB PORTAL)
  // =========================================================================
  const catWebBackend = 'WEB BACKEND & PARITY';

  _auditTest(
    id: 'W01',
    category: catWebBackend,
    severity: 'MAJOR',
    title: 'Web Portal JS passes Node syntax check (node --check)',
    check: () {
      final res = Process.runSync('node', ['--check', 'lib/clinician_portal/app.js']);
      expect(
        res.exitCode,
        0,
        reason: 'node --check failed (exit ${res.exitCode}): ${res.stderr}',
      );
    },
  );

  _auditTest(
    id: 'W02',
    category: catWebBackend,
    severity: 'CRITICAL',
    title: 'Web Portal evaluateClinicalRisk matches Dart 3x3 matrix & 8.0 post-meal',
    check: () {
      final jsSrc = _readText('lib/clinician_portal/app.js');
      final fnCode = _extractJsFunction(jsSrc, 'evaluateClinicalRisk');
      expect(fnCode.isNotEmpty, isTrue, reason: 'Could not extract evaluateClinicalRisk');

      final harness = '''
$fnCode
const tests = [
  { name: "120/80 Normal LOW", r: { systolic: 120, diastolic: 80 }, htn: true, dm: false, exp: "LOW" },
  { name: "Post-meal 8.0 LOW (<8.5)", r: { glucoseValue: 8.0, glucoseType: "Post-meal (2h)" }, htn: false, dm: true, exp: "LOW" },
  { name: "Row1 L+L", r: { systolic: 118, diastolic: 76, glucoseValue: 5.8, glucoseType: "Before meal" }, htn: true, dm: true, exp: "LOW" },
  { name: "Row2 L+M", r: { systolic: 118, diastolic: 76, glucoseValue: 8.2, glucoseType: "Before meal" }, htn: true, dm: true, exp: "MODERATE" },
  { name: "Row3 L+H", r: { systolic: 118, diastolic: 76, glucoseValue: 10.5, glucoseType: "Before meal" }, htn: true, dm: true, exp: "HIGH" },
  { name: "Row4 M+L", r: { systolic: 134, diastolic: 86, glucoseValue: 5.8, glucoseType: "Before meal" }, htn: true, dm: true, exp: "MODERATE" },
  { name: "Row5 M+M Both flagged", r: { systolic: 134, diastolic: 86, glucoseValue: 8.2, glucoseType: "Before meal" }, htn: true, dm: true, exp: "MODERATE", flag: true },
  { name: "Row6 M+H", r: { systolic: 134, diastolic: 86, glucoseValue: 10.5, glucoseType: "Before meal" }, htn: true, dm: true, exp: "HIGH" },
  { name: "Row7 H+L", r: { systolic: 150, diastolic: 95, glucoseValue: 5.8, glucoseType: "Before meal" }, htn: true, dm: true, exp: "HIGH" },
  { name: "Row8 H+M", r: { systolic: 150, diastolic: 95, glucoseValue: 8.2, glucoseType: "Before meal" }, htn: true, dm: true, exp: "HIGH" },
  { name: "Row9 H+H Both flagged", r: { systolic: 150, diastolic: 95, glucoseValue: 10.5, glucoseType: "Before meal" }, htn: true, dm: true, exp: "HIGH", flag: true },
];
const failures = [];
for (const t of tests) {
  const out = evaluateClinicalRisk(t.r, t.htn, t.dm);
  if (out.combinedRisk !== t.exp) failures.push(t.name + ": got " + out.combinedRisk + ", expected " + t.exp);
  if (t.flag && !out.clinicalSummary.includes("Both flagged")) failures.push(t.name + ": missing Both flagged in summary");
}
console.log(JSON.stringify(failures));
''';
      final res = Process.runSync('node', ['-e', harness]);
      expect(res.exitCode, 0, reason: 'Node execution failed: ${res.stderr}');
      final failures = List<String>.from(jsonDecode(res.stdout.toString().trim()) as List);
      expect(failures, isEmpty, reason: failures.join('; '));
    },
  );

  _auditTest(
    id: 'W03',
    category: catWebBackend,
    severity: 'MAJOR',
    title: 'Every static el("...") DOM ID in app.js exists in index.html',
    check: () {
      final js = _readText('lib/clinician_portal/app.js');
      final html = _readText('lib/clinician_portal/index.html');
      final idsInJs = RegExp(r'\bel\("([^"]+)"\)')
          .allMatches(js)
          .map((m) => m.group(1)!)
          .where((id) => !id.contains(r'$'))
          .toSet();
      final missing = idsInJs.where((id) => !html.contains('id="$id"')).toList()..sort();
      expect(
        missing,
        isEmpty,
        reason: 'Missing DOM IDs referenced in app.js: ${missing.join(", ")}',
      );
    },
  );

  _auditTest(
    id: 'W04',
    category: catWebBackend,
    severity: 'MAJOR',
    title: 'Firebase Hosting config public directory resolves correctly',
    check: () {
      final portalFb = jsonDecode(_readText('lib/clinician_portal/firebase.json')) as Map<String, dynamic>;
      final rootFb = jsonDecode(_readText('firebase.json')) as Map<String, dynamic>;
      final pub = portalFb['hosting']?['public']?.toString() ?? '';
      final issues = <String>[];
      if (!rootFb.containsKey('hosting')) {
        issues.add('Root firebase.json has NO hosting block');
      }
      if (pub == 'clinician_portal' && !Directory('lib/clinician_portal/clinician_portal').existsSync()) {
        issues.add(
          'lib/clinician_portal/firebase.json sets "public": "clinician_portal" but lib/clinician_portal/clinician_portal/ does not exist',
        );
      }
      expect(issues, isEmpty, reason: issues.join('; '));
    },
  );

  _auditTest(
    id: 'W05',
    category: catWebBackend,
    severity: 'MAJOR',
    title: 'Icon files referenced by clinician_portal/index.html exist locally',
    check: () {
      final missing = <String>[];
      for (final p in [
        'lib/clinician_portal/assets/icon/app_icon.png',
        'lib/clinician_portal/assets/icon/app_icon_dark.png',
      ]) {
        if (!File(p).existsSync()) missing.add(p);
      }
      expect(
        missing,
        isEmpty,
        reason: 'Missing hosted web icon(s): ${missing.join(", ")}',
      );
    },
  );

  _auditTest(
    id: 'W06',
    category: catWebBackend,
    severity: 'MODERATE',
    title: 'Web Portal audit_logs errors are logged (not silently swallowed)',
    check: () {
      final js = _readText('lib/clinician_portal/app.js');
      final start = js.indexOf('async function writeAuditLog(');
      final end = js.indexOf('function parseDate(');
      final block = (start != -1 && end != -1) ? js.substring(start, end) : '';
      final swallows = RegExp(r'catch\s*\([^)]*\)\s*\{\s*(//[^\n]*\n\s*)?\}').hasMatch(block);
      expect(
        swallows,
        isFalse,
        reason: 'writeAuditLog swallows failures silently — PDPA audit trail loss goes unnoticed.',
      );
    },
  );

  // =========================================================================
  // 3. SECURITY AUDIT (MOBILE APP & FIREBASE)
  // =========================================================================
  const catSecApp = 'SECURITY (APP & FIREBASE)';

  _auditTest(
    id: 'S01',
    category: catSecApp,
    severity: 'CRITICAL',
    title: '.env secret file is NOT bundled inside compiled Flutter APK assets',
    check: () {
      final pub = _readText('pubspec.yaml');
      final bundlesEnv = RegExp(r'^\s*-\s*\.env\s*$', multiLine: true).hasMatch(pub);
      expect(
        bundlesEnv,
        isFalse,
        reason:
        'pubspec.yaml bundles .env inside the APK — GROQ_API_KEY can be extracted by unzipping the APK. Move Groq calls behind a backend/Cloud Function proxy.',
      );
    },
  );

  _auditTest(
    id: 'S02',
    category: catSecApp,
    severity: 'CRITICAL',
    title: 'firestore.rules contains NO public allow read, write: if true rules',
    check: () {
      final rules = _readText('firestore.rules');
      final openRule = RegExp(r'allow\s+[^;]*:\s*if\s+true\s*;').hasMatch(rules);
      expect(
        openRule,
        isFalse,
        reason:
        'firestore.rules exposes an unauthenticated open collection (match /_connection_test allow read, write: if true).',
      );
    },
  );

  _auditTest(
    id: 'S03',
    category: catSecApp,
    severity: 'CRITICAL',
    title: 'firestore.rules covers doctors, doctor_alerts, admins, and audit_logs',
    check: () {
      final rules = _readText('firestore.rules');
      final missing = <String>[];
      for (final col in ['doctors', 'doctor_alerts', 'admins', 'audit_logs']) {
        if (!rules.contains('/$col/')) missing.add(col);
      }
      expect(
        missing,
        isEmpty,
        reason:
        'Root firestore.rules is missing rules for: ${missing.join(", ")}. Under default-deny, Doctor Linking, High-Risk Alerts, Super Admin, and Audit Logs will fail with permission-denied.',
      );
    },
  );

  _auditTest(
    id: 'S04',
    category: catSecApp,
    severity: 'MAJOR',
    title: 'firestore.rules enforces schema validation, size limits & immutability',
    check: () {
      final rules = _readText('firestore.rules');
      final issues = <String>[];
      if (!rules.contains('request.resource.data')) issues.add('no request.resource.data validation');
      if (!rules.contains('.size()')) issues.add('no string/list size limits (DoS/1MB risk)');
      if (!rules.contains('.diff(')) issues.add('no immutable-field diff() checks');
      expect(
        issues,
        isEmpty,
        reason: 'users/{userId}/{document=**} allows arbitrary writes: ${issues.join(", ")}.',
      );
    },
  );

  _auditTest(
    id: 'S05',
    category: catSecApp,
    severity: 'MAJOR',
    title: 'Android release build does NOT sign with debug keystore',
    check: () {
      final gradle = _readText('android/app/build.gradle.kts');
      final debugSigned = RegExp(
        r'release\s*\{[\s\S]*signingConfigs\.getByName\("debug"\)',
      ).hasMatch(gradle);
      expect(
        debugSigned,
        isFalse,
        reason: 'android/app/build.gradle.kts signs release builds with debug keys.',
      );
    },
  );

  _auditTest(
    id: 'S06',
    category: catSecApp,
    severity: 'MODERATE',
    title: 'Android release build enables code shrinking / obfuscation',
    check: () {
      final gradle = _readText('android/app/build.gradle.kts');
      expect(
        gradle.contains('isMinifyEnabled = true'),
        isTrue,
        reason: 'Release build does not enable R8/ProGuard (isMinifyEnabled = true).',
      );
    },
  );

  _auditTest(
    id: 'S07',
    category: catSecApp,
    severity: 'CRITICAL',
    title: 'No hardcoded Groq/OpenAI secret keys inside lib/ source files',
    check: () {
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') && !f.path.endsWith('.js')) continue;
        final txt = f.readAsStringSync();
        if (RegExp(r'\bgsk_[A-Za-z0-9]{20,}\b').hasMatch(txt) ||
            RegExp(r'\bsk-[A-Za-z0-9]{20,}\b').hasMatch(txt)) {
          hits.add(f.path);
        }
      }
      expect(hits, isEmpty, reason: 'Hardcoded secret key found in: ${hits.join(", ")}');
    },
  );

  _auditTest(
    id: 'S08',
    category: catSecApp,
    severity: 'MINOR',
    title: 'Auth password length policy enforced (App >=8, Web >=10)',
    check: () {
      final regDart = _readText('lib/screens/register_screen.dart');
      final appJs = _readText('lib/clinician_portal/app.js');
      expect(regDart.contains('password.length < 8'), isTrue);
      expect(appJs.contains('password.length < 10'), isTrue);
    },
  );

  _auditTest(
    id: 'S09',
    category: catSecApp,
    severity: 'MINOR',
    title: 'AndroidManifest.xml disables cleartext HTTP and keeps receivers non-exported',
    check: () {
      final xml = _readText('android/app/src/main/AndroidManifest.xml');
      expect(xml.contains('usesCleartextTraffic="true"'), isFalse);
      expect(
        RegExp(r'<receiver[^>]*android:exported="true"').hasMatch(xml),
        isFalse,
        reason: 'Unexpected exported <receiver> found in AndroidManifest.xml',
      );
    },
  );

  // =========================================================================
  // 4. SECURITY AUDIT (CLINICIAN WEB PORTAL)
  // =========================================================================
  const catSecWeb = 'SECURITY (WEB PORTAL)';

  _auditTest(
    id: 'SW01',
    category: catSecWeb,
    severity: 'CRITICAL',
    title: 'Web Portal innerHTML escapes/coerces ALL patient vital fields (Stored XSS check)',
    check: () {
      final js = _readText('lib/clinician_portal/app.js');
      final unescapedHits = <String>[];
      final patterns = [
        r'\$\{r\.systolic\}',
        r'\$\{r\.diastolic\}',
        r'\$\{r\.glucoseValue\}',
        r'\$\{a\.systolic\}',
        r'\$\{a\.diastolic\}',
        r'\$\{a\.glucoseValue\}',
      ];
      for (final p in patterns) {
        if (RegExp(p).hasMatch(js)) {
          unescapedHits.add(p.replaceAll(r'\', ''));
        }
      }
      expect(
        unescapedHits,
        isEmpty,
        reason:
        'Unescaped interpolation inside innerHTML template literals: ${unescapedHits.join(", ")}. Combined with unvalidated Firestore writes, a malicious user can inject HTML/JS (Stored XSS) into the doctor view.',
      );
    },
  );

  _auditTest(
    id: 'SW02',
    category: catSecWeb,
    severity: 'MAJOR',
    title: 'External CDN <script> tags in index.html use Subresource Integrity (SRI)',
    check: () {
      final html = _readText('lib/clinician_portal/index.html');
      final scripts = RegExp(r'<script\b[^>]*src="https://[^"]+"[^>]*>', multiLine: true)
          .allMatches(html)
          .map((m) => m.group(0)!)
          .toList();
      final missingSri = scripts.where((s) => !s.contains('integrity=')).toList();
      expect(
        missingSri,
        isEmpty,
        reason: '${missingSri.length}/${scripts.length} external CDN <script> tags lack integrity="sha384-..." SRI hashes.',
      );
    },
  );

  _auditTest(
    id: 'SW03',
    category: catSecWeb,
    severity: 'MODERATE',
    title: 'Web Portal does not rely on production Tailwind Play CDN or unsafe-inline styles',
    check: () {
      final html = _readText('lib/clinician_portal/index.html');
      final fb = _readText('lib/clinician_portal/firebase.json');
      final issues = <String>[];
      if (html.contains('cdn.tailwindcss.com')) {
        issues.add('Uses cdn.tailwindcss.com Play CDN (not for production)');
      }
      if (fb.contains("'unsafe-inline'")) {
        issues.add("CSP style-src includes 'unsafe-inline'");
      }
      expect(issues, isEmpty, reason: issues.join('; '));
    },
  );

  _auditTest(
    id: 'SW04',
    category: catSecWeb,
    severity: 'MINOR',
    title: 'Web Portal enforces HSTS, X-Frame-Options, nosniff, Referrer & Permissions policies',
    check: () {
      final fb = _readText('lib/clinician_portal/firebase.json');
      for (final h in [
        'Content-Security-Policy',
        'X-Frame-Options',
        'X-Content-Type-Options',
        'Referrer-Policy',
        'Permissions-Policy',
        'Strict-Transport-Security',
      ]) {
        expect(fb.contains(h), isTrue, reason: 'Missing header: $h');
      }
    },
  );

  _auditTest(
    id: 'SW05',
    category: catSecWeb,
    severity: 'MINOR',
    title: 'Web Portal has server allow-list admin check, idle auto-logout & DOM wipe',
    check: () {
      final js = _readText('lib/clinician_portal/app.js');
      expect(js.contains('doc(db, "admins", uid)'), isTrue);
      expect(js.contains('IDLE_LIMIT_MS = 15 * 60 * 1000'), isTrue);
      expect(js.contains('wipeSensitiveDom()'), isTrue);
      expect(js.contains('passkey'), isFalse, reason: 'Hardcoded passkey reference found');
    },
  );

  _auditTest(
    id: 'SW06',
    category: catSecWeb,
    severity: 'MINOR',
    title: 'Web Portal firebase.json CSP omits unsafe-eval and blocks frame-ancestors',
    check: () {
      final fb = _readText('lib/clinician_portal/firebase.json');
      expect(fb.contains("'unsafe-eval'"), isFalse);
      expect(fb.contains("frame-ancestors 'none'"), isTrue);
    },
  );

  // =========================================================================
  // 5. FRONTEND, DESIGN SYSTEM & HYGIENE (APP & WEB)
  // =========================================================================
  const catFrontend = 'FRONTEND & HYGIENE';

  _auditTest(
    id: 'F01',
    category: catFrontend,
    severity: 'MODERATE',
    title: 'No stale Blue/Teal dark-mode hex colors left in Flutter screens/widgets',
    check: () {
      const staleHex = [
        '0xFF0A1220',
        '0xFF09131F',
        '0xFF131F33',
        '0xFF1F3352',
        '0xFF38BDF8',
        '0xFF0F766E',
        '0xFFBE185D',
        '0xFFFCE7F3',
        '0xFF42182A',
        '0xFF1E2E42',
        '0xFF1A2A42',
        '0xFF3E7AD4',
        '0xFF2094A2',
        '0xFFF4F7FC',
        '0xFF1E3A5F',
        '0xFF2A0A10',
      ];
      final findings = <String>[];
      final files = [
        ..._dartFilesIn('lib/screens'),
        ..._dartFilesIn('lib/widgets'),
      ];
      for (final f in files) {
        final txt = f.readAsStringSync().toUpperCase();
        final matched = staleHex.where((h) => txt.contains(h.toUpperCase())).toList();
        if (matched.isNotEmpty) {
          findings.add('${f.path}: ${matched.join(", ")}');
        }
      }
      expect(findings, isEmpty, reason: findings.join(' || '));
    },
  );

  _auditTest(
    id: 'F02',
    category: catFrontend,
    severity: 'MODERATE',
    title: 'No raw non-adaptive UIHelpers.clinicalNavy used as text/icon color',
    check: () {
      final findings = <String>[];
      for (final f in _dartFilesIn('lib/screens')) {
        final lines = f.readAsLinesSync();
        int bad = 0;
        for (final line in lines) {
          if (line.contains('color: UIHelpers.clinicalNavy') &&
              !line.contains('backgroundColor:')) {
            bad++;
          }
        }
        if (bad > 0) findings.add('${f.path} ($bad)');
      }
      expect(
        findings,
        isEmpty,
        reason: 'Non-adaptive clinicalNavy text/icon found (poor dark-mode contrast): ${findings.join(", ")}',
      );
    },
  );

  _auditTest(
    id: 'F03',
    category: catFrontend,
    severity: 'MINOR',
    title: 'Flutter logo asset files exist (app_icon.png & app_icon_dark.png)',
    check: () {
      final missing = <String>[];
      for (final p in ['assets/icon/app_icon.png', 'assets/icon/app_icon_dark.png']) {
        if (!File(p).existsSync()) missing.add(p);
      }
      expect(missing, isEmpty, reason: 'Missing asset(s): ${missing.join(", ")}');
    },
  );

  _auditTest(
    id: 'F04',
    category: catFrontend,
    severity: 'MINOR',
    title: 'web/index.html & web/manifest.json branded as SugarBeat (not template)',
    check: () {
      final idx = _readText('web/index.html');
      final man = _readText('web/manifest.json');
      final issues = <String>[];
      if (idx.contains('chronic_care_app')) issues.add('web/index.html uses chronic_care_app');
      if (idx.contains('A new Flutter project')) issues.add('web/index.html has default description');
      if (man.contains('chronic_care_app')) issues.add('web/manifest.json uses chronic_care_app');
      if (man.contains('#0175C2')) issues.add('web/manifest.json uses default Flutter #0175C2');
      expect(issues, isEmpty, reason: issues.join('; '));
    },
  );

  _auditTest(
    id: 'F05',
    category: catFrontend,
    severity: 'MINOR',
    title: 'DoctorLinkScreen does not show "MMC VERIFIED" (portal removed MMC)',
    check: () {
      final src = _readText('lib/screens/doctor_link_screen.dart');
      expect(
        src.contains('MMC VERIFIED'),
        isFalse,
        reason: 'doctor_link_screen.dart displays "MMC VERIFIED" badge even though doctor registration no longer collects MMC numbers.',
      );
    },
  );

  _auditTest(
    id: 'F06',
    category: catFrontend,
    severity: 'MODERATE',
    title: 'test/widget_test.dart contains active UI/widget tests',
    check: () {
      final src = _readText('test/widget_test.dart');
      final activeLines = src
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('//'))
          .length;
      expect(
        activeLines,
        greaterThan(0),
        reason: 'test/widget_test.dart is 100% commented out — zero Flutter widget tests exist.',
      );
    },
  );

  _auditTest(
    id: 'F07',
    category: catFrontend,
    severity: 'MINOR',
    title: 'No leftover print() debug statements inside lib/',
    check: () {
      final hits = <String>[];
      for (final f in _dartFilesIn('lib')) {
        final count = RegExp(r'\bprint\s*\(').allMatches(f.readAsStringSync()).length;
        if (count > 0) hits.add('${f.path} ($count)');
      }
      expect(hits, isEmpty, reason: 'print() calls found: ${hits.join(", ")}');
    },
  );

  _auditTest(
    id: 'F08',
    category: catFrontend,
    severity: 'MINOR',
    title: 'Web Portal auth showcase has clean copy (no leading space / no buzzwords)',
    check: () {
      final html = _readText('lib/clinician_portal/index.html');
      final issues = <String>[];
      final h2Match = RegExp(
        r'<h2[^>]*>(.*?)</h2>',
        dotAll: true,
      ).firstMatch(html);
      if (h2Match != null) {
        final rawText = h2Match.group(1)!.replaceAll(RegExp(r'\s*\n\s*'), '');
        if (rawText.startsWith(' ') || rawText.contains('  ')) {
          issues.add('Extra leading/double space inside <h2>: "$rawText"');
        }
      }
      for (final buzz in ['Read-Only Consent', 'MOH CPG 2018 &amp; 2020', 'PDPA Audit Logs']) {
        if (html.contains(buzz)) issues.add('Found buzzword: $buzz');
      }
      expect(issues, isEmpty, reason: issues.join('; '));
    },
  );

  _auditTest(
    id: 'F09',
    category: catFrontend,
    severity: 'MINOR',
    title: 'Dashboard & Bottom Nav UI invariants intact',
    check: () {
      final dash = _readText('lib/screens/dashboard_screen.dart');
      final nav = _readText('lib/screens/main_layout.dart');
      expect(dash.contains('_buildSideBpCard'), isTrue);
      expect(dash.contains('_buildSideGlucoseCard'), isTrue);
      expect(dash.contains("stagePill = null"), isTrue);
      expect(dash.contains("targetPill = null"), isTrue);
      expect(nav.contains('_CapsulePillIcon'), isTrue);
      expect(nav.contains('LogHealthDataScreen'), isTrue);
    },
  );

  _auditTest(
    id: 'F10',
    category: catFrontend,
    severity: 'MINOR',
    title: 'README.md documents SugarBeat (not default Flutter boilerplate)',
    check: () {
      final readme = _readText('README.md');
      expect(
        readme.contains('A new Flutter project.'),
        isFalse,
        reason: 'README.md is still the default Flutter boilerplate template.',
      );
    },
  );

  _auditTest(
    id: 'F11',
    category: catFrontend,
    severity: 'MINOR',
    title: 'AppStrings EN and BM have 100% matching translation keys',
    check: () {
      final src = _readText('lib/utils/app_strings.dart');
      final enSplit = src.split("'en': {");
      expect(enSplit.length, 2, reason: "Could not locate 'en' map body");
      final split = enSplit[1].split("'ms': {");
      expect(split.length, 2, reason: "Could not split 'en' and 'ms' maps");
      final enKeys = RegExp(r"^\s*'([a-z0-9_]+)':", multiLine: true)
          .allMatches(split[0])
          .map((m) => m.group(1)!)
          .toSet();
      final msKeys = RegExp(r"^\s*'([a-z0-9_]+)':", multiLine: true)
          .allMatches(split[1])
          .map((m) => m.group(1)!)
          .toSet();
      final missingInMs = enKeys.difference(msKeys).toList()..sort();
      final missingInEn = msKeys.difference(enKeys).toList()..sort();
      expect(
        missingInMs.isEmpty && missingInEn.isEmpty,
        isTrue,
        reason: 'Missing in BM: $missingInMs | Missing in EN: $missingInEn',
      );
    },
  );

  _auditTest(
    id: 'F12',
    category: catFrontend,
    severity: 'MINOR',
    title: 'Web Portal CSS uses new 6-color palette variables',
    check: () {
      final css = _readText('lib/clinician_portal/styles.css').toLowerCase();
      for (final hex in ['#17105c', '#e83b83', '#e7474f', '#f3f4f8', '#7620b5', '#ffffff']) {
        expect(css.contains(hex), isTrue, reason: 'Missing palette hex $hex in styles.css');
      }
    },
  );

  _auditTest(
    id: 'F13',
    category: catFrontend,
    severity: 'MINOR',
    title: 'No deprecated Flutter withOpacity() calls remaining in lib/screens',
    check: () {
      final hits = <String>[];
      for (final f in _dartFilesIn('lib/screens')) {
        final count = RegExp(r'\.withOpacity\(').allMatches(f.readAsStringSync()).length;
        if (count > 0) hits.add('${f.path} ($count)');
      }
      expect(
        hits,
        isEmpty,
        reason: 'Deprecated .withOpacity() calls (use .withValues(alpha: ...) on Flutter 3.27+): ${hits.join(", ")}',
      );
    },
  );

  _auditTest(
    id: 'F14',
    category: catFrontend,
    severity: 'MINOR',
    title: 'AGENTS.md status matches actual codebase (app.js already migrated)',
    check: () {
      final agents = _readText('AGENTS.md');
      expect(
        agents.contains('**Step 11:** Update `lib/clinician_portal/app.js`'),
        isFalse,
        reason: 'AGENTS.md still lists Step 11 (app.js) as remaining even though app.js is already migrated.',
      );
    },
  );
}