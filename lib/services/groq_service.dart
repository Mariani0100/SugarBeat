import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'clinical_risk_engine.dart';

class GroqService {
  static String get _apiKey =>
      dotenv.isInitialized ? (dotenv.env['GROQ_API_KEY'] ?? '') : '';

  static const String _endpoint =
      'https://api.groq.com/openai/v1/chat/completions';

  String _classifySubScenario({
    required ClinicalAssessment assessment,
    int? systolic,
    int? diastolic,
    double? glucose,
  }) {
    if (glucose != null && glucose < 3.9) return 'HYPOGLYCEMIA';
    if ((systolic != null && systolic >= 180) ||
        (diastolic != null && diastolic >= 110) ||
        (glucose != null && glucose >= 15.0)) {
      return 'CRISIS_SEVERE';
    }
    if (assessment.combinedRisk == RiskLevel.high &&
        assessment.bpRisk == RiskLevel.high &&
        assessment.glucoseRisk == RiskLevel.high) {
      return 'HIGH_BOTH_FLAGGED';
    }
    if (assessment.combinedRisk == RiskLevel.moderate &&
        assessment.bpRisk == RiskLevel.moderate &&
        assessment.glucoseRisk == RiskLevel.moderate) {
      return 'MODERATE_BOTH_FLAGGED';
    }
    if (assessment.combinedRisk == RiskLevel.high) return 'HIGH';
    if (assessment.combinedRisk == RiskLevel.moderate) return 'MODERATE';
    return 'LOW';
  }

  String _buildNumericAnalysisNote({
    required ClinicalAssessment assessment,
    int? systolic,
    int? diastolic,
    double? glucose,
    String? glucoseType,
    required bool isMalay,
  }) {
    final List<String> notes = [];

    if (systolic != null && diastolic != null) {
      if (systolic >= 140 || diastolic >= 90) {
        final sysDiff = systolic - 140;
        final diaDiff = diastolic - 90;
        if (isMalay) {
          notes.add(
              'TD $systolic/$diastolic mmHg (${assessment.bpDiagnosis})${sysDiff > 0 ? ", sistolik +$sysDiff mmHg melebihi had klinik 140" : ""}${diaDiff > 0 ? ", diastolik +$diaDiff mmHg melebihi had 90" : ""}.');
        } else {
          notes.add(
              'BP $systolic/$diastolic mmHg (${assessment.bpDiagnosis})${sysDiff > 0 ? ", systolic is +$sysDiff mmHg above the 140 clinic threshold" : ""}${diaDiff > 0 ? ", diastolic is +$diaDiff mmHg above 90" : ""}.');
        }
      } else if (systolic >= 130 || diastolic >= 85) {
        notes.add(isMalay
            ? 'TD $systolic/$diastolic mmHg berada dalam zon Pra-hipertensi (130–139 / 85–89 mmHg), sedikit di atas julat Normal (<130/85 mmHg).'
            : 'BP $systolic/$diastolic mmHg is in the Prehypertension zone (130–139 / 85–89 mmHg), slightly above Normal (<130/85 mmHg).');
      } else {
        notes.add(isMalay
            ? 'TD $systolic/$diastolic mmHg (${assessment.bpDiagnosis}) berada dalam julat sihat KKM (<130/85 mmHg).'
            : 'BP $systolic/$diastolic mmHg (${assessment.bpDiagnosis}) is safely within the MOH healthy range (<130/85 mmHg).');
      }
    }

    if (glucose != null) {
      final type = (glucoseType ?? 'Before meal').trim();
      final isBefore = type == 'Before meal' || type == 'Fasting';
      final targetLimit = isBefore ? 7.0 : 8.5;

      if (glucose < 3.9) {
        final deficit = (3.9 - glucose).toStringAsFixed(1);
        notes.add(isMalay
            ? 'Glukosa $glucose mmol/L ($type) adalah $deficit mmol/L di bawah paras selamat minimum 3.9 mmol/L (Hipoglisemia).'
            : 'Glucose $glucose mmol/L ($type) is $deficit mmol/L below the 3.9 mmol/L safety floor (Hypoglycemia).');
      } else if (glucose > targetLimit) {
        final excess = (glucose - targetLimit).toStringAsFixed(1);
        notes.add(isMalay
            ? 'Glukosa $glucose mmol/L ($type) melebihi sasaran KKM ($targetLimit mmol/L) sebanyak +$excess mmol/L.'
            : 'Glucose $glucose mmol/L ($type) is +$excess mmol/L above the MOH $type target ($targetLimit mmol/L).');
      } else {
        notes.add(isMalay
            ? 'Glukosa $glucose mmol/L ($type) menepati sasaran KKM (<= $targetLimit mmol/L).'
            : 'Glucose $glucose mmol/L ($type) is on-target per MOH guidelines (<= $targetLimit mmol/L).');
      }
    }

    return notes.join(' ');
  }

  Future<String> generateHealthInsight({
    required ClinicalAssessment assessment,
    int? systolic,
    int? diastolic,
    int? pulse,
    double? glucose,
    String? glucoseType,
    String? period,
    String? trendSummary,
    String? deltaSummary,
    String? patientContext,
    String languageCode = 'en',
  }) async {
    final scenario = _classifySubScenario(
      assessment: assessment,
      systolic: systolic,
      diastolic: diastolic,
      glucose: glucose,
    );

    if (_apiKey.isEmpty) {
      return _buildDetailedFallback(
        assessment: assessment,
        scenario: scenario,
        systolic: systolic,
        diastolic: diastolic,
        glucose: glucose,
        glucoseType: glucoseType,
        trendSummary: trendSummary,
        deltaSummary: deltaSummary,
        patientContext: patientContext,
        languageCode: languageCode,
      );
    }

    final languageInstruction = languageCode == 'ms'
        ? 'LANGUAGE REQUIREMENT: Write your ENTIRE response (including all 4 section headings and every bullet point) in natural, polite Bahasa Melayu suitable for Malaysian patients.'
        : 'LANGUAGE REQUIREMENT: Write your response in clear, warm, plain English tailored specifically to these exact values.';

    final headingsInstruction = languageCode == 'ms'
        ? '''1. MAKSUD BACAAN ANDA
2. PERBANDINGAN & TREND TERKINI
3. PELAN TINDAKAN KHUSUS MENGIKUT RISIKO
4. LANGKAH SETERUSNYA & PEMANTAUAN'''
        : '''1. WHAT YOUR NUMBERS MEAN
2. COMPARISON & RECENT TREND
3. RISK-TAILORED ACTION PLAN
4. NEXT CHECK & MEDICAL GUIDANCE''';

    String scenarioDirective;
    switch (scenario) {
      case 'HYPOGLYCEMIA':
        scenarioDirective =
        'URGENT SCENARIO: HYPOGLYCEMIA (< 3.9 mmol/L). Prioritize the 15-15 rule (15g fast sugar immediately, re-test in 15 minutes), symptoms to watch (cold sweat, trembling, confusion), and warning not to drive or skip meals. Do NOT give standard weight-loss/carb-cutting diet advice here.';
        break;
      case 'CRISIS_SEVERE':
        scenarioDirective =
        'URGENT SCENARIO: SEVERE/CRISIS ELEVATION (>= 180/110 mmHg or >= 15.0 mmol/L). Clearly list emergency red-flag symptoms (chest pain, shortness of breath, sudden severe headache, blurred vision, one-sided weakness, vomiting/fruity breath) requiring 999/Emergency immediately. Advise resting 15 min and re-checking if no red flags.';
        break;
      case 'HIGH_BOTH_FLAGGED':
        scenarioDirective =
        'HIGH RISK (BOTH FLAGGED): Both BP and blood glucose are in the high-risk range simultaneously. Clearly highlight that BOTH parameters require attention, quantify how far each exceeds MOH targets, give 3 concrete Malaysian steps addressing both sodium/BP and glucose spikes, and advise resting 5–10 min to re-check and contacting their clinic promptly.';
        break;
      case 'MODERATE_BOTH_FLAGGED':
        scenarioDirective =
        'MODERATE RISK (BOTH FLAGGED): Both BP and blood glucose are moderately elevated above target range simultaneously. Explain that this is an early-warning Moderate risk (NOT an urgent crisis/escalation), give 3 concrete Malaysian steps tackling both sodium and glucose spikes, and advise re-checking within 24–48 hours.';
        break;
      case 'HIGH':
        scenarioDirective =
        'HIGH RISK (${assessment.bpRisk == RiskLevel.high ? "Elevated BP" : ""}${assessment.bpRisk == RiskLevel.high && assessment.glucoseRisk == RiskLevel.high ? " & " : ""}${assessment.glucoseRisk == RiskLevel.high ? "Elevated Glucose" : ""}). Quantify how far their number(s) exceed MOH targets, give 3 highly specific Malaysian food/habit fixes directly targeting the elevated metric(s), and advise a 3–5 day log before contacting their clinic.';
        break;
      case 'MODERATE':
        scenarioDirective =
        'MODERATE RISK (Early Warning Zone). Emphasize that this Prehypertension / elevated glucose level is reversible with consistent daily habits before complications develop. Give 3 specific targeted swaps for whichever metric is elevated and advise re-checking within 24–48 hours.';
        break;
      default:
        scenarioDirective =
        'LOW RISK (Optimal / Normal). Congratulate the patient using their exact numbers, reinforce maintaining consistency, and explicitly remind them NEVER to stop or reduce prescribed medication just because readings look normal.';
        break;
    }

    final numericAnalysis = _buildNumericAnalysisNote(
      assessment: assessment,
      systolic: systolic,
      diastolic: diastolic,
      glucose: glucose,
      glucoseType: glucoseType,
      isMalay: false,
    );

    final prompt = """
You are a knowledgeable Malaysian chronic-care health educator. Avoid generic boilerplate—customize every bullet point to the exact numbers, patient context, and risk tier below.

PATIENT & READING DATA:
- Patient Context: ${patientContext ?? 'Adult patient'}
- Risk Tier Classification: ${assessment.combinedRisk.name.toUpperCase()} ($scenario)
- Blood Pressure: ${systolic != null ? '$systolic/$diastolic mmHg — ${assessment.bpDiagnosis}' : 'Not recorded'}
- Blood Glucose: ${glucose != null ? '$glucose mmol/L (${glucoseType ?? "Before meal"}) — ${assessment.glucoseDiagnosis}' : 'Not recorded'}
- Numeric Target Gap: $numericAnalysis
- Time of Day: ${period ?? 'Not specified'}
- Previous Reading Change: ${deltaSummary ?? 'First or single reading in window'}
- 7-Day Trend: ${trendSummary ?? 'Not enough prior readings yet'}

SPECIFIC CLINICAL DIRECTIVE:
$scenarioDirective

$languageInstruction

STRICT FORMATTING RULES:
- Do NOT use markdown symbols like **, ##, or *.
- Use the exact 4 numbered headings below in ALL CAPS, and use bullet points (•):
$headingsInstruction

Section rules:
- Section 1: Quote the patient's exact BP/glucose numbers and explain the exact MOH CPG status (Optimal <120/80, Normal <130/85, Pre-HTN 130–139/85–89, HTN >=140/90; Before-meal glucose 4.4–7.0 mmol/L, Post-meal 2h <8.5 mmol/L) and why this risk tier applies.
- Section 2: Explicitly compare this reading against their previous reading change and 7-day trend above (e.g., improving, rising, or fluctuating).
- Section 3: Provide 3 concrete, risk-specific Malaysian lifestyle/safety actions tailored strictly to $scenario and the elevated metric(s) (never repeat generic advice if urgent action is needed).
- Section 4: Specify exact timing for the next reading and clear guidance on when to contact their Klinik Kesihatan / doctor or use the app's Alert feature.
""";

    try {
      final response = await http
          .post(
        Uri.parse(_endpoint),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'llama-3.1-8b-instant',
          'messages': [
            {
              'role': 'system',
              'content':
              'You are a precise Malaysian health educator. Tailor every insight directly to the specific risk tier, reading numbers, and trend deltas provided. Never diagnose or change medication doses. No markdown asterisks.'
            },
            {'role': 'user', 'content': prompt}
          ],
          'temperature': 0.65,
          'max_tokens': 650,
        }),
      )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final rawText =
        data['choices'][0]['message']['content'].toString().trim();
        return rawText.replaceAll('**', '').replaceAll('##', '');
      } else {
        return _buildDetailedFallback(
          assessment: assessment,
          scenario: scenario,
          systolic: systolic,
          diastolic: diastolic,
          glucose: glucose,
          glucoseType: glucoseType,
          trendSummary: trendSummary,
          deltaSummary: deltaSummary,
          patientContext: patientContext,
          languageCode: languageCode,
        );
      }
    } catch (_) {
      return _buildDetailedFallback(
        assessment: assessment,
        scenario: scenario,
        systolic: systolic,
        diastolic: diastolic,
        glucose: glucose,
        glucoseType: glucoseType,
        trendSummary: trendSummary,
        deltaSummary: deltaSummary,
        patientContext: patientContext,
        languageCode: languageCode,
      );
    }
  }

  String _buildDetailedFallback({
    required ClinicalAssessment assessment,
    required String scenario,
    int? systolic,
    int? diastolic,
    double? glucose,
    String? glucoseType,
    String? trendSummary,
    String? deltaSummary,
    String? patientContext,
    String languageCode = 'en',
  }) {
    final isMalay = languageCode == 'ms';
    final numericNote = _buildNumericAnalysisNote(
      assessment: assessment,
      systolic: systolic,
      diastolic: diastolic,
      glucose: glucose,
      glucoseType: glucoseType,
      isMalay: isMalay,
    );
    final trendLine = trendSummary ??
        (isMalay
            ? 'Teruskan merekod bacaan setiap hari untuk membentuk purata 7 hari.'
            : 'Keep logging daily readings to establish your 7-day trend.');
    final deltaLine = deltaSummary ??
        (isMalay
            ? 'Tiada bacaan terdahulu yang berdekatan untuk dibandingkan.'
            : 'No recent prior reading available for direct comparison.');

    if (isMalay) {
      String section3;
      String section4;

      switch (scenario) {
        case 'HYPOGLYCEMIA':
          section3 = """• Peraturan 15-15 Segera: Ambil 15g gula pantas sekarang (3 biji gula-gula glukosa, 1 sudu besar madu, atau separuh gelas jus buah).
• Jangan Abaikan Gejala: Duduk dan perhatikan tanda berpeluh sejuk, menggigil, pening, atau keliru; jangan memandu kenderaan.
• Semak Punca: Elakkan melangkau waktu makan selepas mengambil ubat diabetes atau insulin.""";
          section4 = """• Uji semula paras gula selepas tepat 15 minit. Jika masih < 3.9 mmol/L, ulangi 15g gula pantas.
• Hubungi Klinik Kesihatan atau doktor anda jika hipoglisemia berlaku berulang kali, atau hubungi 999 jika tidak sedarkan diri.""";
          break;
        case 'CRISIS_SEVERE':
          section3 = """• Berehat Serta-Merta: Duduk tenang selama 15 minit tanpa kafein, rokok, atau aktiviti berat.
• Semak Tanda Bahaya Kecemasan: Dapatkan rawatan kecemasan / hubungi 999 jika ada sakit dada, sesak nafas, sakit kepala teruk, penglihatan kabur, lemah sebelah badan, atau loya/muntah.
• Kepatuhan Ubat: Pastikan dos ubat hari ini telah diambil mengikut jadual—jangan gandakan dos tanpa arahan doktor.""";
          section4 = """• Ukur semula dalam 15–30 minit. Jika bacaan kekal setinggi ini, hantar Amaran ke Doktor di aplikasi dan kunjungi klinik pada hari yang sama.
• Hubungi 999 segera jika sebarang gejala kecemasan muncul.""";
          break;
        case 'HIGH_BOTH_FLAGGED':
          section3 = """• Kedua-dua Parameter Berisiko Tinggi: Tekanan darah dan glukosa anda kedua-duanya berada dalam julat tinggi—tindakan serentak amat penting.
• Kawal Garam & Kuah (Untuk TD): Kurangkan kicap, kuah kari pekat, sambal belacan, dan makanan diproses di bawah 1 sudu teh garam sehari.
• Kawal Karbohidrat Ringkas (Untuk Gula): Gunakan pinggan Suku-Suku Separuh (1/4 nasi perang, 1/4 ikan/ayam, 1/2 sayur) dan tukar minuman manis kepada air kosong/teh O kosong.""";
          section4 = """• Rehat 5–10 minit dan ukur semula kedua-dua bacaan. Hantar Amaran ke Doktor di aplikasi jika gejala seperti pening, sakit kepala, atau keletihan muncul.
• Rekod bacaan pagi dan petang selama 3–5 hari serta hubungi Klinik Kesihatan / doktor anda dengan segera.""";
          break;
        case 'MODERATE_BOTH_FLAGGED':
          section3 = """• Amaran Awal (Kedua-dua Ditandakan): Kedua-dua TD dan glukosa berada sedikit melebihi sasaran—ini risiko Sederhana yang masih boleh diperbaiki tanpa panik.
• Kawal Garam & Gula Serentak: Kurangkan kicap, kuah pekat, dan minuman manis (cth. Teh Tarik) minggu ini; gunakan pinggan Suku-Suku Separuh.
• Berjalan Selepas Makan: Berjalan santai 15–20 minit membantu menurunkan rintangan insulin dan merehatkan saluran darah serentak.""";
          section4 = """• Ukur semula kedua-dua TD dan glukosa dalam masa 24–48 jam pada waktu yang sama (rehat 5 minit sebelum mengambil TD).
• Teruskan mengambil ubat mengikut jadual yang ditetapkan.""";
          break;
        case 'HIGH':
          final focusBp = assessment.bpRisk == RiskLevel.high;
          final focusGlu = assessment.glucoseRisk == RiskLevel.high;
          section3 = [
            if (focusBp)
              '• Kurangkan Natrium Tersembunyi: Elakkan kuah mi/kari berlebihan, ikan masin, sos tiram, dan makanan segera; tambah buah kaya kalium seperti pisang atau betik.',
            if (focusGlu)
              '• Stabilkan Gula Darah: Kawal porsi nasi/mi (1/4 pinggan) dan elakkan minuman 3-dalam-1, Teh Tarik atau kuih manis—pilih air kosong dan serat sayur.',
            '• Aktiviti Fizikal & Rehat: Pastikan tidur mencukupi serta berjalan kaki 20 minit setiap hari selepas makan.',
          ].join('\n');
          section4 = """• Rehat 5–10 minit dan ukur semula untuk mengesahkan bacaan. Hantar Amaran ke Doktor jika gejala seperti pening atau sakit kepala berlaku.
• Rekod secara konsisten selama 3–5 hari sebelum temujanji doktor anda.""";
          break;
        case 'MODERATE':
          section3 = """• Tindakan Awal Pencegahan: Paras ini masih boleh diperbaiki sebelum mencecah tahap bahaya melalui perubahan kecil harian.
• Pelarasan Pemakanan: Kurangkan separuh penggunaan kuah/garam dan minuman bergula pada minggu ini.
• Senaman Ringan Berkala: Sasarkan 30 minit berjalan pantas 5 hari seminggu untuk menurunkan bacaan ke julat normal.""";
          section4 = """• Ukur semula dalam masa 24–48 jam pada waktu yang sama (rehat 5 minit sebelum mengambil TD).
• Teruskan mengambil ubat mengikut jadual yang ditetapkan.""";
          break;
        default:
          section3 = """• Kekalkan Rutin Sihat: Bacaan anda berada dalam julat yang sangat baik—teruskan gaya hidup Suku-Suku Separuh dan hadkan garam/gula.
• Jangan Henti Ubat: Teruskan pengambilan ubat seperti yang dipreskripsikan walaupun bacaan kelihatan normal dan badan rasa sihat.
• Aktiviti Konsisten: Kekalkan senaman ringan sekurang-kurangnya 150 minit seminggu.""";
          section4 = """• Teruskan jadual pemantauan berkala anda (cth: beberapa kali seminggu atau mengikut arahan doktor).
• Eksport laporan PDF daripada skrin Profil semasa temujanji klinik seterusnya.""";
          break;
      }

      return """1. MAKSUD BACAAN ANDA
• Status Klinikal: ${assessment.combinedRisk.name.toUpperCase()} (${patientContext ?? 'Profil Pesakit'})
• $numericNote
• Ringkasan Enjin KKM: ${assessment.clinicalSummary}

2. PERBANDINGAN & TREND TERKINI
• Perubahan Terkini: $deltaLine
• Purata 7 Hari: $trendLine

3. PELAN TINDAKAN KHUSUS MENGIKUT RISIKO
$section3

4. LANGKAH SETERUSNYA & PEMANTAUAN
$section4""";
    }

    // ENGLISH RISK-SPECIFIC FALLBACK
    String section3;
    String section4;

    switch (scenario) {
      case 'HYPOGLYCEMIA':
        section3 = """• Immediate 15-15 Rule: Consume 15g of fast-acting sugar right away (3 glucose tablets, 1 tbsp honey, or half a cup of fruit juice).
• Monitor Symptoms: Sit down and watch for cold sweats, shakiness, dizziness, or confusion; do not drive or exercise.
• Meal Timing Review: Avoid skipping or delaying meals after taking diabetes medication or insulin.""";
        section4 = """• Re-test blood glucose after exactly 15 minutes. If still below 3.9 mmol/L, repeat 15g of fast-acting sugar.
• Inform your doctor if low readings happen more than once, or call 999 immediately if confusion or fainting occurs.""";
        break;
      case 'CRISIS_SEVERE':
        section3 = """• Rest Immediately: Sit quietly for 15 minutes away from caffeine, smoking, or physical exertion.
• Emergency Red-Flag Check: Seek emergency care or call 999 immediately if you have chest pain, shortness of breath, sudden severe headache, blurred vision, weakness on one side, or persistent vomiting.
• Medication Check: Ensure today's prescribed dose was taken on time—never double-dose without medical advice.""";
        section4 = """• Re-measure after 15–30 minutes if you feel well. If readings remain severely elevated, submit an Alert to your Doctor in the app and seek same-day clinical review.
• Call 999 without delay if any red-flag symptoms appear.""";
        break;
      case 'HIGH_BOTH_FLAGGED':
        section3 = """• Both Parameters in High-Risk Range: Your blood pressure and blood glucose are both elevated into the high-risk zone and need attention together.
• Cut Hidden Salt (For BP): Limit kicap, heavy curries (kuah), sambal, and processed foods to keep sodium below 1 teaspoon daily.
• Flatten Sugar Spikes (For Glucose): Apply the MOH 'Suku-Suku Separuh' plate rule (1/4 rice/carbs, 1/4 protein, 1/2 vegetables) and swap Teh Tarik/sweet drinks for plain water or 'kosong' tea.""";
        section4 = """• Rest quietly for 5–10 minutes and re-check both readings. Use the Health Alert screen to notify your doctor if symptoms like dizziness or headache appear.
• Log morning and evening readings for 3–5 days and contact your Klinik Kesihatan / doctor promptly.""";
        break;
      case 'MODERATE_BOTH_FLAGGED':
        section3 = """• Early Warning (Both Flagged): Both BP and glucose are moderately above target—this is Moderate risk (not an urgent crisis) and a good opportunity to adjust habits early.
• Dual Diet Swap: Cut back on hidden sodium (kicap, heavy gravies) and sweetened drinks this week while following 'Suku-Suku Separuh' meal portions.
• Post-Meal Movement: A 15–20 minute gentle walk after meals helps lower both glucose spikes and blood pressure together.""";
        section4 = """• Re-check both readings within 24–48 hours under calm resting conditions (5 minutes seated quietly before BP).
• Continue taking all prescribed medications on schedule.""";
        break;
      case 'HIGH':
        final focusBp = assessment.bpRisk == RiskLevel.high;
        final focusGlu = assessment.glucoseRisk == RiskLevel.high;
        section3 = [
          if (focusBp)
            '• Lower Sodium Intake: Avoid drinking noodle/curry broths, preserved foods, and salty sauces; include potassium-rich fruits like bananas or papaya.',
          if (focusGlu)
            '• Tighten Carb & Drink Choices: Keep rice/noodles to 1/4 plate, pair with vegetables first, and avoid sweetened drinks or kuih—choose plain water or kopi/teh O kosong.',
          '• Daily Activity & Rest: Aim for a 20-minute walk after meals and ensure proper 5-minute quiet rest before measuring BP.',
        ].join('\n');
        section4 = """• Rest quietly for 5–10 minutes and re-check to confirm the reading. Use the Health Alert screen to notify your doctor if symptoms appear.
• Track consistently for 3–5 days and review the trend at your next clinic visit.""";
        break;
      case 'MODERATE':
        section3 = """• Early Reversal Opportunity: This moderate warning zone is an ideal time to bring numbers back into target through small daily adjustments.
• Targeted Diet Swap: Cut back on gravies/salty snacks and sugary beverages this week.
• Regular Brisk Walking: Aim for 30 minutes of moderate movement 5 days a week to improve vascular tone and insulin sensitivity.""";
        section4 = """• Re-check within 24–48 hours under calm resting conditions (5 minutes seated quietly before BP).
• Continue taking all prescribed medications on schedule.""";
        break;
      default:
        section3 = """• Keep Up Your Routine: Your readings are well-controlled—continue balanced 'Suku-Suku Separuh' meals and low-salt habits.
• Never Stop Medication: Keep taking your prescribed pills even when readings look normal and you feel well.
• Steady Activity: Maintain regular light exercise (at least 150 minutes per week).""";
        section4 = """• Continue your regular monitoring schedule as advised by your doctor.
• Export your PDF report from Profile before your next Klinik Kesihatan follow-up.""";
        break;
    }

    return """1. WHAT YOUR NUMBERS MEAN
• Clinical Status: ${assessment.combinedRisk.name.toUpperCase()} (${patientContext ?? 'Patient Profile'})
• $numericNote
• MOH Guideline Summary: ${assessment.clinicalSummary}

2. COMPARISON & RECENT TREND
• Latest Change: $deltaLine
• 7-Day Trend: $trendLine

3. RISK-TAILORED ACTION PLAN
$section3

4. NEXT CHECK & MEDICAL GUIDANCE
$section4""";
  }
}