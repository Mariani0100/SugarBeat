import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/medication_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/medication_service.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';
import '../widgets/medication_reminder_dialog.dart';
import 'add_medication_screen.dart';
import 'notifications_screen.dart';

class MedicationsScreen extends StatefulWidget {
  const MedicationsScreen({super.key});

  @override
  State<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends State<MedicationsScreen> {
  final MedicationService _medService = MedicationService();
  String _lastConditionKey = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userProv = context.watch<UserProvider>();
    final key =
        '${userProv.isHypertensionActive}_${userProv.isDiabetesActive}';
    if (key != _lastConditionKey) {
      _lastConditionKey = key;
      _medService.autoSkipOverdueDoses(
        isHypertensionActive: userProv.isHypertensionActive,
        isDiabetesActive: userProv.isDiabetesActive,
      );
    }
  }

  String _formatMonthYear(DateTime date, bool isMalay) {
    if (!isMalay) return DateFormat('MMMM yyyy').format(date);
    const malayMonths = [
      'Januari',
      'Februari',
      'Mac',
      'April',
      'Mei',
      'Jun',
      'Julai',
      'Ogos',
      'September',
      'Oktober',
      'November',
      'Disember',
    ];
    return '${malayMonths[date.month - 1]} ${date.year}';
  }

  String _freqLabel(String freq, bool isMalay) {
    if (isMalay) {
      if (freq == 'Once daily') return 'Sekali sehari';
      if (freq == 'Twice daily') return 'Dua kali sehari';
      if (freq == '3 times daily' || freq == '3 times') {
        return '3 kali sehari';
      }
      return freq;
    }
    if (freq == '3 times') return '3 times daily';
    return freq;
  }

  String _amountLabel(MedicationModel med, bool isMalay) {
    final qty = med.amountPerDose < 1 ? 1 : med.amountPerDose;
    if (isMalay) {
      switch (med.medType) {
        case 'Tablet':
          return '$qty tablet';
        case 'Capsule':
          return '$qty kapsul';
        default:
          return '$qty dos';
      }
    }
    return med.formattedAmountPerDose;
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

  int _resolveTargetDoseNumber(
      MedicationModel med,
      String? d1,
      String? d2,
      String? d3,
      ) {
    if (d1 == null) return 1;
    if (med.doseCount >= 2 && d2 == null) return 2;
    if (med.doseCount >= 3 && d3 == null) return 3;
    return 1;
  }

  Future<void> _showMedicationActionsSheet(
      MedicationModel med,
      LanguageProvider lang,
      ) async {
    final dosageStr = med.medDosage == med.medDosage.roundToDouble()
        ? med.medDosage.toStringAsFixed(0)
        : med.medDosage.toString();
    final isMalay = lang.isMalay;

    final String? action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (sheetCtx) {
        final dark = UIHelpers.isDark(sheetCtx);
        final sheetBg = dark ? const Color(0xFF14103B) : Colors.white;
        final borderColor =
        dark ? const Color(0xFF251E5E) : const Color(0xFFE6E8F0);
        final mainText = dark ? const Color(0xFFFFFFFF) : UIHelpers.textDark;
        final subText = dark ? const Color(0xFFA9A4CC) : UIHelpers.textLight;

        return Material(
          color: sheetBg,
          clipBehavior: Clip.antiAlias,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: SafeArea(
            top: false,
            child: Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: borderColor)),
              ),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xFF334155)
                            : const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      med.medName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: mainText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '$dosageStr ${med.medDosageUnit} • ${_amountLabel(med, isMalay)} • ${med.formattedReminderSchedule}',
                      style: TextStyle(
                        fontSize: 12,
                        color: subText,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Divider(height: 1, color: borderColor),
                  const SizedBox(height: 6),

                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: UIHelpers.primaryAdaptive(sheetCtx)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: UIHelpers.primaryAdaptive(sheetCtx),
                      ),
                    ),
                    title: Text(
                      lang.tr('edit_medicine'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: mainText,
                      ),
                    ),
                    onTap: () => Navigator.of(sheetCtx).pop('edit'),
                  ),

                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: UIHelpers.dangerRed.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: UIHelpers.dangerRed,
                      ),
                    ),
                    title: Text(
                      lang.tr('delete_medicine'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: UIHelpers.dangerRed,
                      ),
                    ),
                    onTap: () => Navigator.of(sheetCtx).pop('delete'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;

    if (action == 'edit') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AddMedicationScreen(existingMedication: med),
        ),
      );
    } else if (action == 'delete') {
      await _confirmAndDelete(med, lang);
    }
  }

  Future<void> _confirmAndDelete(
      MedicationModel med,
      LanguageProvider lang,
      ) async {
    if (med.id == null || med.id!.isEmpty) {
      if (mounted) {
        UIHelpers.showError(
          context,
          lang.isMalay
              ? 'ID ubat tidak dijumpai. Sila cuba lagi.'
              : 'Medication ID is missing. Please try again.',
        );
      }
      return;
    }

    final confirm = await UIHelpers.showConfirmationDialog(
      context,
      title: lang.tr('delete_medicine'),
      content: lang.tr('delete_med_confirm'),
    );
    if (confirm != true || !mounted) return;

    try {
      await _medService.softDeleteMedication(med.id!);
      if (!mounted) return;
      UIHelpers.showSuccess(
        context,
        lang.isMalay
            ? '${med.medName} dipadamkan. Peringatan dihentikan serta-merta.'
            : '${med.medName} removed. Reminders stopped immediately.',
      );
    } catch (e) {
      if (!mounted) return;
      UIHelpers.showError(
        context,
        lang.isMalay
            ? 'Gagal memadam ubat: $e'
            : 'Failed to delete medication: $e',
      );
    }
  }

  Widget _buildMedThumbnail(
      BuildContext context,
      MedicationModel med,
      Color tagColor,
      bool dark,
      ) {
    final url = med.medImageUrl;
    final fallbackBox = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: tagColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tagColor.withValues(alpha: 0.3)),
      ),
      child: Icon(_medTypeIcon(med.medType), color: tagColor, size: 22),
    );

    if (url == null || url.isEmpty) {
      return fallbackBox;
    }

    Widget imageWidget;
    if (url.startsWith('data:image')) {
      try {
        final bytes = base64Decode(url.split(',').last);
        imageWidget = ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(
            bytes,
            width: 48,
            height: 48,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallbackBox,
          ),
        );
      } catch (_) {
        return fallbackBox;
      }
    } else {
      imageWidget = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          url,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallbackBox,
        ),
      );
    }

    return GestureDetector(
      onTap: () => _showImagePreviewDialog(med, url),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: UIHelpers.inputBorderColor(context)),
        ),
        child: imageWidget,
      ),
    );
  }

  void _showImagePreviewDialog(MedicationModel med, String url) {
    final dosageStr = med.medDosage == med.medDosage.roundToDouble()
        ? med.medDosage.toStringAsFixed(0)
        : med.medDosage.toString();

    Widget fullImg;
    if (url.startsWith('data:image')) {
      final bytes = base64Decode(url.split(',').last);
      fullImg = Image.memory(bytes, fit: BoxFit.contain);
    } else {
      fullImg = Image.network(url, fit: BoxFit.contain);
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: UIHelpers.cardBg(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          '${med.medName} ($dosageStr ${med.medDosageUnit})',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: UIHelpers.textMain(context),
          ),
        ),
        content: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 260,
            width: 260,
            child: fullImg,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;
    final String currentMonth = _formatMonthYear(DateTime.now(), isMalay);
    final bool showBackBtn = ModalRoute.of(context)?.canPop ?? false;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // 1. HEADER
            Container(
              decoration: BoxDecoration(
                color: UIHelpers.headerBg(context),
                border: Border(
                  bottom: BorderSide(
                    color: UIHelpers.headerBorderColor(context),
                    width: 1.0,
                  ),
                ),
              ),
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 6,
                left: showBackBtn ? 8.0 : 16.0,
                right: 8.0,
                bottom: 12.0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (showBackBtn) ...[
                    IconButton(
                      icon: Icon(Icons.arrow_back_rounded,
                          color: UIHelpers.headerFg(context), size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                isMalay
                                    ? 'JADUAL UBAT HARIAN'
                                    : 'DAILY MEDICATIONS',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: UIHelpers.headerFg(context),
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            StreamBuilder<double>(
                              stream: _medService.getAdherenceRate(),
                              builder: (context, snapshot) {
                                final rate = snapshot.data ?? 100.0;
                                return UIHelpers.buildClinicalBadge(
                                  text: 'ADH: ${rate.toStringAsFixed(0)}%',
                                  color: UIHelpers.successGreen,
                                  fontSize: 9,
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$currentMonth • ${isMalay ? "Pemantauan Kepatuhan Ubat" : "Active Medication Schedule"}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: UIHelpers.headerSubFg(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.notifications_none_rounded,
                      color: UIHelpers.headerFg(context),
                      size: 22,
                    ),
                    tooltip: lang.tr('notifications'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const NotificationsScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. MEDICATIONS WORKSPACE
            Expanded(
              child: RefreshIndicator(
                color: UIHelpers.primaryAdaptive(context),
                onRefresh: () => _medService.autoSkipOverdueDoses(
                  isHypertensionActive: userProv.isHypertensionActive,
                  isDiabetesActive: userProv.isDiabetesActive,
                ),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14.0, vertical: 12.0),
                  child: Column(
                    children: [
                      InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AddMedicationScreen(),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 14),
                          decoration: BoxDecoration(
                            color: UIHelpers.deepNavy,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.add_rounded,
                                  color: Colors.white, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                isMalay
                                    ? 'TAMBAH UBAT BAHARU'
                                    : 'ADD NEW MEDICATION',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      StreamBuilder<List<SkippedDoseInfo>>(
                        stream: _medService.streamTodaySkippedDoses(),
                        builder: (context, skippedSnap) {
                          final skippedDoses = skippedSnap.data ?? [];
                          if (skippedDoses.isEmpty) {
                            return const SizedBox.shrink();
                          }

                          final summaryItems = skippedDoses.map((s) {
                            final timeText = s.scheduledTimeLabel.isNotEmpty
                                ? ' (${s.scheduledTimeLabel})'
                                : '';
                            return '${s.medName}$timeText';
                          }).join(', ');

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: dark
                                  ? const Color(0xFF2D1E08)
                                  : const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: UIHelpers.warningOrange.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: UIHelpers.warningOrange,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isMalay
                                            ? 'UBAT DILANGKAU AUTOMATIK HARI INI (${skippedDoses.length})'
                                            : 'SKIPPED MEDICATION NOTICE (${skippedDoses.length})',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                          color: UIHelpers.warningOrange,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        isMalay
                                            ? 'Dos berikut melepasi masa dijadualkan dan ditanda Dilangkau: $summaryItems. Tekan "Buat asal" di bawah jika anda sudah mengambilnya.'
                                            : 'Past scheduled time — marked as Skipped: $summaryItems. Tap "Undo" on the card if you already took it.',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: UIHelpers.textMain(context),
                                          height: 1.35,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      StreamBuilder<Map<String, String>>(
                        stream: _medService.getTodayDoseStatusMap(),
                        builder: (context, statusSnapshot) {
                          final todayDoseMap = statusSnapshot.data ?? {};

                          return StreamBuilder<List<MedicationModel>>(
                            stream: _medService.getMedications(
                              isHypertensionActive:
                              userProv.isHypertensionActive,
                              isDiabetesActive: userProv.isDiabetesActive,
                            ),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return Column(
                                  children: List.generate(
                                    2,
                                        (_) => Padding(
                                      padding:
                                      const EdgeInsets.only(bottom: 10.0),
                                      child: UIHelpers.buildSkeleton(
                                          width: double.infinity, height: 110),
                                    ),
                                  ),
                                );
                              }

                              final meds = snapshot.data ?? [];

                              if (meds.isEmpty) {
                                return Container(
                                  padding: const EdgeInsets.all(32),
                                  alignment: Alignment.center,
                                  decoration:
                                  UIHelpers.clinicalCardDecoration(context),
                                  child: Column(
                                    children: [
                                      Icon(Icons.medication_outlined,
                                          size: 36,
                                          color: UIHelpers.textMuted(context)),
                                      const SizedBox(height: 8),
                                      Text(
                                        lang.tr('no_meds'),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: UIHelpers.textMuted(context),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              return ListView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: meds.length,
                                itemBuilder: (itemCtx, index) {
                                  final med = meds[index];
                                  final hasSecondDose = med.doseCount >= 2 &&
                                      med.medSecondReminderTime != null &&
                                      med.medSecondReminderTime!.isNotEmpty;
                                  final hasThirdDose = med.doseCount >= 3 &&
                                      med.medThirdReminderTime != null &&
                                      med.medThirdReminderTime!.isNotEmpty;

                                  final dose1Status = todayDoseMap[
                                  MedicationService.doseStatusKey(
                                      med.id!, 1)];
                                  final dose2Status = hasSecondDose
                                      ? todayDoseMap[
                                  MedicationService.doseStatusKey(
                                      med.id!, 2)]
                                      : null;
                                  final dose3Status = hasThirdDose
                                      ? todayDoseMap[
                                  MedicationService.doseStatusKey(
                                      med.id!, 3)]
                                      : null;

                                  final isBP =
                                      med.medCondition == 'Hypertension';
                                  final conditionTagColor = isBP
                                      ? UIHelpers.secondaryAdaptive(itemCtx)
                                      : UIHelpers.primaryAdaptive(itemCtx);
                                  final conditionLabel = isBP ? 'HTN' : 'T2DM';

                                  final dosageStr = med.medDosage ==
                                      med.medDosage.roundToDouble()
                                      ? med.medDosage.toStringAsFixed(0)
                                      : med.medDosage.toString();

                                  final anySkipped =
                                      dose1Status == 'Skipped' ||
                                          dose2Status == 'Skipped' ||
                                          dose3Status == 'Skipped';

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    clipBehavior: Clip.antiAlias,
                                    decoration:
                                    UIHelpers.clinicalCardDecoration(
                                      itemCtx,
                                      borderRadius: 16,
                                      borderColor: anySkipped
                                          ? UIHelpers.warningOrange
                                          .withValues(alpha: 0.55)
                                          : null,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      children: [
                                        InkWell(
                                          onTap: () {
                                            final targetDose =
                                            _resolveTargetDoseNumber(
                                              med,
                                              dose1Status,
                                              dose2Status,
                                              dose3Status,
                                            );
                                            MedicationReminderDialog
                                                .showForMedication(
                                              context,
                                              med,
                                              doseNumber: targetDose,
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                                12, 12, 4, 12),
                                            child: Row(
                                              crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                              children: [
                                                _buildMedThumbnail(
                                                  itemCtx,
                                                  med,
                                                  conditionTagColor,
                                                  dark,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                    CrossAxisAlignment
                                                        .start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Container(
                                                            padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal:
                                                                6,
                                                                vertical:
                                                                2),
                                                            decoration:
                                                            BoxDecoration(
                                                              color: conditionTagColor
                                                                  .withValues(alpha: 
                                                                  0.14),
                                                              borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                  6),
                                                              border:
                                                              Border.all(
                                                                color: conditionTagColor
                                                                    .withValues(alpha: 
                                                                    0.35),
                                                                width: 0.8,
                                                              ),
                                                            ),
                                                            child: Text(
                                                              conditionLabel,
                                                              style: TextStyle(
                                                                color:
                                                                conditionTagColor,
                                                                fontSize: 9,
                                                                fontWeight:
                                                                FontWeight
                                                                    .w900,
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 6),
                                                          Flexible(
                                                            child: Text(
                                                              med.medName,
                                                              maxLines: 1,
                                                              overflow:
                                                              TextOverflow
                                                                  .ellipsis,
                                                              style: TextStyle(
                                                                fontWeight:
                                                                FontWeight
                                                                    .w900,
                                                                fontSize: 14.5,
                                                                color: UIHelpers
                                                                    .textMain(
                                                                    itemCtx),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        '$dosageStr ${med.medDosageUnit} • ${_amountLabel(med, isMalay)}',
                                                        style: UIHelpers
                                                            .clinicalMonoStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                          FontWeight.w700,
                                                          color: UIHelpers
                                                              .textMain(
                                                              itemCtx),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        '${_freqLabel(med.medFrequency, isMalay)} • ${med.formattedReminderSchedule}',
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                          FontWeight.w600,
                                                          color: UIHelpers
                                                              .textMuted(
                                                              itemCtx),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                IconButton(
                                                  icon: Icon(
                                                    Icons.more_vert_rounded,
                                                    size: 20,
                                                    color: UIHelpers.textMuted(
                                                        itemCtx),
                                                  ),
                                                  tooltip:
                                                  lang.tr('edit_medicine'),
                                                  onPressed: () =>
                                                      _showMedicationActionsSheet(
                                                        med,
                                                        lang,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),

                                        // DOSE 1
                                        _buildDoseSlotBar(
                                          context: itemCtx,
                                          med: med,
                                          doseNumber: 1,
                                          timeLabel: med.medReminderTime,
                                          showDoseHeader: hasSecondDose,
                                          status: dose1Status,
                                          lang: lang,
                                          dark: dark,
                                        ),

                                        // DOSE 2
                                        if (hasSecondDose)
                                          _buildDoseSlotBar(
                                            context: itemCtx,
                                            med: med,
                                            doseNumber: 2,
                                            timeLabel:
                                            med.medSecondReminderTime!,
                                            showDoseHeader: true,
                                            status: dose2Status,
                                            lang: lang,
                                            dark: dark,
                                          ),

                                        // DOSE 3
                                        if (hasThirdDose)
                                          _buildDoseSlotBar(
                                            context: itemCtx,
                                            med: med,
                                            doseNumber: 3,
                                            timeLabel:
                                            med.medThirdReminderTime!,
                                            showDoseHeader: true,
                                            status: dose3Status,
                                            lang: lang,
                                            dark: dark,
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDoseSlotBar({
    required BuildContext context,
    required MedicationModel med,
    required int doseNumber,
    required String timeLabel,
    required bool showDoseHeader,
    required String? status,
    required LanguageProvider lang,
    required bool dark,
  }) {
    final isMalay = lang.isMalay;
    final doseTitle = isMalay
        ? 'DOS $doseNumber ($timeLabel)'
        : 'DOSE $doseNumber ($timeLabel)';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas,
        border: Border(
          top: BorderSide(color: UIHelpers.inputBorderColor(context)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showDoseHeader) ...[
            Text(
              doseTitle,
              style: UIHelpers.clinicalMonoStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: UIHelpers.textMuted(context),
              ),
            ),
            const SizedBox(height: 6),
          ],
          status != null
              ? _buildStatusBadge(
            status,
            timeLabel,
            lang,
            dark,
                () => _medService.resetTodayAdherence(
              med.id!,
              doseNumber: doseNumber,
            ),
          )
              : Row(
            children: [
              Expanded(
                child: _buildDoseActionBtn(
                  context: context,
                  label: lang.tr('taken'),
                  icon: Icons.check_circle_outline_rounded,
                  color: UIHelpers.successGreen,
                  dark: dark,
                  onTap: () {
                    _medService.logAdherence(
                      medicationId: med.id!,
                      medName: med.medName,
                      status: 'Taken',
                      doseNumber: doseNumber,
                      scheduledTimeLabel: timeLabel,
                    );
                    NotificationService().acknowledgeMedicationDose(
                      med.id!,
                      doseNumber: doseNumber,
                    );
                    if (mounted) {
                      UIHelpers.showSuccess(
                        this.context,
                        isMalay
                            ? '${med.medName} ($timeLabel) ditanda sebagai Diambil.'
                            : 'Marked ${med.medName} ($timeLabel) as Taken.',
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildDoseActionBtn(
                  context: context,
                  label: lang.tr('missed'),
                  icon: Icons.highlight_off_rounded,
                  color: UIHelpers.dangerRed,
                  dark: dark,
                  onTap: () {
                    _medService.logAdherence(
                      medicationId: med.id!,
                      medName: med.medName,
                      status: 'Missed',
                      doseNumber: doseNumber,
                      scheduledTimeLabel: timeLabel,
                    );
                    NotificationService().acknowledgeMedicationDose(
                      med.id!,
                      doseNumber: doseNumber,
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDoseActionBtn({
    required BuildContext context,
    required String label,
    required IconData icon,
    required Color color,
    required bool dark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF14103B) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.55), width: 1.0),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(
              label.toUpperCase(),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 11,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(
      String status,
      String timeLabel,
      LanguageProvider lang,
      bool dark,
      VoidCallback onUndo,
      ) {
    final isMalay = lang.isMalay;
    Color color;
    String label;
    if (status == 'Taken') {
      color = UIHelpers.successGreen;
      label = lang.tr('taken_today');
    } else if (status == 'Missed') {
      color = UIHelpers.dangerRed;
      label = lang.tr('missed_today');
    } else {
      color = UIHelpers.warningOrange;
      label = isMalay
          ? 'DILANGKAU AUTOMATIK (LEPAS $timeLabel)'
          : 'AUTO-SKIPPED (PAST $timeLabel)';
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w900,
                    fontSize: 10.5,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          onTap: onUndo,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text(
              lang.tr('undo').toUpperCase(),
              style: TextStyle(
                color: dark ? Colors.white70 : UIHelpers.textSecondary,
                fontWeight: FontWeight.w800,
                fontSize: 10,
                decoration: TextDecoration.underline,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
      ],
    );
  }
}