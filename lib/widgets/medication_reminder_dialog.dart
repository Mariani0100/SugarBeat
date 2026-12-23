import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/medication_model.dart';
import '../providers/language_provider.dart';
import '../services/medication_service.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';

class MedicationReminderDialog extends StatefulWidget {
  final MedicationModel? medication;
  final MedicationReminderTapPayload? payload;
  final int doseNumber;
  final String scheduledTimeLabel;

  const MedicationReminderDialog({
    super.key,
    this.medication,
    this.payload,
    this.doseNumber = 1,
    this.scheduledTimeLabel = '',
  });

  static Future<void> showFromPayload(
      BuildContext context,
      MedicationReminderTapPayload payload,
      ) async {
    MedicationModel? med;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && payload.medicationId.isNotEmpty) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('medications')
            .doc(payload.medicationId)
            .get()
            .timeout(const Duration(seconds: 3));
        if (doc.exists && doc.data() != null) {
          med = MedicationModel.fromMap(doc.data()!, doc.id);
        }
      } catch (_) {}
    }

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => MedicationReminderDialog(
        medication: med,
        payload: payload,
        doseNumber: payload.doseNumber,
        scheduledTimeLabel: payload.scheduledTimeLabel,
      ),
    );
  }

  static Future<void> showForMedication(
      BuildContext context,
      MedicationModel med, {
        int doseNumber = 1,
        String? scheduledTimeLabel,
      }) async {
    final resolvedTime = scheduledTimeLabel ??
        (doseNumber == 3 && (med.medThirdReminderTime?.isNotEmpty ?? false)
            ? med.medThirdReminderTime!
            : doseNumber == 2 && (med.medSecondReminderTime?.isNotEmpty ?? false)
            ? med.medSecondReminderTime!
            : med.medReminderTime);

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => MedicationReminderDialog(
        medication: med,
        doseNumber: doseNumber,
        scheduledTimeLabel: resolvedTime,
      ),
    );
  }

  @override
  State<MedicationReminderDialog> createState() =>
      _MedicationReminderDialogState();
}

class _MedicationReminderDialogState extends State<MedicationReminderDialog> {
  final MedicationService _medService = MedicationService();
  bool _isSubmitting = false;

  String get _medId =>
      widget.medication?.id ?? widget.payload?.medicationId ?? '';

  String get _medName =>
      widget.medication?.medName ?? widget.payload?.medName ?? 'Medication';

  String get _dosageLabel {
    final med = widget.medication;
    if (med != null) {
      final d = med.medDosage == med.medDosage.roundToDouble()
          ? med.medDosage.toStringAsFixed(0)
          : med.medDosage.toString();
      return '$d ${med.medDosageUnit}';
    }
    return widget.payload?.dosage ?? '';
  }

  String get _timeLabel {
    if (widget.scheduledTimeLabel.isNotEmpty) return widget.scheduledTimeLabel;
    return widget.medication?.medReminderTime ??
        DateFormat('h:mm a').format(DateTime.now());
  }

  IconData _medTypeIcon(String type) {
    switch (type) {
      case 'Tablet':
        return Icons.medication_outlined;
      case 'Capsule':
        return Icons.healing_outlined;
      case 'Liquid':
        return Icons.water_drop_outlined;
      case 'Other':
      default:
        return Icons.auto_awesome_outlined;
    }
  }

  Widget _buildMedicineImage(BuildContext context, bool dark) {
    final med = widget.medication;
    final url = med?.medImageUrl;
    final fallback = Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1B164A) : UIHelpers.pastelBlue,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: UIHelpers.inputBorderColor(context)),
      ),
      child: Icon(
        _medTypeIcon(med?.medType ?? 'Tablet'),
        size: 44,
        color: UIHelpers.primaryAdaptive(context),
      ),
    );

    if (url == null || url.isEmpty) return fallback;

    if (url.startsWith('data:image')) {
      try {
        final bytes = base64Decode(url.split(',').last);
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(
            bytes,
            width: 96,
            height: 96,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback,
          ),
        );
      } catch (_) {
        return fallback;
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.network(
        url,
        width: 96,
        height: 96,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }

  Future<void> _submitStatus(String status, LanguageProvider lang) async {
    if (_medId.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _isSubmitting = true);
    final isMalay = lang.isMalay;

    try {
      await _medService.logAdherence(
        medicationId: _medId,
        medName: _medName,
        status: status,
        doseNumber: widget.doseNumber,
        scheduledTimeLabel: _timeLabel,
      );
      await NotificationService().acknowledgeMedicationDose(
        _medId,
        doseNumber: widget.doseNumber,
      );

      if (!mounted) return;
      Navigator.of(context).pop();

      if (status == 'Taken') {
        UIHelpers.showSuccess(
          context,
          isMalay
              ? '$_medName ($_timeLabel) ditanda sebagai Diambil.'
              : 'Marked $_medName ($_timeLabel) as Taken.',
        );
      } else {
        UIHelpers.showError(
          context,
          isMalay
              ? '$_medName ($_timeLabel) ditanda sebagai Terlepas.'
              : 'Marked $_medName ($_timeLabel) as Missed.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        UIHelpers.showError(context, 'Failed to update dose: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;
    final dateStr = DateFormat('d MMM yyyy').format(DateTime.now());

    return Dialog(
      backgroundColor: UIHelpers.cardBg(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top-left Close "X" button matching Page 1 reference
            Align(
              alignment: Alignment.topLeft,
              child: InkWell(
                onTap: _isSubmitting ? null : () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: UIHelpers.dangerRed.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: UIHelpers.dangerRed,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),

            Text(
              isMalay
                  ? 'Sudahkah anda mengambil ubat ini?'
                  : 'Did you take your medicine?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: UIHelpers.textMain(context),
              ),
            ),
            const SizedBox(height: 16),

            // Medication Photo
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(dark ? 0.3 : 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: _buildMedicineImage(context, dark),
            ),
            const SizedBox(height: 14),

            // Medicine Name & Dosage
            Text(
              _dosageLabel.isNotEmpty ? '$_medName ($_dosageLabel)' : _medName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: UIHelpers.textMain(context),
              ),
            ),
            const SizedBox(height: 6),

            // Date & Scheduled Time Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: dark
                    ? const Color(0xFF3B122F)
                    : UIHelpers.pastelPink,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '$dateStr • $_timeLabel',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: dark
                      ? const Color(0xFFF46AA3)
                      : UIHelpers.rosePink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Taken / Missed Action Buttons
            if (_isSubmitting)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: CircularProgressIndicator(
                  color: UIHelpers.primaryAdaptive(context),
                  strokeWidth: 2.5,
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _submitStatus('Missed', lang),
                      icon: const Icon(
                        Icons.highlight_off_rounded,
                        size: 17,
                        color: UIHelpers.dangerRed,
                      ),
                      label: Text(
                        lang.tr('missed'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: UIHelpers.dangerRed,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: BorderSide(
                            color: UIHelpers.dangerRed.withOpacity(0.6)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _submitStatus('Taken', lang),
                      icon: const Icon(Icons.check_circle_outline_rounded,
                          size: 17),
                      label: Text(
                        lang.tr('taken'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        backgroundColor: UIHelpers.successGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}