enum RiskLevel { low, moderate, high, unknown }

class ClinicalAssessment {
  final RiskLevel bpRisk;
  final RiskLevel glucoseRisk;
  final RiskLevel combinedRisk;
  final String bpDiagnosis;
  final String glucoseDiagnosis;
  final String clinicalSummary;

  ClinicalAssessment({
    required this.bpRisk,
    required this.glucoseRisk,
    required this.combinedRisk,
    required this.bpDiagnosis,
    required this.glucoseDiagnosis,
    required this.clinicalSummary,
  });
}

class ClinicalRiskEngine {
  /// Evaluates readings based on:
  /// - MOH Malaysia CPG: Management of Hypertension (5th Edition, 2018) - Table 1-A
  ///   * Optimal: < 120 and < 80 -> LOW
  ///   * Normal: 120-129 and/or 80-84 -> LOW
  ///   * At Risk (Prehypertension): 130-139 and/or 85-89 -> MODERATE
  ///   * Stage 1 (Mild): 140-159 and/or 90-99 -> HIGH
  ///   * Stage 2 (Moderate): 160-179 and/or 100-109 -> HIGH
  ///   * Stage 3 (Severe): >= 180 and/or >= 110 -> HIGH
  /// - MOH Malaysia CPG: Management of Type 2 Diabetes Mellitus (6th Edition, 2020)
  ///
  /// Only evaluates parameters enabled by [evaluateBp] and [evaluateGlucose]
  /// according to the patient's active condition(s).
  static ClinicalAssessment evaluate({
    int? systolic,
    int? diastolic,
    double? glucose,
    String? glucoseType, // 'Before meal', 'Post-meal (2h)' (plus legacy support)
    bool evaluateBp = true,
    bool evaluateGlucose = true,
  }) {
    RiskLevel bpRisk = RiskLevel.unknown;
    String bpDiagnosis =
    evaluateBp ? "No BP logged" : "Not monitored (Diabetes-only profile)";

    RiskLevel glucoseRisk = RiskLevel.unknown;
    String glucoseDiagnosis = evaluateGlucose
        ? "No Glucose logged"
        : "Not monitored (Hypertension-only profile)";

    // 1. Blood Pressure Staging (Malaysian CPG 2018 Table 1-A)
    // Evaluated highest-severity first so the higher category always applies.
    if (evaluateBp && systolic != null && diastolic != null) {
      if (systolic >= 180 || diastolic >= 110) {
        bpRisk = RiskLevel.high;
        bpDiagnosis = "Hypertension Stage 3 (Severe)";
      } else if (systolic >= 160 || diastolic >= 100) {
        bpRisk = RiskLevel.high;
        bpDiagnosis = "Hypertension Stage 2 (Moderate)";
      } else if (systolic >= 140 || diastolic >= 90) {
        bpRisk = RiskLevel.high;
        if (systolic >= 140 && diastolic < 90) {
          bpDiagnosis = "Hypertension Stage 1 (Isolated Systolic)";
        } else {
          bpDiagnosis = "Hypertension Stage 1 (Mild)";
        }
      } else if (systolic >= 130 || diastolic >= 85) {
        bpRisk = RiskLevel.moderate;
        bpDiagnosis = "At Risk / Prehypertension";
      } else if (systolic >= 120 || diastolic >= 80) {
        bpRisk = RiskLevel.low;
        bpDiagnosis = "Normal BP";
      } else {
        bpRisk = RiskLevel.low;
        bpDiagnosis = "Optimal BP";
      }
    }

    // 2. Blood Glucose Staging (Malaysian CPG 2020)
    if (evaluateGlucose && glucose != null) {
      final type = (glucoseType ?? 'Before meal').trim();

      if (glucose < 3.9) {
        glucoseRisk = RiskLevel.high;
        glucoseDiagnosis = "Hypoglycemia Alert (< 3.9 mmol/L)";
      } else if (type == 'Before meal') {
        // MOH CPG Pre-prandial SMBG target: 4.4 - 7.0 mmol/L
        if (glucose >= 10.0) {
          glucoseRisk = RiskLevel.high;
          glucoseDiagnosis = "High Before-meal Glucose";
        } else if (glucose > 7.0) {
          glucoseRisk = RiskLevel.moderate;
          glucoseDiagnosis = "Elevated Before-meal Glucose";
        } else {
          glucoseRisk = RiskLevel.low;
          glucoseDiagnosis = "Normal Before-meal Glucose";
        }
      } else if (type == 'Fasting') {
        // Backward compatibility for historical Fasting entries
        if (glucose >= 7.0) {
          glucoseRisk = RiskLevel.high;
          glucoseDiagnosis = "High Fasting Blood Sugar (Diabetic range)";
        } else if (glucose >= 5.6) {
          glucoseRisk = RiskLevel.moderate;
          glucoseDiagnosis = "Impaired Fasting Glucose (Pre-diabetic)";
        } else {
          glucoseRisk = RiskLevel.low;
          glucoseDiagnosis = "Normal Fasting Glucose";
        }
      } else {
        // 'Post-meal (2h)' (and legacy 'After meal' / 'Post-meal 2h' / 'Random')
        if (glucose >= 11.1) {
          glucoseRisk = RiskLevel.high;
          glucoseDiagnosis = "High Post-meal (2h) Glucose";
        } else if (glucose >= 8.5) {
          glucoseRisk = RiskLevel.moderate;
          glucoseDiagnosis = "Elevated Post-meal (2h) Glucose";
        } else {
          glucoseRisk = RiskLevel.low;
          glucoseDiagnosis = "Normal Post-meal (2h) Glucose";
        }
      }
    }

    // 3. Combined Alert Priority Logic (3x3 Matrix — Option B)
    RiskLevel combinedRisk = RiskLevel.unknown;
    String summary = "No active readings to evaluate.";

    if (bpRisk == RiskLevel.high && glucoseRisk == RiskLevel.high) {
      combinedRisk = RiskLevel.high;
      summary =
          "High risk (Both flagged): Both BP and blood glucose are in the high-risk range.";
    } else if (bpRisk == RiskLevel.high || glucoseRisk == RiskLevel.high) {
      combinedRisk = RiskLevel.high;
      summary = "High risk detected in one vital parameter.";
    } else if (bpRisk == RiskLevel.moderate &&
        glucoseRisk == RiskLevel.moderate) {
      combinedRisk = RiskLevel.moderate;
      summary =
          "Moderate risk (Both flagged): Both BP and blood glucose are moderately elevated above target range.";
    } else if (bpRisk == RiskLevel.moderate ||
        glucoseRisk == RiskLevel.moderate) {
      combinedRisk = RiskLevel.moderate;
      summary = "Moderate risk: One parameter is above target range.";
    } else if (bpRisk == RiskLevel.low && glucoseRisk == RiskLevel.low) {
      combinedRisk = RiskLevel.low;
      summary = "All recorded parameters are within optimal/normal ranges.";
    } else if (bpRisk != RiskLevel.unknown ||
        glucoseRisk != RiskLevel.unknown) {
      combinedRisk = bpRisk != RiskLevel.unknown ? bpRisk : glucoseRisk;
      summary = !evaluateBp || !evaluateGlucose
          ? "Risk assessed for your active diagnosed condition."
          : "Partial assessment based on single recorded metric.";
    }

    return ClinicalAssessment(
      bpRisk: bpRisk,
      glucoseRisk: glucoseRisk,
      combinedRisk: combinedRisk,
      bpDiagnosis: bpDiagnosis,
      glucoseDiagnosis: glucoseDiagnosis,
      clinicalSummary: summary,
    );
  }
}