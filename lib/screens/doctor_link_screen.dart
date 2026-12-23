import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/doctor_link_service.dart';
import '../utils/ui_helpers.dart';

class DoctorLinkScreen extends StatefulWidget {
  const DoctorLinkScreen({super.key});

  @override
  State<DoctorLinkScreen> createState() => _DoctorLinkScreenState();
}

class _DoctorLinkScreenState extends State<DoctorLinkScreen> {
  final _codeController = TextEditingController();
  final DoctorLinkService _linkService = DoctorLinkService();

  DoctorProfile? _verifiedDoctor;
  bool _shareConsent = false;
  bool _isSearching = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verifyDoctorCode(LanguageProvider lang,
      [String? overrideCode]) async {
    final isMalay = lang.isMalay;
    final raw = overrideCode ?? _codeController.text.trim();
    final normalized = DoctorLinkService.normalizeDoctorCode(raw);

    if (normalized.isEmpty) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan atau imbas Kod Doktor.'
            : 'Please enter or scan a Doctor Code.',
      );
      return;
    }

    setState(() {
      _codeController.text = normalized;
      _isSearching = true;
      _verifiedDoctor = null;
      _shareConsent = false;
    });

    try {
      final doctor = await _linkService.lookupDoctorByCode(normalized);
      if (!mounted) return;
      if (doctor == null) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Kod Doktor tidak dijumpai. Sila semak dan cuba lagi.'
              : 'Doctor Code not found. Please check and try again.',
        );
      } else {
        setState(() => _verifiedDoctor = doctor);
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Tidak dapat mengesahkan doktor: $e'
              : 'Unable to verify doctor: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _openQrScanner(LanguageProvider lang) async {
    final scanned = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black,
      builder: (_) => _QrScannerSheet(isMalay: lang.isMalay),
    );

    if (scanned != null && scanned.isNotEmpty && mounted) {
      await _verifyDoctorCode(lang, scanned);
    }
  }

  Future<void> _confirmAndLink(LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    if (_verifiedDoctor == null) return;

    if (!_shareConsent) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila tandakan persetujuan perkongsian data terlebih dahulu.'
            : 'Please accept the data sharing consent first.',
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await _linkService.linkToDoctor(
        doctor: _verifiedDoctor!,
        shareConsentAccepted: _shareConsent,
      );
      if (!mounted) return;
      UIHelpers.showSuccess(
        context,
        isMalay
            ? 'Berjaya dipautkan ke ${_verifiedDoctor!.fullName}.'
            : 'Clinical link authorized with ${_verifiedDoctor!.fullName}.',
      );
      setState(() {
        _verifiedDoctor = null;
        _codeController.clear();
        _shareConsent = false;
      });
    } catch (e) {
      if (mounted) UIHelpers.showError(context, 'Failed to link doctor: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _confirmAndUnlink(
      LanguageProvider lang, UserProvider userProv) async {
    final isMalay = lang.isMalay;
    final confirm = await UIHelpers.showConfirmationDialog(
      context,
      title: lang.tr('unlink_doctor'),
      content: lang.tr('unlink_confirm'),
    );
    if (confirm != true) return;

    setState(() => _isSubmitting = true);
    try {
      await _linkService.unlinkDoctor(
        currentDoctorId: userProv.linkedDoctorId,
      );
      if (!mounted) return;
      UIHelpers.showSuccess(
        context,
        isMalay
            ? 'Doktor dinyahpautkan. Akses telah dihentikan serta-merta.'
            : 'Doctor unlinked. Access revoked immediately.',
      );
    } catch (e) {
      if (mounted) UIHelpers.showError(context, 'Failed to unlink: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;
    final userModel = userProv.user;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. LIGHT BLUE CLINICAL HEADER BAR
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
                right: 14.0,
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
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                isMalay
                                    ? 'PAUTAN DOKTOR KLINIK'
                                    : 'ATTENDING PHYSICIAN LINK',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: UIHelpers.headerFg(context),
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            UIHelpers.buildClinicalBadge(
                              text: userProv.hasLinkedDoctor ? 'LINKED' : 'UNLINKED',
                              color: userProv.hasLinkedDoctor
                                  ? UIHelpers.successGreen
                                  : UIHelpers.textLight,
                              fontSize: 8.5,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isMalay
                              ? 'Perkongsian Rekod Kesihatan Baca-Sahaja'
                              : 'Authorized Read-Only Clinical Data Sharing',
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
            // 2. WORKSPACE
            // =================================================================
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (userProv.hasLinkedDoctor && userModel != null) ...[
                      // ACTIVE LINKED PHYSICIAN PANEL
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: UIHelpers.clinicalCardDecoration(
                          context,
                          borderColor: UIHelpers.successGreen.withValues(alpha: 0.45),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isMalay
                                      ? 'DOKTOR DIPAUTKAN AKTIF'
                                      : 'ACTIVE CLINICIAN AUTHORIZATION',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: UIHelpers.successGreen,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                UIHelpers.buildClinicalBadge(
                                  text: 'ACTIVE',
                                  color: UIHelpers.successGreen,
                                  fontSize: 9,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              userModel.linkedDoctorName ?? 'Doctor',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: UIHelpers.textMain(context),
                              ),
                            ),
                            const SizedBox(height: 10),
                            _buildMetadataRow(
                              Icons.local_hospital_outlined,
                              lang.tr('clinic_hospital'),
                              userModel.linkedClinicName ?? '-',
                            ),
                            const SizedBox(height: 6),
                            _buildMetadataRow(
                              Icons.badge_outlined,
                              lang.tr('doctor_code'),
                              userModel.linkedDoctorCode ?? '-',
                              isMono: true,
                            ),
                            if (userModel.doctorShareConsentTimestamp != null) ...[
                              const SizedBox(height: 6),
                              _buildMetadataRow(
                                Icons.schedule_outlined,
                                isMalay ? 'Tarikh Persetujuan' : 'Authorized On',
                                DateFormat('dd MMM yyyy, HH:mm').format(
                                    userModel.doctorShareConsentTimestamp!),
                                isMono: true,
                              ),
                            ],
                            const SizedBox(height: 14),
                            _buildSharedDataScopeBox(lang, dark),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: _isSubmitting
                                  ? null
                                  : () => _confirmAndUnlink(lang, userProv),
                              icon: const Icon(Icons.link_off_rounded,
                                  size: 16, color: UIHelpers.dangerRed),
                              label: Text(
                                isMalay
                                    ? 'NYAHPAUT DOKTOR & HENTIKAN AKSES'
                                    : 'UNLINK DOCTOR & REVOKE ACCESS',
                                style: const TextStyle(
                                  color: UIHelpers.dangerRed,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(44),
                                side: BorderSide(
                                    color: UIHelpers.dangerRed.withValues(alpha: 0.5)),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      // ENTER OR SCAN DOCTOR CODE PANEL
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: UIHelpers.clinicalCardDecoration(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              isMalay
                                  ? 'SAHKAN KOD PENGAMAL PERUBATAN'
                                  : 'VERIFY PRACTITIONER CREDENTIALS',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: UIHelpers.primaryAdaptive(context),
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _codeController,
                              textCapitalization: TextCapitalization.characters,
                              style: UIHelpers.clinicalMonoStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: UIHelpers.textMain(context),
                              ),
                              decoration: InputDecoration(
                                hintText: lang.tr('enter_doctor_code'),
                                hintStyle: TextStyle(
                                  fontWeight: FontWeight.normal,
                                  fontSize: 13,
                                  color: UIHelpers.textMuted(context),
                                ),
                                prefixIcon: Icon(Icons.qr_code_2_rounded,
                                    color: UIHelpers.primaryAdaptive(context),
                                    size: 20),
                                filled: true,
                                fillColor: UIHelpers.inputBg(context),
                                contentPadding: const EdgeInsets.symmetric(
                                    vertical: 12, horizontal: 12),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  borderSide: BorderSide(
                                      color: UIHelpers.inputBorderColor(context)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  borderSide: BorderSide(
                                      color: UIHelpers.inputBorderColor(context)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius:
                                  const BorderRadius.all(Radius.circular(6)),
                                  borderSide: BorderSide(
                                      color: UIHelpers.secondaryAdaptive(context),
                                      width: 1.5),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _isSearching
                                        ? null
                                        : () => _openQrScanner(lang),
                                    icon: Icon(
                                        Icons.qr_code_scanner_rounded,
                                        size: 16,
                                        color:
                                            UIHelpers.primaryAdaptive(context)),
                                    label: Text(
                                      lang.tr('scan_qr_code').toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color:
                                            UIHelpers.primaryAdaptive(context),
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      side: BorderSide(
                                          color: UIHelpers.primaryAdaptive(
                                              context)),
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(6)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: _isSearching
                                        ? null
                                        : () => _verifyDoctorCode(lang),
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      backgroundColor: UIHelpers.clinicalNavy,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(6)),
                                    ),
                                    child: _isSearching
                                        ? const SizedBox(
                                      height: 16,
                                      width: 16,
                                      child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2),
                                    )
                                        : Text(
                                      lang.tr('verify_code').toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // VERIFIED PRACTITIONER PREVIEW & DATA SHARING CONSENT
                      if (_verifiedDoctor != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: UIHelpers.clinicalCardDecoration(
                            context,
                            borderColor: UIHelpers.secondaryAdaptive(context)
                                .withValues(alpha: 0.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    isMalay
                                        ? 'PENGAMAL DISAHKAN'
                                        : 'VERIFIED CLINICIAN',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: UIHelpers.primaryAdaptive(context),
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  UIHelpers.buildClinicalBadge(
                                    text: 'VERIFIED',
                                    color: UIHelpers.successGreen,
                                    fontSize: 8.5,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _verifiedDoctor!.fullName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: UIHelpers.textMain(context),
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildMetadataRow(
                                Icons.local_hospital_outlined,
                                lang.tr('clinic_hospital'),
                                _verifiedDoctor!.clinicName,
                              ),
                              if (_verifiedDoctor!.mmcNumber.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                _buildMetadataRow(
                                  Icons.verified_outlined,
                                  'MMC Registration',
                                  _verifiedDoctor!.mmcNumber,
                                  isMono: true,
                                ),
                              ],
                              const SizedBox(height: 12),
                              _buildSharedDataScopeBox(lang, dark),
                              const SizedBox(height: 12),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: Checkbox(
                                      value: _shareConsent,
                                      onChanged: (val) => setState(
                                              () => _shareConsent = val ?? false),
                                      activeColor: UIHelpers.successGreen,
                                      side: BorderSide(
                                        color: UIHelpers.inputBorderColor(context),
                                        width: 1.5,
                                      ),
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(4)),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      lang.tr('doctor_share_consent'),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: UIHelpers.textMain(context),
                                        height: 1.4,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _isSubmitting
                                    ? null
                                    : () => _confirmAndLink(lang),
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(46),
                                  backgroundColor: UIHelpers.successGreen,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6)),
                                ),
                                child: _isSubmitting
                                    ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2),
                                )
                                    : Text(
                                  isMalay
                                      ? 'SAHKAN & PAUTKAN DOKTOR'
                                      : 'AUTHORIZE & LINK PHYSICIAN',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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

  Widget _buildMetadataRow(IconData icon, String label, String value,
      {bool isMono = false}) {
    return Row(
      children: [
        Icon(icon, size: 15, color: UIHelpers.textMuted(context)),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 11.5,
            color: UIHelpers.textMuted(context),
            fontWeight: FontWeight.w600,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: isMono
                ? UIHelpers.clinicalMonoStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: UIHelpers.textMain(context),
            )
                : TextStyle(
              fontSize: 12,
              color: UIHelpers.textMain(context),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSharedDataScopeBox(LanguageProvider lang, bool dark) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: UIHelpers.inputBorderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            lang.tr('data_shared_list').toUpperCase(),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              color: UIHelpers.textMain(context),
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${lang.tr('share_item_profile')}\n'
                '${lang.tr('share_item_readings')}\n'
                '${lang.tr('share_item_meds')}\n'
                '${lang.tr('share_item_alerts')}',
            style: TextStyle(
              fontSize: 11,
              color: UIHelpers.textMuted(context),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _QrScannerSheet extends StatefulWidget {
  final bool isMalay;
  const _QrScannerSheet({required this.isMalay});

  @override
  State<_QrScannerSheet> createState() => _QrScannerSheetState();
}

class _QrScannerSheetState extends State<_QrScannerSheet> {
  final MobileScannerController _controller = MobileScannerController();
  bool _hasScanned = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (BarcodeCapture capture) {
              if (_hasScanned) return;
              for (final barcode in capture.barcodes) {
                final val = barcode.rawValue;
                if (val != null && val.trim().isNotEmpty) {
                  _hasScanned = true;
                  Navigator.pop(context, val.trim());
                  break;
                }
              }
            },
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      widget.isMalay
                          ? 'IMBAS KOD QR DOKTOR'
                          : 'SCAN CLINICIAN QR CODE',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.flash_on_rounded, color: Colors.white),
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    onPressed: () => _controller.toggleTorch(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}