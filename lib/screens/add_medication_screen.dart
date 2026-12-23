import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/medication_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/medication_service.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';

class AddMedicationScreen extends StatefulWidget {
  final MedicationModel? existingMedication;
  const AddMedicationScreen({super.key, this.existingMedication});

  @override
  State<AddMedicationScreen> createState() => _AddMedicationScreenState();
}

class _AddMedicationScreenState extends State<AddMedicationScreen> {
  final _nameController = TextEditingController();
  final _dosageController = TextEditingController();
  final MedicationService _medService = MedicationService();

  String _selectedType = 'Tablet';
  String _selectedUnit = 'mg';
  int _amountPerDose = 1;
  String _selectedFrequency = 'Once daily';
  String _selectedCondition = 'Hypertension';
  TimeOfDay _selectedTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _selectedSecondTime = const TimeOfDay(hour: 20, minute: 0);
  TimeOfDay _selectedThirdTime = const TimeOfDay(hour: 20, minute: 0);
  String? _medImageUrl;

  final List<String> _enDaysShort = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  final List<String> _msDaysShort = ['I', 'S', 'R', 'K', 'J', 'S', 'A'];
  final List<String> _fullDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun'
  ];
  List<String> _selectedDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun'
  ];

  bool _isSaving = false;
  bool _initializedCondition = false;

  bool get _isEditing => widget.existingMedication != null;
  bool get _isTwiceDaily => _selectedFrequency == 'Twice daily';
  bool get _isThreeTimesDaily => _selectedFrequency == '3 times daily';

  @override
  void initState() {
    super.initState();
    final med = widget.existingMedication;
    if (med != null) {
      _nameController.text = med.medName;
      _dosageController.text = med.medDosage == med.medDosage.roundToDouble()
          ? med.medDosage.toStringAsFixed(0)
          : med.medDosage.toString();

      const validTypes = ['Tablet', 'Capsule', 'Liquid', 'Other'];
      _selectedType = validTypes.contains(med.medType) ? med.medType : 'Other';

      const validUnits = ['mg', 'ml', 'g', 'units'];
      _selectedUnit =
      validUnits.contains(med.medDosageUnit) ? med.medDosageUnit : 'mg';

      _amountPerDose = med.amountPerDose < 1 ? 1 : med.amountPerDose;

      if (med.isThreeTimesDaily) {
        _selectedFrequency = '3 times daily';
      } else if (med.isTwiceDaily) {
        _selectedFrequency = 'Twice daily';
      } else {
        _selectedFrequency = 'Once daily';
      }

      _selectedCondition = med.medCondition;
      _selectedTime = _parseTimeOfDay(
        med.medReminderTime,
        fallback: const TimeOfDay(hour: 8, minute: 0),
      );
      if (med.medSecondReminderTime != null &&
          med.medSecondReminderTime!.isNotEmpty) {
        _selectedSecondTime = _parseTimeOfDay(
          med.medSecondReminderTime!,
          fallback: _selectedFrequency == '3 times daily'
              ? const TimeOfDay(hour: 14, minute: 0)
              : const TimeOfDay(hour: 20, minute: 0),
        );
      } else if (_selectedFrequency == '3 times daily') {
        _selectedSecondTime = const TimeOfDay(hour: 14, minute: 0);
      }

      if (med.medThirdReminderTime != null &&
          med.medThirdReminderTime!.isNotEmpty) {
        _selectedThirdTime = _parseTimeOfDay(
          med.medThirdReminderTime!,
          fallback: const TimeOfDay(hour: 20, minute: 0),
        );
      }

      _medImageUrl = med.medImageUrl;
      if (med.medDays.isNotEmpty) {
        _selectedDays = List<String>.from(med.medDays);
      }
      _initializedCondition = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedCondition) {
      final userProv = context.read<UserProvider>();
      if (!userProv.isHypertensionActive && userProv.isDiabetesActive) {
        _selectedCondition = 'Diabetes';
      } else {
        _selectedCondition = 'Hypertension';
      }
      _initializedCondition = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _dosageController.dispose();
    super.dispose();
  }

  TimeOfDay _parseTimeOfDay(
      String raw, {
        TimeOfDay fallback = const TimeOfDay(hour: 8, minute: 0),
      }) {
    final upper = raw.trim().toUpperCase();
    final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(upper);
    if (match == null) return fallback;
    int hour = int.tryParse(match.group(1)!) ?? fallback.hour;
    int minute = int.tryParse(match.group(2)!) ?? fallback.minute;
    if (upper.contains('PM') && hour < 12) hour += 12;
    if (upper.contains('AM') && hour == 12) hour = 0;
    return TimeOfDay(
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
    );
  }

  int _timeMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  String _typeLabel(String type, bool isMalay) {
    if (!isMalay) return type;
    switch (type) {
      case 'Tablet':
        return 'Tablet';
      case 'Capsule':
        return 'Kapsul';
      case 'Liquid':
        return 'Cecair';
      case 'Other':
        return 'Lain-lain';
      default:
        return type;
    }
  }

  String _amountLabel(bool isMalay) {
    if (isMalay) {
      switch (_selectedType) {
        case 'Tablet':
          return '$_amountPerDose tablet';
        case 'Capsule':
          return '$_amountPerDose kapsul';
        default:
          return '$_amountPerDose dos';
      }
    }
    switch (_selectedType) {
      case 'Tablet':
        return _amountPerDose == 1 ? '1 tablet' : '$_amountPerDose tablets';
      case 'Capsule':
        return _amountPerDose == 1 ? '1 capsule' : '$_amountPerDose capsules';
      default:
        return _amountPerDose == 1 ? '1 dose' : '$_amountPerDose doses';
    }
  }

  IconData _typeIcon(String type) {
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

  String _freqLabel(String freq, bool isMalay) {
    if (isMalay) {
      if (freq == 'Once daily') return 'Sekali sehari';
      if (freq == 'Twice daily') return 'Dua kali sehari';
      return '3 kali sehari';
    }
    if (freq == '3 times daily') return '3 times';
    return freq;
  }

  void _onSelectFrequency(String freq) {
    setState(() {
      _selectedFrequency = freq;
      if (freq == '3 times daily') {
        // Ensure Dose 2 defaults to afternoon if currently matching Dose 3
        if (_timeMinutes(_selectedSecondTime) ==
            _timeMinutes(_selectedThirdTime)) {
          _selectedSecondTime = const TimeOfDay(hour: 14, minute: 0);
          _selectedThirdTime = const TimeOfDay(hour: 20, minute: 0);
        }
      } else if (freq == 'Twice daily') {
        if (_timeMinutes(_selectedSecondTime) == 14 * 60 &&
            _timeMinutes(_selectedThirdTime) == 20 * 60 &&
            !_isEditing) {
          _selectedSecondTime = const TimeOfDay(hour: 20, minute: 0);
        }
      }
    });
  }

  Future<void> _pickMedicationImage(
      ImageSource source, LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: source,
        maxWidth: 400,
        maxHeight: 400,
        imageQuality: 70,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.length > 600000) {
        if (mounted) {
          UIHelpers.showError(
            context,
            isMalay
                ? 'Saiz gambar terlalu besar. Sila pilih gambar lain.'
                : 'Image is too large. Please select a smaller photo.',
          );
        }
        return;
      }

      final dataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (mounted) {
        setState(() => _medImageUrl = dataUri);
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Could not pick image: $e');
      }
    }
  }

  Widget _buildImagePreview(BuildContext context, bool dark) {
    final url = _medImageUrl;
    if (url == null || url.isEmpty) {
      return Container(
        width: 78,
        height: 78,
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: UIHelpers.inputBorderColor(context)),
        ),
        child: Icon(
          _typeIcon(_selectedType),
          size: 30,
          color: UIHelpers.textMuted(context),
        ),
      );
    }

    if (url.startsWith('data:image')) {
      try {
        final bytes = base64Decode(url.split(',').last);
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            bytes,
            width: 78,
            height: 78,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Icon(
              Icons.broken_image_outlined,
              size: 30,
              color: UIHelpers.textMuted(context),
            ),
          ),
        );
      } catch (_) {}
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        width: 78,
        height: 78,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(
          Icons.broken_image_outlined,
          size: 30,
          color: UIHelpers.textMuted(context),
        ),
      ),
    );
  }

  void _saveMedication(LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    final name = _nameController.text.trim();
    final dosage = double.tryParse(_dosageController.text.trim());
    final hasSecond = _isTwiceDaily || _isThreeTimesDaily;
    final hasThird = _isThreeTimesDaily;

    if (name.isEmpty) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Nama preskripsi ubat diperlukan.'
            : 'Medication name is required.',
      );
      return;
    }
    if (dosage == null || dosage <= 0) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan jumlah dos yang sah.'
            : 'Please enter a valid dosage quantity.',
      );
      return;
    }
    if (_selectedDays.isEmpty) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila pilih sekurang-kurangnya satu hari pentadbiran dos.'
            : 'Please select at least one administration day.',
      );
      return;
    }

    // Ensure all active reminder times are distinct
    final activeMinutes = <int>[_timeMinutes(_selectedTime)];
    if (hasSecond) activeMinutes.add(_timeMinutes(_selectedSecondTime));
    if (hasThird) activeMinutes.add(_timeMinutes(_selectedThirdTime));

    if (activeMinutes.toSet().length != activeMinutes.length) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila pilih masa peringatan yang berbeza bagi setiap dos.'
            : 'Please choose different reminder times for each dose.',
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final formattedTime1 = _selectedTime.format(context);
      final String? formattedTime2 =
      hasSecond ? _selectedSecondTime.format(context) : null;
      final String? formattedTime3 =
      hasThird ? _selectedThirdTime.format(context) : null;

      final medModel = MedicationModel(
        id: widget.existingMedication?.id,
        userId: user.uid,
        medName: name,
        medType: _selectedType,
        medDosage: dosage,
        medDosageUnit: _selectedUnit,
        amountPerDose: _amountPerDose,
        medFrequency: _selectedFrequency,
        medReminderTime: formattedTime1,
        medSecondReminderTime: formattedTime2,
        medThirdReminderTime: formattedTime3,
        medCondition: _selectedCondition,
        medDays: _selectedDays,
        medImageUrl: _medImageUrl ?? '',
        createdAt: widget.existingMedication?.createdAt ?? DateTime.now(),
        isActive: true,
      );

      final String medId;
      if (_isEditing) {
        medId = widget.existingMedication!.id!;
        await _medService.updateMedication(medModel);
      } else {
        medId = await _medService.addMedication(medModel);
      }

      final dosageStr = dosage == dosage.roundToDouble()
          ? dosage.toStringAsFixed(0)
          : dosage.toString();

      await NotificationService().scheduleMedicationWithFollowUp(
        medicationId: medId,
        medName: name,
        dosage: '$dosageStr $_selectedUnit (${_amountLabel(false)})',
        hour: _selectedTime.hour,
        minute: _selectedTime.minute,
        secondHour: hasSecond ? _selectedSecondTime.hour : null,
        secondMinute: hasSecond ? _selectedSecondTime.minute : null,
        thirdHour: hasThird ? _selectedThirdTime.hour : null,
        thirdMinute: hasThird ? _selectedThirdTime.minute : null,
        medDays: _selectedDays,
        logAuditEntry: !_isEditing,
      );

      if (!mounted) return;

      UIHelpers.showSuccess(
        context,
        _isEditing
            ? (isMalay
            ? 'Ubat berjaya dikemas kini.'
            : 'Medication updated successfully.')
            : (isMalay
            ? 'Ubat berjaya disimpan dan dijadualkan.'
            : 'Medication saved and scheduled.'),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Error saving medication: $e');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _deleteMedication(LanguageProvider lang) async {
    final medId = widget.existingMedication?.id;
    if (medId == null) return;

    final confirm = await UIHelpers.showConfirmationDialog(
      context,
      title: lang.tr('delete_medicine'),
      content: lang.tr('delete_med_confirm'),
    );
    if (confirm != true) return;

    setState(() => _isSaving = true);
    try {
      await _medService.softDeleteMedication(medId);
      if (!mounted) return;
      UIHelpers.showSuccess(
        context,
        lang.isMalay
            ? 'Ubat dipadamkan. Peringatan dihentikan.'
            : 'Medication removed and reminders stopped.',
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) UIHelpers.showError(context, 'Error removing: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _clinicalInputDecoration(BuildContext context, String hint) {
    return InputDecoration(
      hintText: hint.isNotEmpty ? hint : null,
      hintStyle: TextStyle(
        color: UIHelpers.textMuted(context),
        fontSize: 13,
      ),
      filled: true,
      fillColor: UIHelpers.inputBg(context),
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(
          color: UIHelpers.secondaryAdaptive(context),
          width: 1.5,
        ),
      ),
    );
  }

  Widget _buildTimePickerBox({
    required BuildContext context,
    required String label,
    required TimeOfDay time,
    required bool isMalay,
    required ValueChanged<TimeOfDay> onTimePicked,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: UIHelpers.textMuted(context),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: () async {
            final picked =
            await showTimePicker(context: context, initialTime: time);
            if (picked != null) {
              onTimePicked(picked);
            }
          },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: UIHelpers.inputBg(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: UIHelpers.inputBorderColor(context)),
            ),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded,
                    size: 16, color: UIHelpers.primaryAdaptive(context)),
                const SizedBox(width: 8),
                Text(
                  time.format(context),
                  style: UIHelpers.clinicalMonoStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: UIHelpers.textMain(context),
                  ),
                ),
                const Spacer(),
                Text(
                  isMalay ? 'Tukar Masa' : 'Change',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: UIHelpers.secondaryAdaptive(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;
    final dayLetters = isMalay ? _msDaysShort : _enDaysShort;

    final List<String> availableConditions = [];
    if (userProv.isHypertensionActive) availableConditions.add('Hypertension');
    if (userProv.isDiabetesActive) availableConditions.add('Diabetes');
    if (availableConditions.isEmpty) {
      availableConditions.addAll(['Hypertension', 'Diabetes']);
    }
    if (!availableConditions.contains(_selectedCondition)) {
      _selectedCondition = availableConditions.first;
    }

    final routes = ['Tablet', 'Capsule', 'Liquid', 'Other'];
    final units = ['mg', 'ml', 'g', 'units'];
    final frequencies = ['Once daily', 'Twice daily', '3 times daily'];
    final hasImage = _medImageUrl != null && _medImageUrl!.isNotEmpty;
    final hasSecond = _isTwiceDaily || _isThreeTimesDaily;
    final hasThird = _isThreeTimesDaily;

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
                left: 8.0,
                right: 16.0,
                bottom: 12.0,
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_rounded,
                        color: UIHelpers.headerFg(context), size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isEditing
                              ? (isMalay ? 'SUNTING UBAT' : 'EDIT MEDICATION')
                              : (isMalay ? 'TAMBAH UBAT' : 'ADD MEDICATION'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: UIHelpers.headerFg(context),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isEditing
                              ? (isMalay
                              ? 'Kemas kini butiran, foto atau jadual ubat'
                              : 'Update details, photo or reminder schedule')
                              : (isMalay
                              ? 'Masukkan maklumat, foto & jadual ubat'
                              : 'Enter medicine details, photo & reminder time'),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: UIHelpers.headerSubFg(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 2. MEDICATION FORM
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // SECTION 1: MEDICINE DETAILS + TYPE ICONS + UNIT CHIPS + STEPPER
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: UIHelpers.primaryAdaptive(context)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  Icons.medication_outlined,
                                  size: 18,
                                  color: UIHelpers.primaryAdaptive(context),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isMalay
                                        ? 'Butiran ubat'
                                        : 'Medicine details',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: UIHelpers.textMain(context),
                                    ),
                                  ),
                                  Text(
                                    isMalay
                                        ? 'Ubat apakah yang anda ambil?'
                                        : 'What are you taking?',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: UIHelpers.textMuted(context),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Medicine Name
                          Text(
                            isMalay ? 'Nama ubat' : 'Medicine name',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: UIHelpers.textMain(context),
                            ),
                            decoration: _clinicalInputDecoration(
                              context,
                              isMalay
                                  ? 'cth. Metformin, Amlodipine'
                                  : 'e.g. Metformin, Amlodipine',
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Medicine Type Icons
                          Text(
                            isMalay ? 'Jenis' : 'Type',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: routes.map((route) {
                              final isSelected = _selectedType == route;
                              return Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                      right: route == routes.last ? 0 : 8),
                                  child: InkWell(
                                    onTap: () =>
                                        setState(() => _selectedType = route),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 11, horizontal: 4),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? UIHelpers.primaryAdaptive(context)
                                            .withValues(alpha: 0.12)
                                            : (dark
                                            ? const Color(0xFF1B164A)
                                            : UIHelpers.lightBlueCanvas),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isSelected
                                              ? UIHelpers.secondaryAdaptive(context)
                                              : UIHelpers.inputBorderColor(
                                              context),
                                          width: isSelected ? 1.6 : 1.0,
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _typeIcon(route),
                                            size: 20,
                                            color: isSelected
                                                ? UIHelpers.primaryAdaptive(context)
                                                : UIHelpers.textMuted(context),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            _typeLabel(route, isMalay),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: isSelected
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: isSelected
                                                  ? UIHelpers.primaryAdaptive(context)
                                                  : UIHelpers.textMuted(
                                                  context),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 14),

                          // Dosage Value
                          Text(
                            isMalay ? 'Dos' : 'Dosage',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _dosageController,
                            keyboardType:
                            const TextInputType.numberWithOptions(
                                decimal: true),
                            style: UIHelpers.clinicalMonoStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: UIHelpers.textMain(context),
                            ),
                            decoration:
                            _clinicalInputDecoration(context, '500'),
                          ),
                          const SizedBox(height: 10),

                          // Unit Selector Pill Chips (mg, ml, g, units)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: units.map((unit) {
                              final isSelected = _selectedUnit == unit;
                              return InkWell(
                                onTap: () =>
                                    setState(() => _selectedUnit = unit),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? (dark
                                            ? UIHelpers.rosePink
                                            : UIHelpers.deepNavy)
                                        : (dark
                                        ? const Color(0xFF1B164A)
                                        : UIHelpers.lightBlueCanvas),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: isSelected
                                          ? (dark
                                              ? UIHelpers.rosePink
                                              : UIHelpers.deepNavy)
                                          : UIHelpers.inputBorderColor(context),
                                    ),
                                  ),
                                  child: Text(
                                    unit,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? Colors.white
                                          : UIHelpers.textMain(context),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 16),

                          // Amount per dose Stepper (-  1 tablet  +)
                          Text(
                            isMalay ? 'Jumlah setiap dos' : 'Amount per dose',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: dark
                                  ? const Color(0xFF1B164A)
                                  : UIHelpers.lightBlueCanvas,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: UIHelpers.inputBorderColor(context),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                InkWell(
                                  onTap: _amountPerDose > 1
                                      ? () =>
                                      setState(() => _amountPerDose--)
                                      : null,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: UIHelpers.cardBg(context),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color:
                                        UIHelpers.inputBorderColor(context),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.remove_rounded,
                                      size: 20,
                                      color: _amountPerDose > 1
                                          ? UIHelpers.textMain(context)
                                          : UIHelpers.textMuted(context)
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                ),
                                Text(
                                  _amountLabel(isMalay),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: UIHelpers.textMain(context),
                                  ),
                                ),
                                InkWell(
                                  onTap: _amountPerDose < 20
                                      ? () =>
                                      setState(() => _amountPerDose++)
                                      : null,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: UIHelpers.cardBg(context),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color:
                                        UIHelpers.inputBorderColor(context),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.add_rounded,
                                      size: 20,
                                      color: _amountPerDose < 20
                                          ? UIHelpers.primaryAdaptive(context)
                                          : UIHelpers.textMuted(context)
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SECTION 2: MEDICATION PHOTO UPLOAD
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isMalay
                                    ? 'GAMBAR UBAT (PILIHAN)'
                                    : 'MEDICATION PHOTO (OPTIONAL)',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: UIHelpers.primaryAdaptive(context),
                                  letterSpacing: 0.4,
                                ),
                              ),
                              if (hasImage)
                                InkWell(
                                  onTap: () =>
                                      setState(() => _medImageUrl = ''),
                                  child: Text(
                                    isMalay ? 'PADAM GAMBAR' : 'REMOVE',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: UIHelpers.dangerRed,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _buildImagePreview(context, dark),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _pickMedicationImage(
                                          ImageSource.gallery, lang),
                                      icon: Icon(
                                        Icons.photo_library_outlined,
                                        size: 16,
                                        color: UIHelpers.primaryAdaptive(context),
                                      ),
                                      label: Text(
                                        isMalay
                                            ? 'Pilih dari Galeri'
                                            : 'Choose from gallery',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: UIHelpers.primaryAdaptive(context),
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 9),
                                        side: BorderSide(
                                            color: UIHelpers.primaryAdaptive(context)),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                          BorderRadius.circular(8),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    OutlinedButton.icon(
                                      onPressed: () => _pickMedicationImage(
                                          ImageSource.camera, lang),
                                      icon: Icon(
                                        Icons.photo_camera_outlined,
                                        size: 16,
                                        color: UIHelpers.primaryAdaptive(context),
                                      ),
                                      label: Text(
                                        isMalay
                                            ? 'Ambil Gambar Kamera'
                                            : 'Take photo with camera',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: UIHelpers.primaryAdaptive(context),
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 9),
                                        side: BorderSide(
                                            color: UIHelpers.inputBorderColor(
                                                context)),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                          BorderRadius.circular(8),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SECTION 3: SCHEDULE (Once daily, Twice daily, 3 times)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: UIHelpers.successGreen
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.schedule_rounded,
                                  size: 18,
                                  color: UIHelpers.successGreen,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isMalay ? 'Jadual' : 'Schedule',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: UIHelpers.textMain(context),
                                    ),
                                  ),
                                  Text(
                                    isMalay
                                        ? 'Bila kami perlu mengingatkan anda?'
                                        : 'When should we remind you?',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: UIHelpers.textMuted(context),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            isMalay ? 'Kekerapan' : 'How often',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Frequency Pills: Once daily, Twice daily, 3 times
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: frequencies.map((freq) {
                              final isSelected = _selectedFrequency == freq;
                              return InkWell(
                                onTap: () => _onSelectFrequency(freq),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? (dark
                                            ? UIHelpers.rosePink
                                            : UIHelpers.deepNavy)
                                        : (dark
                                        ? const Color(0xFF1B164A)
                                        : UIHelpers.lightBlueCanvas),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: isSelected
                                          ? (dark
                                              ? UIHelpers.rosePink
                                              : UIHelpers.deepNavy)
                                          : UIHelpers.inputBorderColor(context),
                                    ),
                                  ),
                                  child: Text(
                                    _freqLabel(freq, isMalay),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? Colors.white
                                          : UIHelpers.textMain(context),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 14),

                          // Reminder Times
                          _buildTimePickerBox(
                            context: context,
                            label: hasSecond
                                ? (isMalay
                                ? 'Masa Dos 1 (Pagi / Pertama)'
                                : 'Dose 1 Time')
                                : (isMalay
                                ? 'Masa Peringatan'
                                : 'Reminder time'),
                            time: _selectedTime,
                            isMalay: isMalay,
                            onTimePicked: (picked) =>
                                setState(() => _selectedTime = picked),
                          ),

                          if (hasSecond) ...[
                            const SizedBox(height: 10),
                            _buildTimePickerBox(
                              context: context,
                              label: hasThird
                                  ? (isMalay
                                  ? 'Masa Dos 2 (Tengah hari / Kedua)'
                                  : 'Dose 2 Time')
                                  : (isMalay
                                  ? 'Masa Dos 2 (Malam / Kedua)'
                                  : 'Dose 2 Time'),
                              time: _selectedSecondTime,
                              isMalay: isMalay,
                              onTimePicked: (picked) =>
                                  setState(() => _selectedSecondTime = picked),
                            ),
                          ],

                          if (hasThird) ...[
                            const SizedBox(height: 10),
                            _buildTimePickerBox(
                              context: context,
                              label: isMalay
                                  ? 'Masa Dos 3 (Malam / Ketiga)'
                                  : 'Dose 3 Time',
                              time: _selectedThirdTime,
                              isMalay: isMalay,
                              onTimePicked: (picked) =>
                                  setState(() => _selectedThirdTime = picked),
                            ),
                          ],

                          const SizedBox(height: 14),
                          Text(
                            isMalay ? 'Hari' : 'Days',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: List.generate(dayLetters.length, (index) {
                              final shortDay = dayLetters[index];
                              final fullDay = _fullDays[index];
                              final isSelected =
                              _selectedDays.contains(fullDay);

                              return InkWell(
                                onTap: () {
                                  setState(() {
                                    isSelected
                                        ? _selectedDays.remove(fullDay)
                                        : _selectedDays.add(fullDay);
                                  });
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  width: 38,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? (dark
                                            ? UIHelpers.rosePink
                                            : UIHelpers.deepNavy)
                                        : (dark
                                        ? const Color(0xFF1B164A)
                                        : UIHelpers.lightBlueCanvas),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isSelected
                                          ? (dark
                                              ? UIHelpers.rosePink
                                              : UIHelpers.deepNavy)
                                          : UIHelpers.inputBorderColor(context),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      shortDay,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 11.5,
                                        color: isSelected
                                            ? Colors.white
                                            : UIHelpers.textMuted(context),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SECTION 4: LINKED CONDITION
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMalay ? 'UNTUK PENYAKIT' : 'FOR CONDITION',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.primaryAdaptive(context),
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: availableConditions.map((cond) {
                              final isSelected = _selectedCondition == cond;
                              final label = cond == 'Hypertension'
                                  ? lang.tr('hypertension')
                                  : lang.tr('diabetes');
                              final tagColor = cond == 'Hypertension'
                                  ? UIHelpers.secondaryAdaptive(context)
                                  : UIHelpers.primaryAdaptive(context);

                              return Expanded(
                                child: InkWell(
                                  onTap: () =>
                                      setState(() => _selectedCondition = cond),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    margin: const EdgeInsets.only(right: 6),
                                    padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? tagColor.withValues(alpha: 0.12)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isSelected
                                            ? tagColor
                                            : UIHelpers.inputBorderColor(
                                            context),
                                        width: isSelected ? 1.5 : 1.0,
                                      ),
                                    ),
                                    child: Text(
                                      label.toUpperCase(),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 10.5,
                                        color: isSelected
                                            ? tagColor
                                            : UIHelpers.textMuted(context),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // SAVE BUTTON
                    ElevatedButton(
                      onPressed:
                      _isSaving ? null : () => _saveMedication(lang),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        backgroundColor: UIHelpers.clinicalNavy,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                          : Text(
                        _isEditing
                            ? (isMalay
                            ? 'SIMPAN PERUBAHAN'
                            : 'SAVE CHANGES')
                            : (isMalay
                            ? 'SAHKAN & SIMPAN UBAT'
                            : 'SAVE MEDICATION'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),

                    if (_isEditing) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed:
                        _isSaving ? null : () => _deleteMedication(lang),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          side: BorderSide(
                              color: UIHelpers.dangerRed.withValues(alpha: 0.5),
                              width: 1.0),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          isMalay
                              ? 'PADAM UBAT & HENTIKAN PERINGATAN'
                              : 'REMOVE MEDICATION & STOP REMINDERS',
                          style: const TextStyle(
                            color: UIHelpers.dangerRed,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}