import 'package:flutter_test/flutter_test.dart';
import 'package:chronic_care_app/services/clinical_risk_engine.dart';

void main() {
  group('MOH CPG 2018 Blood Pressure Staging', () {
    test('Optimal BP (<120 and <80) -> LOW', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 115,
        diastolic: 75,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.low);
      expect(res.combinedRisk, RiskLevel.low);
      expect(res.bpDiagnosis, 'Optimal BP');
    });

    test('Normal BP (120/80) -> LOW (NOT Prehypertension)', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 120,
        diastolic: 80,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.low);
      expect(res.combinedRisk, RiskLevel.low);
      expect(res.bpDiagnosis, 'Normal BP');
    });

    test('Normal BP upper bound (128/82) -> LOW', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 128,
        diastolic: 82,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.low);
      expect(res.bpDiagnosis, 'Normal BP');
    });

    test('At Risk / Prehypertension (130/85) -> MODERATE', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 130,
        diastolic: 85,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.moderate);
      expect(res.combinedRisk, RiskLevel.moderate);
      expect(res.bpDiagnosis, 'At Risk / Prehypertension');
    });

    test('Stage 1 Hypertension (140/90) -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 140,
        diastolic: 90,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.high);
      expect(res.combinedRisk, RiskLevel.high);
      expect(res.bpDiagnosis, 'Hypertension Stage 1 (Mild)');
    });

    test('Isolated Systolic Hypertension (148/82) -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 148,
        diastolic: 82,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.high);
      expect(res.bpDiagnosis, 'Hypertension Stage 1 (Isolated Systolic)');
    });

    test('Stage 2 Hypertension (162/102) -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 162,
        diastolic: 102,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.high);
      expect(res.bpDiagnosis, 'Hypertension Stage 2 (Moderate)');
    });

    test('Stage 3 Hypertension (185/112) -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 185,
        diastolic: 112,
        evaluateBp: true,
        evaluateGlucose: false,
      );
      expect(res.bpRisk, RiskLevel.high);
      expect(res.bpDiagnosis, 'Hypertension Stage 3 (Severe)');
    });
  });

  group('MOH CPG 2020 Blood Glucose Staging', () {
    test('Hypoglycemia (<3.9 mmol/L) -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        glucose: 3.4,
        glucoseType: 'Before meal',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(res.glucoseRisk, RiskLevel.high);
      expect(res.combinedRisk, RiskLevel.high);
    });

    test('Before meal on-target (6.4 mmol/L) -> LOW', () {
      final res = ClinicalRiskEngine.evaluate(
        glucose: 6.4,
        glucoseType: 'Before meal',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(res.glucoseRisk, RiskLevel.low);
      expect(res.combinedRisk, RiskLevel.low);
    });

    test('Before meal elevated (8.2 mmol/L) -> MODERATE', () {
      final res = ClinicalRiskEngine.evaluate(
        glucose: 8.2,
        glucoseType: 'Before meal',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(res.glucoseRisk, RiskLevel.moderate);
    });

    test('Before meal high (10.5 mmol/L) -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        glucose: 10.5,
        glucoseType: 'Before meal',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(res.glucoseRisk, RiskLevel.high);
    });

    test('Post-meal (2h) normal (7.2 mmol/L) -> LOW', () {
      final res = ClinicalRiskEngine.evaluate(
        glucose: 7.2,
        glucoseType: 'Post-meal (2h)',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(res.glucoseRisk, RiskLevel.low);
    });

    test('Post-meal (2h) high (11.5 mmol/L) -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        glucose: 11.5,
        glucoseType: 'Post-meal (2h)',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(res.glucoseRisk, RiskLevel.high);
    });
  });

  group('Combined & Condition-Controlled Logic (3x3 Matrix — Option B)', () {
    test('Row 1: Low BP + Low Glucose -> LOW', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 118,
        diastolic: 76,
        glucose: 5.8,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.low);
      expect(res.glucoseRisk, RiskLevel.low);
      expect(res.combinedRisk, RiskLevel.low);
    });

    test('Row 2: Low BP + Moderate Glucose -> MODERATE', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 118,
        diastolic: 76,
        glucose: 8.2,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.low);
      expect(res.glucoseRisk, RiskLevel.moderate);
      expect(res.combinedRisk, RiskLevel.moderate);
    });

    test('Row 3: Low BP + High Glucose -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 118,
        diastolic: 76,
        glucose: 10.5,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.low);
      expect(res.glucoseRisk, RiskLevel.high);
      expect(res.combinedRisk, RiskLevel.high);
      expect(res.clinicalSummary, 'High risk detected in one vital parameter.');
    });

    test('Row 4: Moderate BP + Low Glucose -> MODERATE', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 134,
        diastolic: 86,
        glucose: 5.8,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.moderate);
      expect(res.glucoseRisk, RiskLevel.low);
      expect(res.combinedRisk, RiskLevel.moderate);
    });

    test('Row 5: Moderate BP + Moderate Glucose -> MODERATE (Both flagged)', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 134,
        diastolic: 86,
        glucose: 8.2,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.moderate);
      expect(res.glucoseRisk, RiskLevel.moderate);
      expect(res.combinedRisk, RiskLevel.moderate);
      expect(res.clinicalSummary, contains('Both flagged'));
    });

    test('Row 6: Moderate BP + High Glucose -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 134,
        diastolic: 86,
        glucose: 10.5,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.moderate);
      expect(res.glucoseRisk, RiskLevel.high);
      expect(res.combinedRisk, RiskLevel.high);
      expect(res.clinicalSummary, 'High risk detected in one vital parameter.');
    });

    test('Row 7: High BP + Low Glucose -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 150,
        diastolic: 95,
        glucose: 5.8,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.high);
      expect(res.glucoseRisk, RiskLevel.low);
      expect(res.combinedRisk, RiskLevel.high);
      expect(res.clinicalSummary, 'High risk detected in one vital parameter.');
    });

    test('Row 8: High BP + Moderate Glucose -> HIGH', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 150,
        diastolic: 95,
        glucose: 8.2,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.high);
      expect(res.glucoseRisk, RiskLevel.moderate);
      expect(res.combinedRisk, RiskLevel.high);
      expect(res.clinicalSummary, 'High risk detected in one vital parameter.');
    });

    test('Row 9: High BP + High Glucose -> HIGH (Both flagged)', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 150,
        diastolic: 95,
        glucose: 10.5,
        glucoseType: 'Before meal',
        evaluateBp: true,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.high);
      expect(res.glucoseRisk, RiskLevel.high);
      expect(res.combinedRisk, RiskLevel.high);
      expect(res.clinicalSummary, contains('Both flagged'));
    });

    test('Diabetes-only ignores high BP parameter', () {
      final res = ClinicalRiskEngine.evaluate(
        systolic: 170,
        diastolic: 105,
        glucose: 5.5,
        glucoseType: 'Before meal',
        evaluateBp: false,
        evaluateGlucose: true,
      );
      expect(res.bpRisk, RiskLevel.unknown);
      expect(res.glucoseRisk, RiskLevel.low);
      expect(res.combinedRisk, RiskLevel.low);
    });
  });
}