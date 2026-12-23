import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/user_model.dart';
import '../providers/language_provider.dart';
import '../services/auth_service.dart';
import '../utils/ui_helpers.dart';
import '../widgets/sugarbeat_logo.dart';

class RegisterScreen extends StatefulWidget {
  final VoidCallback? onToggleView;
  const RegisterScreen({super.key, this.onToggleView});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();
  final AuthService _authService = AuthService();

  DateTime? _selectedDob;
  String? _selectedGender;
  String? _selectedCondition;
  String? _selectedHtnStage;
  String? _selectedDmType;

  bool _obscurePassword = true;
  bool _dataConsent = false;
  DateTime? _dataConsentTimestamp;
  bool _clinicalDisclaimer = false;
  DateTime? _clinicalDisclaimerTimestamp;
  bool _isLoading = false;

  final List<String> _conditions = ['Hypertension', 'Diabetes', 'Both'];
  final List<String> _genders = ['Male', 'Female'];
  final List<String> _htnStages = ['Stage 1', 'Stage 2', 'Stage 3'];
  final List<String> _dmTypes = ['Type 1', 'Type 2', 'Gestational'];

  bool get _isGoogleProfileCompletion =>
      FirebaseAuth.instance.currentUser != null;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user?.displayName != null && user!.displayName!.isNotEmpty) {
      _nameController.text = user.displayName!;
    }
    if (user?.email != null && user!.email!.isNotEmpty) {
      _emailController.text = user.email!;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _weightController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  int? get _computedAge => UserModel.computeAge(_selectedDob);

  double? get _computedBmi {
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

  Future<void> _submitRegistration(LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final weight = double.tryParse(_weightController.text.trim());
    final height = double.tryParse(_heightController.text.trim());
    final age = _computedAge;

    if (name.isEmpty) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan nama penuh anda.'
            : 'Please enter your full name.',
      );
      return;
    }

    if (!_isGoogleProfileCompletion) {
      if (email.isEmpty || !email.contains('@')) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Sila masukkan alamat e-mel yang sah.'
              : 'Please enter a valid email address.',
        );
        return;
      }
      if (password.length < 8) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Kata laluan mestilah sekurang-kurangnya 8 aksara.'
              : 'Password must be at least 8 characters.',
        );
        return;
      }
    }

    if (_selectedDob == null || age == null || age < 18 || age > 120) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila pilih tarikh lahir yang sah (umur 18–120 tahun).'
            : 'Please select a valid date of birth (age 18–120).',
      );
      return;
    }

    if (_selectedGender == null) {
      UIHelpers.showError(
        context,
        isMalay ? 'Sila pilih jantina anda.' : 'Please select your gender.',
      );
      return;
    }

    if (weight == null || weight < 25 || weight > 300) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan berat yang sah (25–300 kg).'
            : 'Please enter a valid weight (25–300 kg).',
      );
      return;
    }

    if (height == null || height < 80 || height > 250) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan tinggi yang sah (80–250 cm).'
            : 'Please enter a valid height (80–250 cm).',
      );
      return;
    }

    if (_selectedCondition == null) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila pilih penyakit yang didiagnosis.'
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

    if (!_dataConsent || !_clinicalDisclaimer) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Anda mesti bersetuju dengan kedua-dua penyataan persetujuan.'
            : 'You must accept both consent statements to proceed.',
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final conditions = _selectedCondition == 'Both'
          ? ['Hypertension', 'Diabetes']
          : [_selectedCondition!];

      if (_isGoogleProfileCompletion) {
        await _authService.completeHealthProfile(
          name: name,
          dateOfBirth: _selectedDob!,
          gender: _selectedGender!,
          weight: weight,
          height: height,
          conditions: conditions,
          hypertensionStage: needsHtn ? _selectedHtnStage : null,
          diabetesType: needsDm ? _selectedDmType : null,
          dataConsentAccepted: _dataConsent,
          clinicalDisclaimerAccepted: _clinicalDisclaimer,
          dataConsentTimestamp: _dataConsentTimestamp ?? DateTime.now(),
          clinicalDisclaimerTimestamp:
          _clinicalDisclaimerTimestamp ?? DateTime.now(),
          consentTextVersion: AuthService.currentConsentVersion,
        );
      } else {
        await _authService.registerWithEmail(
          email: email,
          password: password,
          name: name,
          dateOfBirth: _selectedDob!,
          gender: _selectedGender!,
          weight: weight,
          height: height,
          conditions: conditions,
          hypertensionStage: needsHtn ? _selectedHtnStage : null,
          diabetesType: needsDm ? _selectedDmType : null,
          dataConsentAccepted: _dataConsent,
          clinicalDisclaimerAccepted: _clinicalDisclaimer,
          dataConsentTimestamp: _dataConsentTimestamp ?? DateTime.now(),
          clinicalDisclaimerTimestamp:
          _clinicalDisclaimerTimestamp ?? DateTime.now(),
          consentTextVersion: AuthService.currentConsentVersion,
        );

        if (!mounted) return;
        await _showVerificationSentDialog(email, isMalay);
        if (!mounted) return;
        _goToLogin();
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        String msg = e.message ?? 'Registration failed.';
        if (e.code == 'email-already-in-use') {
          msg = isMalay
              ? 'E-mel ini telah didaftarkan. Sila log masuk.'
              : 'This email is already registered. Please sign in.';
        } else if (e.code == 'weak-password') {
          msg = isMalay
              ? 'Kata laluan terlalu lemah (minimum 8 aksara).'
              : 'Password is too weak (minimum 8 characters).';
        }
        UIHelpers.showError(context, msg);
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Registration error: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showVerificationSentDialog(String email, bool isMalay) {
    final dark = UIHelpers.isDark(context);
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: dark ? const Color(0xFF14103B) : UIHelpers.cleanWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: UIHelpers.inputBorderColor(context)),
        ),
        title: Row(
          children: [
            const Icon(Icons.mark_email_read_outlined,
                color: UIHelpers.successGreen, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isMalay ? 'Sahkan E-mel Anda' : 'Verify Your Email',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: UIHelpers.textMain(context),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          isMalay
              ? 'Akaun berjaya dicipta! Pautan pengesahan telah dihantar ke $email.\n\nSila buka e-mel anda untuk mengesahkan akaun, kemudian log masuk semula menggunakan e-mel dan kata laluan anda.'
              : 'Account created! A verification link has been sent to $email.\n\nPlease verify your email first, then log back in using your email and password.',
          style: TextStyle(
            fontSize: 13,
            color: UIHelpers.textMuted(context),
            height: 1.45,
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
              dark ? UIHelpers.rosePink : UIHelpers.deepNavy,
              foregroundColor: UIHelpers.cleanWhite,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              isMalay ? 'Pergi ke Log Masuk' : 'Go to Log In',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  void _goToLogin() {
    if (widget.onToggleView != null) {
      widget.onToggleView!();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else if (FirebaseAuth.instance.currentUser != null) {
      _authService.signOut();
    }
  }

  InputDecoration _clinicalInputDecoration(
      BuildContext context, {
        required bool dark,
        String? hint,
        String? suffix,
        Widget? prefixIcon,
        Widget? suffixIcon,
      }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: UIHelpers.textMuted(context),
        fontSize: 13,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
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
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(
          color: dark ? UIHelpers.rosePink : UIHelpers.deepNavy,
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

    final bool showHtnStage =
        _selectedCondition == 'Hypertension' || _selectedCondition == 'Both';
    final bool showDmType =
        _selectedCondition == 'Diabetes' || _selectedCondition == 'Both';
    final age = _computedAge;
    final bmi = _computedBmi;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. HEADER WITH SUGARBEAT LOGO (app_icon.png)
            // =================================================================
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
                    onPressed: _goToLogin,
                  ),
                  const SizedBox(width: 4),
                  const SugarBeatLogo(size: 38, showWordmark: false),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isGoogleProfileCompletion
                              ? (isMalay
                              ? 'LENGKAPKAN PROFIL KESIHATAN'
                              : 'COMPLETE HEALTH PROFILE')
                              : lang.tr('create_account').toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: UIHelpers.headerFg(context),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lang.tr('tagline_register'),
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
                ],
              ),
            ),

            // =================================================================
            // 2. REGISTRATION & HEALTH PROFILE FORM
            // =================================================================
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // SECTION 1: ACCOUNT CREDENTIALS & BASIC DETAILS
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMalay
                                ? 'MAKLUMAT AKAUN & PENGGUNA'
                                : 'ACCOUNT & PATIENT DETAILS',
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
                              dark: dark,
                              hint: lang.tr('enter_name'),
                              prefixIcon: Icon(
                                Icons.person_outline_rounded,
                                size: 18,
                                color: UIHelpers.textMuted(context),
                              ),
                            ),
                          ),

                          if (!_isGoogleProfileCompletion) ...[
                            const SizedBox(height: 12),
                            Text(
                              lang.tr('email'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: UIHelpers.textMuted(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: _clinicalInputDecoration(
                                context,
                                dark: dark,
                                hint: lang.tr('enter_email'),
                                prefixIcon: Icon(
                                  Icons.email_outlined,
                                  size: 18,
                                  color: UIHelpers.textMuted(context),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              lang.tr('password'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: UIHelpers.textMuted(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: _clinicalInputDecoration(
                                context,
                                dark: dark,
                                hint: lang.tr('min_8_chars'),
                                prefixIcon: Icon(
                                  Icons.lock_outline_rounded,
                                  size: 18,
                                  color: UIHelpers.textMuted(context),
                                ),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 18,
                                    color: UIHelpers.textMuted(context),
                                  ),
                                  onPressed: () => setState(() =>
                                  _obscurePassword = !_obscurePassword),
                                ),
                              ),
                            ),
                          ],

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
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 12, horizontal: 10),
                                        decoration: BoxDecoration(
                                          color: UIHelpers.inputBg(context),
                                          borderRadius:
                                          BorderRadius.circular(8),
                                          border: Border.all(
                                              color: UIHelpers.inputBorderColor(
                                                  context)),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(Icons.calendar_today_outlined,
                                                size: 15,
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
                                                  fontSize: 13,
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
                                      dropdownColor: dark
                                          ? const Color(0xFF14103B)
                                          : UIHelpers.cleanWhite,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: UIHelpers.textMain(context),
                                      ),
                                      decoration: _clinicalInputDecoration(
                                        context,
                                        dark: dark,
                                        hint: lang.tr('select'),
                                      ),
                                      items: _genders
                                          .map((g) => DropdownMenuItem(
                                        value: g,
                                        child: Text(
                                          g == 'Male'
                                              ? lang.tr('male')
                                              : lang.tr('female'),
                                          overflow:
                                          TextOverflow.ellipsis,
                                        ),
                                      ))
                                          .toList(),
                                      onChanged: (val) =>
                                          setState(() => _selectedGender = val),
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

                    // SECTION 2: WEIGHT, HEIGHT & AUTO-CALCULATED AGE/BMI
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMalay
                                ? 'BERAT, TINGGI & KIRAAN BMI'
                                : 'BODY MEASUREMENTS & AUTO-BMI',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.primaryAdaptive(context),
                              letterSpacing: 0.4,
                            ),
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
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: UIHelpers.textMain(context),
                                      ),
                                      decoration: _clinicalInputDecoration(
                                        context,
                                        dark: dark,
                                        hint: '65',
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
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: UIHelpers.textMain(context),
                                      ),
                                      decoration: _clinicalInputDecoration(
                                        context,
                                        dark: dark,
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
                                color: UIHelpers.inputBg(context),
                                borderRadius: BorderRadius.circular(8),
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
                                      color: UIHelpers.secondaryAdaptive(
                                          context),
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

                    // SECTION 3: HEALTH CONDITION & STAGING
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMalay
                                ? 'PENYAKIT YANG DIDIAGNOSIS'
                                : 'DIAGNOSED HEALTH CONDITION',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.primaryAdaptive(context),
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: _conditions.map((cond) {
                              final isSelected = _selectedCondition == cond;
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
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 3),
                                    padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? UIHelpers.rosePink
                                          : UIHelpers.inputBg(context),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isSelected
                                            ? UIHelpers.rosePink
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
                                            ? UIHelpers.cleanWhite
                                            : UIHelpers.textMuted(context),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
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
                              dropdownColor: dark
                                  ? const Color(0xFF14103B)
                                  : UIHelpers.cleanWhite,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: _clinicalInputDecoration(
                                context,
                                dark: dark,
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
                              dropdownColor: dark
                                  ? const Color(0xFF14103B)
                                  : UIHelpers.cleanWhite,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: _clinicalInputDecoration(
                                context,
                                dark: dark,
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

                    // SECTION 4: MANDATORY CONSENTS
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isMalay
                                    ? 'PERSETUJUAN & PENAFIAN'
                                    : 'CONSENTS & DISCLAIMER',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: UIHelpers.primaryAdaptive(context),
                                  letterSpacing: 0.4,
                                ),
                              ),
                              Text(
                                AuthService.currentConsentVersion.toUpperCase(),
                                style: UIHelpers.clinicalMonoStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: UIHelpers.accentPurpleAdaptive(
                                      context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildConsentRow(
                            context,
                            lang.tr('consent_data'),
                            _dataConsent,
                                (val) => setState(() {
                              _dataConsent = val ?? false;
                              _dataConsentTimestamp =
                              _dataConsent ? DateTime.now() : null;
                            }),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Divider(
                              height: 1,
                              color: UIHelpers.inputBorderColor(context),
                            ),
                          ),
                          _buildConsentRow(
                            context,
                            lang.tr('consent_ai'),
                            _clinicalDisclaimer,
                                (val) => setState(() {
                              _clinicalDisclaimer = val ?? false;
                              _clinicalDisclaimerTimestamp =
                              _clinicalDisclaimer ? DateTime.now() : null;
                            }),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // CREATE ACCOUNT BUTTON
                    ElevatedButton(
                      onPressed:
                      _isLoading ? null : () => _submitRegistration(lang),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: dark
                            ? UIHelpers.rosePink
                            : UIHelpers.deepNavy,
                        foregroundColor: UIHelpers.cleanWhite,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          color: UIHelpers.cleanWhite,
                          strokeWidth: 2.2,
                        ),
                      )
                          : Text(
                        _isGoogleProfileCompletion
                            ? (isMalay
                            ? 'SIMPAN & TERUSKAN'
                            : 'SAVE PROFILE & CONTINUE')
                            : lang.tr('create_account').toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // ALREADY HAVE ACCOUNT? LOG IN
                    Center(
                      child: TextButton(
                        onPressed: _goToLogin,
                        child: Text.rich(
                          TextSpan(
                            text: isMalay
                                ? 'Sudah mempunyai akaun? '
                                : 'Already have an account? ',
                            style: TextStyle(
                              fontSize: 12,
                              color: UIHelpers.textMuted(context),
                              fontWeight: FontWeight.w600,
                            ),
                            children: [
                              TextSpan(
                                text: lang.tr('login'),
                                style: TextStyle(
                                  color: UIHelpers.secondaryAdaptive(context),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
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

  Widget _buildConsentRow(
      BuildContext context,
      String text,
      bool value,
      Function(bool?) onChanged,
      ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 20,
          width: 20,
          child: Checkbox(
            value: value,
            onChanged: onChanged,
            activeColor: UIHelpers.successGreen,
            side: BorderSide(
              color: UIHelpers.inputBorderColor(context),
              width: 1.5,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              color: UIHelpers.textMain(context),
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}