import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/medication_model.dart';
import '../providers/language_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/user_provider.dart';
import '../services/auth_service.dart';
import '../services/medication_service.dart';
import '../utils/ui_helpers.dart';
import 'doctor_link_screen.dart';
import 'edit_profile_screen.dart';
import 'emergency_contacts_screen.dart';
import 'medications_screen.dart';
import 'notification_settings_screen.dart';
import 'reading_history_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  final MedicationService _medService = MedicationService();
  bool _isSavingPhoto = false;

  String _bmiCategory(double? bmi, bool isMalay) {
    if (bmi == null) return '--';
    if (bmi < 18.5) return isMalay ? 'Kurang Berat' : 'Underweight';
    if (bmi < 23.0) return 'Normal';
    if (bmi < 27.5) return isMalay ? 'Berlebihan' : 'Overweight';
    return isMalay ? 'Obes' : 'Obese';
  }

  Future<void> _persistProfilePicture(
      String newUrl, LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    if (mounted) setState(() => _isSavingPhoto = true);

    try {
      await _authService.updateProfilePicture(newUrl);
      if (mounted) {
        await context.read<UserProvider>().refreshUser();
      }
      if (mounted) {
        UIHelpers.showSuccess(
          context,
          newUrl.isEmpty
              ? (isMalay
              ? 'Gambar profil telah dipadam.'
              : 'Profile picture removed.')
              : (isMalay
              ? 'Gambar profil berjaya disimpan.'
              : 'Profile picture saved.'),
        );
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Gagal menyimpan gambar profil: $e'
              : 'Failed to save profile picture: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingPhoto = false);
    }
  }

  Future<void> _pickAndSaveImage(
      ImageSource source,
      BuildContext dialogCtx,
      LanguageProvider lang,
      ) async {
    final isMalay = lang.isMalay;
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: source,
        maxWidth: 320,
        maxHeight: 320,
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
                : 'Image is too large. Please pick a smaller photo.',
          );
        }
        return;
      }

      final dataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (dialogCtx.mounted) Navigator.pop(dialogCtx);
      await _persistProfilePicture(dataUri, lang);
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Could not pick image: $e');
      }
    }
  }

  void _showPhotoOptionsDialog(LanguageProvider lang, String? currentUrl) {
    final isMalay = lang.isMalay;
    final hasPhoto = currentUrl != null && currentUrl.isNotEmpty;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: UIHelpers.cardBg(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: UIHelpers.inputBorderColor(context)),
        ),
        title: Text(
          lang.tr('profile_picture'),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: UIHelpers.textMain(context),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: () =>
                  _pickAndSaveImage(ImageSource.gallery, ctx, lang),
              icon: const Icon(Icons.photo_library_outlined, size: 17),
              label: Text(
                isMalay ? 'Pilih daripada Galeri' : 'Choose from gallery',
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: UIHelpers.clinicalNavy,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  _pickAndSaveImage(ImageSource.camera, ctx, lang),
              icon: Icon(Icons.photo_camera_outlined,
                  size: 17, color: UIHelpers.primaryAdaptive(ctx)),
              label: Text(
                isMalay ? 'Ambil Gambar Kamera' : 'Take photo with camera',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: UIHelpers.primaryAdaptive(ctx),
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                side: BorderSide(color: UIHelpers.primaryAdaptive(ctx)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
            ),
            if (hasPhoto) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: () async {
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _persistProfilePicture('', lang);
                },
                child: Text(
                  isMalay ? 'Padam Gambar' : 'Remove Photo',
                  style: const TextStyle(
                    color: UIHelpers.dangerRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              lang.tr('cancel'),
              style: TextStyle(color: UIHelpers.textMuted(context)),
            ),
          ),
        ],
      ),
    );
  }

  // FIXED: backgroundColor is transparent so inner Container reacts live to Dark/Light toggle
  void _showAppSettingsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer2<LanguageProvider, ThemeProvider>(
          builder: (context, lang, theme, _) {
            final isMalay = lang.isMalay;
            final dark = theme.isDarkMode;
            final sheetBg = dark ? const Color(0xFF14103B) : Colors.white;
            final tileBg = dark ? const Color(0xFF1B164A) : const Color(0xFFF3F4F8);
            final borderColor = dark ? const Color(0xFF251E5E) : const Color(0xFFE6E8F0);
            final mainText = dark ? const Color(0xFFFFFFFF) : UIHelpers.textDark;
            final subText = dark ? const Color(0xFFA9A4CC) : UIHelpers.textLight;

            return Container(
              decoration: BoxDecoration(
                color: sheetBg,
                borderRadius:
                const BorderRadius.vertical(top: Radius.circular(22)),
                border: Border(
                  top: BorderSide(color: borderColor, width: 1.0),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                    const SizedBox(height: 16),
                    Text(
                      lang.tr('app_settings'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: mainText,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Language Switch
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: tileBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.translate_rounded,
                              color: UIHelpers.primaryAdaptive(context),
                              size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lang.tr('language'),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: mainText,
                                  ),
                                ),
                                Text(
                                  isMalay
                                      ? 'Bahasa Melayu (BM)'
                                      : 'English (EN)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: subText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: isMalay,
                            onChanged: (val) => lang.toggleLanguage(val),
                            activeColor: Colors.white,
                            activeTrackColor: dark
                                ? UIHelpers.rosePink
                                : UIHelpers.deepNavy,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Theme / Dark Mode Switch
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: tileBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            dark
                                ? Icons.dark_mode_rounded
                                : Icons.light_mode_rounded,
                            color: UIHelpers.primaryAdaptive(context),
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lang.tr('dark_mode'),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: mainText,
                                  ),
                                ),
                                Text(
                                  lang.tr('dark_mode_sub'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: subText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: dark,
                            onChanged: (val) => theme.toggleTheme(val),
                            activeColor: Colors.white,
                            activeTrackColor: dark
                                ? UIHelpers.rosePink
                                : UIHelpers.deepNavy,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showChangePasswordDialog(LanguageProvider lang) {
    final isMalay = lang.isMalay;
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: UIHelpers.cardBg(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: UIHelpers.inputBorderColor(context)),
        ),
        title: Text(
          isMalay ? 'Tukar Kata Laluan' : 'Change Password',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: UIHelpers.textMain(context),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: currentCtrl,
              obscureText: true,
              decoration: InputDecoration(
                hintText: isMalay ? 'Kata laluan semasa' : 'Current password',
                filled: true,
                fillColor: UIHelpers.inputBg(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                  BorderSide(color: UIHelpers.inputBorderColor(context)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: newCtrl,
              obscureText: true,
              decoration: InputDecoration(
                hintText: isMalay ? 'Kata laluan baharu' : 'New password',
                filled: true,
                fillColor: UIHelpers.inputBg(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                  BorderSide(color: UIHelpers.inputBorderColor(context)),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(lang.tr('cancel'),
                style: TextStyle(color: UIHelpers.textMuted(context))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: UIHelpers.clinicalNavy,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              if (newCtrl.text.trim().length < 8) {
                UIHelpers.showError(
                  context,
                  isMalay
                      ? 'Kata laluan mestilah sekurang-kurangnya 8 aksara.'
                      : 'Password must be at least 8 characters.',
                );
                return;
              }
              try {
                await _authService.updatePassword(
                  currentPassword: currentCtrl.text,
                  newPassword: newCtrl.text.trim(),
                );
                if (mounted) {
                  Navigator.pop(ctx);
                  UIHelpers.showSuccess(
                    context,
                    isMalay
                        ? 'Kata laluan berjaya dikemas kini.'
                        : 'Password updated successfully.',
                  );
                }
              } catch (e) {
                if (mounted) UIHelpers.showError(context, '$e');
              }
            },
            child: Text(lang.tr('confirm')),
          ),
        ],
      ),
    );
  }

  Widget _buildCenteredAvatar(String? url, String initial) {
    Widget inner;
    if (url != null && url.isNotEmpty) {
      if (url.startsWith('data:image')) {
        try {
          final bytes = base64Decode(url.split(',').last);
          inner = ClipOval(
            child: Image.memory(
              bytes,
              width: 84,
              height: 84,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _initialCircle(initial),
            ),
          );
        } catch (_) {
          inner = _initialCircle(initial);
        }
      } else {
        inner = ClipOval(
          child: Image.network(
            url,
            width: 84,
            height: 84,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _initialCircle(initial),
          ),
        );
      }
    } else {
      inner = _initialCircle(initial);
    }

    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: UIHelpers.secondaryAdaptive(context).withValues(alpha: 0.35),
          width: 2.5,
        ),
      ),
      child: Center(child: inner),
    );
  }

  Widget _initialCircle(String initial) {
    return Container(
      width: 84,
      height: 84,
      decoration: const BoxDecoration(
        color: UIHelpers.deepNavy,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final isMalay = lang.isMalay;
    final dark = UIHelpers.isDark(context);

    final userModel = userProv.user;
    final String displayName = (userModel?.userName.isNotEmpty ?? false)
        ? userModel!.userName
        : (FirebaseAuth.instance.currentUser?.displayName ?? 'Patient');
    final String displayEmail = (userModel?.userEmail.isNotEmpty ?? false)
        ? userModel!.userEmail
        : (FirebaseAuth.instance.currentUser?.email ?? '');
    final String? photoUrl = userModel?.profilePictureUrl;

    final int? age = userModel?.calculatedAge;
    final double? bmi = userModel?.calculatedBmi;
    final List<String> conditions = userModel?.userConditions ?? [];
    final int emergencyCount = userModel?.emergencyContacts.length ?? 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // 1. HEADER
            Container(
              width: double.infinity,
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
                top: MediaQuery.of(context).padding.top + 8,
                left: 16.0,
                right: 16.0,
                bottom: 12.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.tr('my_profile').toUpperCase(),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: UIHelpers.headerFg(context),
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lang.tr('profile_sub'),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: UIHelpers.headerSubFg(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

            // 2. SCROLLABLE CENTERED PROFILE & MENU
            Expanded(
              child: userProv.isLoading
                  ? Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    UIHelpers.buildSkeleton(
                        width: double.infinity, height: 180),
                    const SizedBox(height: 12),
                    UIHelpers.buildSkeleton(
                        width: double.infinity, height: 220),
                  ],
                ),
              )
                  : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // CENTERED PROFILE CARD
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        children: [
                          GestureDetector(
                            onTap: _isSavingPhoto
                                ? null
                                : () => _showPhotoOptionsDialog(
                                lang, photoUrl),
                            child: Stack(
                              children: [
                                _buildCenteredAvatar(
                                    photoUrl, userProv.initial),
                                if (_isSavingPhoto)
                                  Container(
                                    width: 88,
                                    height: 88,
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  bottom: 2,
                                  right: 2,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: UIHelpers.deepNavy,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: UIHelpers.cardBg(context),
                                        width: 2,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt_outlined,
                                      color: Colors.white,
                                      size: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            displayName,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.textMain(context),
                            ),
                          ),
                          if (displayEmail.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              displayEmail,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: UIHelpers.textMuted(context),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),

                          ElevatedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const EditProfileScreen(),
                              ),
                            ),
                            icon: const Icon(Icons.edit_outlined,
                                size: 15),
                            label: Text(
                              isMalay ? 'Sunting Profil' : 'Edit Profile',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: UIHelpers.clinicalNavy,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 22, vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Stats Row
                          Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 10, horizontal: 8),
                            decoration: BoxDecoration(
                              color: dark
                                  ? const Color(0xFF1B164A)
                                  : UIHelpers.lightBlueCanvas,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color:
                                  UIHelpers.inputBorderColor(context)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _buildStatCol(
                                    value: age?.toString() ?? '--',
                                    label: lang.tr('age'),
                                  ),
                                ),
                                _verticalDivider(context),
                                Expanded(
                                  child: _buildStatCol(
                                    value: bmi != null
                                        ? bmi.toStringAsFixed(1)
                                        : '--',
                                    label: bmi != null
                                        ? 'BMI (${_bmiCategory(bmi, isMalay)})'
                                        : 'BMI',
                                  ),
                                ),
                                _verticalDivider(context),
                                Expanded(
                                  child: _buildStatCol(
                                    value: '${conditions.length}',
                                    label: isMalay
                                        ? 'Penyakit'
                                        : 'Conditions',
                                  ),
                                ),
                              ],
                            ),
                          ),

                          if (conditions.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: conditions.map((c) {
                                final isHtn = c == 'Hypertension';
                                return UIHelpers.buildClinicalBadge(
                                  text: isHtn
                                      ? lang.tr('hypertension')
                                      : lang.tr('diabetes'),
                                  color: isHtn
                                      ? UIHelpers.secondaryAdaptive(context)
                                      : UIHelpers.primaryAdaptive(context),
                                  fontSize: 10,
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // MENU ITEMS CARD
                    Container(
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        children: [
                          _buildMenuTile(
                            context,
                            icon: Icons.history_rounded,
                            iconColor: UIHelpers.primaryAdaptive(context),
                            title: isMalay
                                ? 'Sejarah Bacaan & PDF'
                                : 'Reading History & PDF',
                            subtitle: isMalay
                                ? 'Semak, sunting, padam & eksport PDF'
                                : 'Review, edit, delete & export PDF',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                const ReadingHistoryScreen(),
                              ),
                            ),
                          ),
                          _menuDivider(context),
                          _buildMenuTile(
                            context,
                            icon: Icons.contact_phone_outlined,
                            iconColor: UIHelpers.dangerRed,
                            title: isMalay
                                ? 'Kenalan Kecemasan'
                                : 'Emergency Contacts',
                            trailingText: isMalay
                                ? '$emergencyCount disimpan'
                                : '$emergencyCount saved',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                const EmergencyContactsScreen(),
                              ),
                            ),
                          ),
                          _menuDivider(context),
                          StreamBuilder<List<MedicationModel>>(
                            stream: _medService.getMedications(
                              isHypertensionActive:
                              userProv.isHypertensionActive,
                              isDiabetesActive:
                              userProv.isDiabetesActive,
                            ),
                            builder: (context, medSnap) {
                              final medCount = medSnap.data?.length ?? 0;
                              return _buildMenuTile(
                                context,
                                icon: Icons.medication_outlined,
                                iconColor: UIHelpers.clinicalTeal,
                                title: lang.tr('medications'),
                                trailingText: isMalay
                                    ? '$medCount disimpan'
                                    : '$medCount saved',
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                    const MedicationsScreen(),
                                  ),
                                ),
                              );
                            },
                          ),
                          _menuDivider(context),
                          _buildMenuTile(
                            context,
                            icon: Icons.medical_services_outlined,
                            iconColor: userProv.hasLinkedDoctor
                                ? UIHelpers.successGreen
                                : UIHelpers.primaryAdaptive(context),
                            title: lang.tr('link_to_doctor'),
                            subtitle: userProv.hasLinkedDoctor
                                ? '${userProv.linkedDoctorName ?? ''} • ${userProv.linkedClinicName ?? ''}'
                                : lang.tr('tap_to_link'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const DoctorLinkScreen(),
                              ),
                            ),
                          ),
                          _menuDivider(context),
                          _buildMenuTile(
                            context,
                            icon: Icons.notifications_active_outlined,
                            iconColor: UIHelpers.warningOrange,
                            title: isMalay
                                ? 'Tetapan Pemberitahuan'
                                : 'Notification Settings',
                            subtitle: isMalay
                                ? 'Peringatan ubat & amaran harian'
                                : 'Medication & daily logging alerts',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                const NotificationSettingsScreen(),
                              ),
                            ),
                          ),
                          _menuDivider(context),
                          _buildMenuTile(
                            context,
                            icon: Icons.tune_rounded,
                            iconColor: UIHelpers.primaryAdaptive(context),
                            title: lang.tr('app_settings'),
                            subtitle: isMalay
                                ? 'Mod Gelap & Bahasa'
                                : 'Theme mode & Language',
                            onTap: _showAppSettingsSheet,
                          ),
                          if (_authService.isPasswordUser) ...[
                            _menuDivider(context),
                            _buildMenuTile(
                              context,
                              icon: Icons.lock_reset_rounded,
                              iconColor: UIHelpers.primaryAdaptive(context),
                              title: isMalay
                                  ? 'Tukar Kata Laluan'
                                  : 'Change Password',
                              onTap: () =>
                                  _showChangePasswordDialog(lang),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // LOG OUT BUTTON
                    Container(
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 16,
                      ),
                      child: InkWell(
                        onTap: () async {
                          final bool? confirm =
                          await UIHelpers.showConfirmationDialog(
                            context,
                            title: lang.tr('logout_title'),
                            content: lang.tr('logout_confirm'),
                          );
                          if (confirm == true) {
                            await _authService.signOut();
                          }
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          child: Row(
                            children: [
                              const Icon(Icons.logout_rounded,
                                  size: 18, color: UIHelpers.dangerRed),
                              const SizedBox(width: 12),
                              Text(
                                isMalay ? 'Log Keluar' : 'Log Out',
                                style: const TextStyle(
                                  color: UIHelpers.dangerRed,
                                  fontSize: 13.5,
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

  Widget _buildStatCol({required String value, required String label}) {
    return Column(
      children: [
        Text(
          value,
          style: UIHelpers.clinicalMonoStyle(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: UIHelpers.textMain(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: UIHelpers.textMuted(context),
          ),
        ),
      ],
    );
  }

  Widget _verticalDivider(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      color: UIHelpers.inputBorderColor(context),
    );
  }

  Widget _menuDivider(BuildContext context) {
    return Divider(
      height: 1,
      indent: 48,
      color: UIHelpers.inputBorderColor(context),
    );
  }

  Widget _buildMenuTile(
      BuildContext context, {
        required IconData icon,
        required Color iconColor,
        required String title,
        String? subtitle,
        String? trailingText,
        required VoidCallback onTap,
      }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: UIHelpers.textMain(context),
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: UIHelpers.textMuted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailingText != null) ...[
              Text(
                trailingText,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: UIHelpers.textMuted(context),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 13,
              color: UIHelpers.textMuted(context),
            ),
          ],
        ),
      ),
    );
  }
}