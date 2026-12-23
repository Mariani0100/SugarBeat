import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/user_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/auth_service.dart';
import '../utils/ui_helpers.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final AuthService _authService = AuthService();

  final _nameController = TextEditingController();
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();

  DateTime? _selectedDob;
  int? _legacyAge;
  String? _selectedGender;
  String? _selectedCondition; // 'Hypertension', 'Diabetes', 'Both'
  String? _selectedHtnStage;
  String? _selectedDmType;

  bool _initialized = false;
  bool _isSaving = false;

  final List<String> _htnStages = ['Stage 1', 'Stage 2', 'Stage 3'];
  final List<String> _dmTypes = ['Type 1', 'Type 2', 'Gestational'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final model = context.read<UserProvider>().user;
    if (model != null) {
      _nameController.text = model.userName;
      _selectedDob = model.dateOfBirth;
      _legacyAge = model.userAge;
      _weightController.text = model.userWeight?.toString() ?? '';
      _heightController.text = model.userHeight?.toString() ?? '';
      _selectedGender =
      (model.userGender == 'Male' || model.userGender == 'Female')
          ? model.userGender
          : null;

      if (model.isBothActive) {
        _selectedCondition = 'Both';
      } else if (model.isHypertensionActive) {
        _selectedCondition = 'Hypertension';
      } else if (model.isDiabetesActive) {
        _selectedCondition = 'Diabetes';
      }

      _selectedHtnStage = _htnStages.contains(model.hypertensionStage)
          ? model.hypertensionStage
          : null;
      _selectedDmType =
      _dmTypes.contains(model.diabetesType) ? model.diabetesType : null;
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _weightController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  int? get _displayAge => UserModel.computeAge(_selectedDob) ?? _legacyAge;

  double? get _displayBmi {
    final w = double.tryParse(_weightController.text.trim());
    final h = double.tryParse(_heightController.text.trim());
    return UserModel.computeBmi(w, h);
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDob ?? DateTime(1980, 1, 1),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null) {
      setState(() => _selectedDob = picked);
    }
  }

  String _htnStageLabel(String stage, LanguageProvider lang) {
    switch (stage) {
      case 'Stage 1':
        return lang.tr('htn_stage_1');
      case 'Stage 2':
        return lang.tr('htn_stage_2');
      case 'Stage 3':
        return lang.tr('htn_stage_3');
      default:
        return stage;
    }
  }

  String _dmTypeLabel(String type, LanguageProvider lang) {
    switch (type) {
      case 'Type 1':
        return lang.tr('dm_type_1');
      case 'Type 2':
        return lang.tr('dm_type_2');
      case 'Gestational':
        return lang.tr('dm_gestational');
      default:
        return type;
    }
  }

  Future<void> _saveProfile(LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      UIHelpers.showError(
        context,
        isMalay ? 'Nama penuh diperlukan.' : 'Full Name is required.',
      );
      return;
    }

    if (_selectedDob != null) {
      final age = UserModel.computeAge(_selectedDob);
      if (age == null || age < 18 || age > 120) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Umur mestilah antara 18–120 tahun.'
              : 'Age must be between 18–120 years.',
        );
        return;
      }
    }

    final weightText = _weightController.text.trim();
    final heightText = _heightController.text.trim();
    final weight = weightText.isEmpty ? null : double.tryParse(weightText);
    final height = heightText.isEmpty ? null : double.tryParse(heightText);

    if (weightText.isNotEmpty &&
        (weight == null || weight < 25 || weight > 300)) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Berat mestilah antara 25–300 kg.'
            : 'Weight must be between 25–300 kg.',
      );
      return;
    }

    if (heightText.isNotEmpty &&
        (height == null || height < 80 || height > 250)) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Tinggi mestilah antara 80–250 cm.'
            : 'Height must be between 80–250 cm.',
      );
      return;
    }

    if (_selectedCondition == null) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila pilih penyakit anda.'
            : 'Please select your diagnosed condition.',
      );
      return;
    }

    final bool needsHtn =
        _selectedCondition == 'Hypertension' || _selectedCondition == 'Both';
    final bool needsDm =
        _selectedCondition == 'Diabetes' || _selectedCondition == 'Both';

    if (needsHtn && _selectedHtnStage == null) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila pilih tahap hipertensi anda.'
            : 'Please select your hypertension stage.',
      );
      return;
    }

    if (needsDm && _selectedDmType == null) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila pilih jenis diabetes anda.'
            : 'Please select your diabetes type.',
      );
      return;
    }

    setState(() => _isSaving = true);

    final List<String> dbConditions = _selectedCondition == 'Both'
        ? ['Hypertension', 'Diabetes']
        : [_selectedCondition!];

    try {
      await _authService.updateProfile(
        name: name,
        dateOfBirth: _selectedDob,
        gender: _selectedGender,
        weight: weight,
        height: height,
        conditions: dbConditions,
        hypertensionStage: needsHtn ? _selectedHtnStage : null,
        diabetesType: needsDm ? _selectedDmType : null,
      );

      if (!mounted) return;
      await context.read<UserProvider>().refreshUser();
      if (!mounted) return;

      Navigator.pop(context, true);
      UIHelpers.showSuccess(
        context,
        isMalay
            ? 'Profil berjaya dikemas kini'
            : 'Update profile successfully',
      );
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Failed to save profile: $e');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _clinicalInputDecoration(
      BuildContext context, {
        String? hint,
        String? suffix,
      }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: UIHelpers.textMuted(context),
        fontSize: 13,
      ),
      suffixText: suffix,
      suffixStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: UIHelpers.textMuted(context),
      ),
      filled: true,
      fillColor: UIHelpers.inputBg(context),
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        borderSide: BorderSide(
          color: UIHelpers.secondaryAdaptive(context),
          width: 1.5,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final age = _displayAge;
    final bmi = _displayBmi;
    final bool showHtnStage =
        _selectedCondition == 'Hypertension' || _selectedCondition == 'Both';
    final bool showDmType =
        _selectedCondition == 'Diabetes' || _selectedCondition == 'Both';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // HEADER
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
                          isMalay ? 'SUNTING PROFIL' : 'EDIT PROFILE',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: UIHelpers.headerFg(context),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isMalay
                              ? 'Kemas kini maklumat peribadi & diagnosis anda'
                              : 'Update your personal details & health condition',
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

            // EDIT FORM
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // DEMOGRAPHICS & BODY MEASUREMENTS
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMalay
                                ? 'DEMOGRAFI & ANTROPOMETRI'
                                : 'DEMOGRAPHICS & MEASUREMENTS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.primaryAdaptive(context),
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 12),

                          Text(
                            lang.tr('full_name'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: UIHelpers.textMuted(context),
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
                              hint: lang.tr('enter_name'),
                            ),
                          ),
                          const SizedBox(height: 12),

                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lang.tr('date_of_birth'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: UIHelpers.textMuted(context),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    InkWell(
                                      onTap: _pickDateOfBirth,
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 12, horizontal: 10),
                                        decoration: BoxDecoration(
                                          color: UIHelpers.inputBg(context),
                                          borderRadius:
                                          BorderRadius.circular(6),
                                          border: Border.all(
                                              color: UIHelpers.inputBorderColor(
                                                  context)),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(Icons.calendar_today_outlined,
                                                size: 14,
                                                color: UIHelpers.textMuted(
                                                    context)),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _selectedDob != null
                                                    ? DateFormat('dd MMM yyyy')
                                                    .format(_selectedDob!)
                                                    : lang.tr('select_dob'),
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                UIHelpers.clinicalMonoStyle(
                                                  fontSize: 12.5,
                                                  fontWeight:
                                                  _selectedDob != null
                                                      ? FontWeight.w800
                                                      : FontWeight.w500,
                                                  color: _selectedDob != null
                                                      ? UIHelpers.textMain(
                                                      context)
                                                      : UIHelpers.textMuted(
                                                      context),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lang.tr('gender'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: UIHelpers.textMuted(context),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    DropdownButtonFormField<String>(
                                      value: _selectedGender,
                                      isExpanded: true,
                                      dropdownColor: UIHelpers.cardBg(context),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: UIHelpers.textMain(context),
                                      ),
                                      decoration: _clinicalInputDecoration(
                                        context,
                                        hint: lang.tr('select'),
                                      ),
                                      items: [
                                        DropdownMenuItem(
                                          value: 'Male',
                                          child: Text(lang.tr('male'),
                                              overflow: TextOverflow.ellipsis),
                                        ),
                                        DropdownMenuItem(
                                          value: 'Female',
                                          child: Text(lang.tr('female'),
                                              overflow: TextOverflow.ellipsis),
                                        ),
                                      ],
                                      onChanged: (val) =>
                                          setState(() => _selectedGender = val),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lang.tr('weight_kg'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: UIHelpers.textMuted(context),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _weightController,
                                      keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                      onChanged: (_) => setState(() {}),
                                      style: UIHelpers.clinicalMonoStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: UIHelpers.textMain(context),
                                      ),
                                      decoration: _clinicalInputDecoration(
                                        context,
                                        hint: '68',
                                        suffix: 'kg',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lang.tr('height_cm'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: UIHelpers.textMuted(context),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _heightController,
                                      keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                      onChanged: (_) => setState(() {}),
                                      style: UIHelpers.clinicalMonoStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: UIHelpers.textMain(context),
                                      ),
                                      decoration: _clinicalInputDecoration(
                                        context,
                                        hint: '165',
                                        suffix: 'cm',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          if (age != null || bmi != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: dark
                                    ? const Color(0xFF1B164A)
                                    : UIHelpers.lightBlueCanvas,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                    color: UIHelpers.inputBorderColor(context)),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                MainAxisAlignment.spaceAround,
                                children: [
                                  Text(
                                    '${lang.tr('age').toUpperCase()}: ${age ?? '--'} ${lang.tr('years_old').toUpperCase()}',
                                    style: UIHelpers.clinicalMonoStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: UIHelpers.textMain(context),
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 14,
                                    color: UIHelpers.inputBorderColor(context),
                                  ),
                                  Text(
                                    'BMI: ${bmi != null ? bmi.toStringAsFixed(1) : '--'} kg/m²',
                                    style: UIHelpers.clinicalMonoStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: UIHelpers.secondaryAdaptive(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // DIAGNOSTIC PROFILE
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMalay
                                ? 'PENYAKIT YANG DIDIAGNOSIS'
                                : 'DIAGNOSED CONDITION',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.primaryAdaptive(context),
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children:
                            ['Hypertension', 'Diabetes', 'Both'].map((cond) {
                              final isSelected = _selectedCondition == cond;
                              final activeColor = cond == 'Hypertension'
                                  ? UIHelpers.secondaryAdaptive(context)
                                  : (cond == 'Diabetes'
                                  ? UIHelpers.accentPurpleAdaptive(context)
                                  : UIHelpers.primaryAdaptive(context));
                              final label = cond == 'Hypertension'
                                  ? lang.tr('hypertension')
                                  : (cond == 'Diabetes'
                                  ? lang.tr('diabetes')
                                  : lang.tr('both'));
                              return Expanded(
                                child: InkWell(
                                  onTap: () => setState(() {
                                    _selectedCondition = cond;
                                    if (cond == 'Hypertension') {
                                      _selectedDmType = null;
                                    }
                                    if (cond == 'Diabetes') {
                                      _selectedHtnStage = null;
                                    }
                                  }),
                                  borderRadius: BorderRadius.circular(5),
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 3),
                                    padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? activeColor
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: isSelected
                                            ? activeColor
                                            : UIHelpers.inputBorderColor(
                                            context),
                                      ),
                                    ),
                                    child: Text(
                                      label.toUpperCase(),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 10,
                                        color: isSelected
                                            ? Colors.white
                                            : UIHelpers.textMuted(context),
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            lang.tr('condition_change_note'),
                            style: TextStyle(
                              fontSize: 10,
                              color: UIHelpers.textMuted(context),
                              height: 1.35,
                            ),
                          ),
                          if (showHtnStage) ...[
                            const SizedBox(height: 12),
                            Text(
                              lang.tr('hypertension_stage'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: UIHelpers.textMuted(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: _selectedHtnStage,
                              isExpanded: true,
                              dropdownColor: UIHelpers.cardBg(context),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: _clinicalInputDecoration(
                                context,
                                hint: lang.tr('select_htn_stage'),
                              ),
                              items: _htnStages
                                  .map((s) => DropdownMenuItem(
                                value: s,
                                child: Text(_htnStageLabel(s, lang)),
                              ))
                                  .toList(),
                              onChanged: (val) =>
                                  setState(() => _selectedHtnStage = val),
                            ),
                          ],
                          if (showDmType) ...[
                            const SizedBox(height: 12),
                            Text(
                              lang.tr('diabetes_type'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: UIHelpers.textMuted(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              value: _selectedDmType,
                              isExpanded: true,
                              dropdownColor: UIHelpers.cardBg(context),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: _clinicalInputDecoration(
                                context,
                                hint: lang.tr('select_dm_type'),
                              ),
                              items: _dmTypes
                                  .map((t) => DropdownMenuItem(
                                value: t,
                                child: Text(_dmTypeLabel(t, lang)),
                              ))
                                  .toList(),
                              onChanged: (val) =>
                                  setState(() => _selectedDmType = val),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xFF1B164A)
                            : UIHelpers.lightBlueCanvas,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: UIHelpers.inputBorderColor(context)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.lock_outline_rounded,
                              size: 14, color: UIHelpers.textMuted(context)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              lang.tr('fixed_thresholds_note'),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: UIHelpers.textMuted(context),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // SAVE BUTTON
                    ElevatedButton(
                      onPressed:
                      _isSaving ? null : () => _saveProfile(lang),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: UIHelpers.clinicalNavy,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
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
                        lang.tr('save_changes').toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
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