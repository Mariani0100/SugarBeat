import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/notification_service.dart';
import '../utils/ui_helpers.dart';
import 'emergency_contacts_screen.dart';
import 'medications_screen.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  bool _medReminders = true;
  bool _missedDose = true;
  bool _dailyLogging = true;
  bool _highRiskAlerts = true;
  bool _sound = true;
  bool _vibration = true;
  TimeOfDay _dailyTime = const TimeOfDay(hour: 21, minute: 0);

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _medReminders = prefs.getBool('noti_med_reminders') ?? true;
      _missedDose = prefs.getBool('noti_missed_dose') ?? true;
      _dailyLogging = prefs.getBool('noti_daily_logging') ?? true;
      _highRiskAlerts = prefs.getBool('noti_high_risk') ?? true;
      _sound = prefs.getBool('noti_sound') ?? true;
      _vibration = prefs.getBool('noti_vibration') ?? true;
      _dailyTime = TimeOfDay(
        hour: prefs.getInt('noti_daily_hour') ?? 21,
        minute: prefs.getInt('noti_daily_minute') ?? 0,
      );
    });
  }

  Future<void> _savePref(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    if (key == 'noti_daily_logging') {
      await NotificationService().syncDailyLoggingReminderFromPrefs();
    }
  }

  Future<void> _pickDailyTime(bool isMalay) async {
    final picked =
    await showTimePicker(context: context, initialTime: _dailyTime);
    if (picked != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('noti_daily_hour', picked.hour);
      await prefs.setInt('noti_daily_minute', picked.minute);
      setState(() => _dailyTime = picked);
      await NotificationService().syncDailyLoggingReminderFromPrefs();
      if (mounted) {
        UIHelpers.showSuccess(
          context,
          isMalay
              ? 'Peringatan harian dikemas kini ke ${picked.format(context)}'
              : 'Daily check-in time updated to ${picked.format(context)}',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final primaryContact = userProv.user?.primaryEmergencyContact;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. HEADER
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
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isMalay
                              ? 'TETAPAN PEMBERITAHUAN'
                              : 'NOTIFICATION SETTINGS',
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
                          isMalay
                              ? 'Pilih cara kami mengingatkan anda'
                              : 'Choose how we remind you',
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
            // 2. SETTINGS CARDS
            // =================================================================
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14.0, vertical: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. MEDICATION CARD
                    _buildSectionCard(
                      context: context,
                      icon: Icons.medication_outlined,
                      iconColor: UIHelpers.primaryAdaptive(context),
                      title: isMalay ? 'Ubat-ubatan' : 'Medication',
                      subtitle: isMalay
                          ? 'Peringatan untuk jadual anda'
                          : 'Reminders for your schedule',
                      children: [
                        _buildSwitchRow(
                          context,
                          isMalay ? 'Peringatan ubat' : 'Medication reminders',
                          isMalay
                              ? 'Maklumkan pada masa ubat dijadualkan'
                              : 'Notify at scheduled medicine time',
                          _medReminders,
                              (v) {
                            setState(() => _medReminders = v);
                            _savePref('noti_med_reminders', v);
                          },
                        ),
                        Divider(
                            height: 16,
                            color: UIHelpers.inputBorderColor(context)),
                        _buildSwitchRow(
                          context,
                          isMalay
                              ? 'Susulan dos terlepas'
                              : 'Missed-dose follow-up',
                          isMalay
                              ? 'Tanya semula selepas 30 minit jika belum disahkan'
                              : 'Ask again after 30 minutes if not confirmed',
                          _missedDose,
                              (v) {
                            setState(() => _missedDose = v);
                            _savePref('noti_missed_dose', v);
                          },
                        ),
                        Divider(
                            height: 16,
                            color: UIHelpers.inputBorderColor(context)),
                        InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const MedicationsScreen()),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isMalay
                                      ? 'Urus masa ubat'
                                      : 'Manage medicine times',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: UIHelpers.textMain(context),
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 13,
                                  color: UIHelpers.textMuted(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 2. DAILY LOGGING CARD
                    _buildSectionCard(
                      context: context,
                      icon: Icons.access_time_rounded,
                      iconColor: UIHelpers.clinicalSky,
                      title: isMalay ? 'Rekod harian' : 'Daily logging',
                      subtitle: isMalay
                          ? 'Jangan lupa rekod bacaan anda'
                          : 'Do not forget your readings',
                      children: [
                        _buildSwitchRow(
                          context,
                          isMalay
                              ? 'Peringatan rekod harian'
                              : 'Daily logging reminder',
                          isMalay
                              ? 'Jika tiada TD atau glukosa direkod pada masa ini'
                              : 'If no BP or glucose is logged by this time',
                          _dailyLogging,
                              (v) {
                            setState(() => _dailyLogging = v);
                            _savePref('noti_daily_logging', v);
                          },
                        ),
                        Divider(
                            height: 16,
                            color: UIHelpers.inputBorderColor(context)),
                        InkWell(
                          onTap: () => _pickDailyTime(isMalay),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.notifications_none_rounded,
                                        size: 16,
                                        color: UIHelpers.textMuted(context)),
                                    const SizedBox(width: 8),
                                    Text(
                                      isMalay
                                          ? 'Ingatkan saya pada'
                                          : 'Remind me at',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: UIHelpers.textMain(context),
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? const Color(0xFF1B164A)
                                        : UIHelpers.lightBlueCanvas,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: UIHelpers.inputBorderColor(
                                            context)),
                                  ),
                                  child: Text(
                                    _dailyTime.format(context),
                                    style: UIHelpers.clinicalMonoStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: UIHelpers.primaryAdaptive(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 3. HEALTH ALERTS CARD
                    _buildSectionCard(
                      context: context,
                      icon: Icons.warning_amber_rounded,
                      iconColor: UIHelpers.dangerRed,
                      title: isMalay ? 'Amaran kesihatan' : 'Health alerts',
                      subtitle: isMalay
                          ? 'Amaran bacaan kritikal'
                          : 'Critical reading warnings',
                      children: [
                        _buildSwitchRow(
                          context,
                          isMalay ? 'Amaran risiko tinggi' : 'High-risk alerts',
                          isMalay
                              ? 'Amaran segera apabila risiko gabungan adalah Tinggi'
                              : 'Instant warning when your combined risk is High',
                          _highRiskAlerts,
                              (v) {
                            setState(() => _highRiskAlerts = v);
                            _savePref('noti_high_risk', v);
                          },
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: UIHelpers.successGreen.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isMalay
                                ? 'Disyorkan: kekalkan aktif'
                                : 'Recommended: keep on',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: UIHelpers.successGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 4. EMERGENCY CONTACT CARD
                    _buildSectionCard(
                      context: context,
                      icon: Icons.phone_outlined,
                      iconColor: UIHelpers.successGreen,
                      title: isMalay
                          ? 'Kenalan kecemasan'
                          : 'Emergency contact',
                      subtitle: isMalay
                          ? 'Digunakan dalam amaran risiko tinggi'
                          : 'Used in high-risk alerts',
                      children: [
                        InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                const EmergencyContactsScreen()),
                          ),
                          borderRadius: BorderRadius.circular(6),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor:
                                    UIHelpers.primaryAdaptive(context)
                                        .withValues(alpha: 0.12),
                                child: Text(
                                  primaryContact?.initials ?? '?',
                                  style: TextStyle(
                                    color: UIHelpers.primaryAdaptive(context),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      primaryContact != null
                                          ? '${primaryContact.name} (${primaryContact.relationship})'
                                          : (isMalay
                                          ? 'Tiada kenalan ditetapkan'
                                          : 'No contact added yet'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: UIHelpers.textMain(context),
                                      ),
                                    ),
                                    if (primaryContact != null)
                                      Text(
                                        primaryContact.phone,
                                        style: UIHelpers.clinicalMonoStyle(
                                          fontSize: 11,
                                          color: UIHelpers.textMuted(context),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                isMalay ? 'Sunting' : 'Edit',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: UIHelpers.secondaryAdaptive(context),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 12,
                                color: UIHelpers.textMuted(context),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 5. DEVICE SOUND & VIBRATION + DIAGNOSTICS
                    _buildSectionCard(
                      context: context,
                      icon: Icons.tune_rounded,
                      iconColor: UIHelpers.textMuted(context),
                      title: isMalay ? 'Bunyi & Getaran' : 'Sound & Vibration',
                      subtitle: isMalay
                          ? 'Tetapan pemberitahuan peranti'
                          : 'Device delivery preferences',
                      children: [
                        _buildSwitchRow(
                          context,
                          isMalay ? 'Nada Audio' : 'Audio Tone',
                          isMalay
                              ? 'Mainkan nada bunyi untuk peringatan'
                              : 'Play notification sound for alerts',
                          _sound,
                              (v) {
                            setState(() => _sound = v);
                            _savePref('noti_sound', v);
                          },
                        ),
                        Divider(
                            height: 16,
                            color: UIHelpers.inputBorderColor(context)),
                        _buildSwitchRow(
                          context,
                          isMalay ? 'Getaran' : 'Vibration',
                          isMalay
                              ? 'Aktifkan getaran peranti'
                              : 'Enable vibration for notifications',
                          _vibration,
                              (v) {
                            setState(() => _vibration = v);
                            _savePref('noti_vibration', v);
                          },
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: () async {
                            await NotificationService()
                                .showInstantNotification(
                              title: isMalay
                                  ? 'Peringatan SugarBeat'
                                  : 'SugarBeat Clinical Alert',
                              body: isMalay
                                  ? 'Pemberitahuan tolak aktif dan berfungsi pada peranti ini.'
                                  : 'Push notification delivery verified on this device.',
                            );
                          },
                          icon: const Icon(Icons.notifications_active_outlined,
                              size: 16),
                          label: Text(
                            isMalay
                                ? 'UJI PEMBERITAHUAN SERTA-MERTA'
                                : 'TEST INSTANT PUSH DELIVERY',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              letterSpacing: 0.3,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(42),
                            backgroundColor: UIHelpers.clinicalNavy,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await NotificationService()
                                .schedule10SecondBackgroundTest();
                            if (context.mounted) {
                              UIHelpers.showSuccess(
                                context,
                                isMalay
                                    ? 'Dijadualkan dalam 10 saat. Kunci skrin untuk menguji.'
                                    : 'Scheduled in 10s. Lock screen or minimize app to test.',
                              );
                            }
                          },
                          icon: Icon(Icons.timer_outlined,
                              size: 16,
                              color: UIHelpers.primaryAdaptive(context)),
                          label: Text(
                            isMalay
                                ? 'UJI JADUAL LATAR BELAKANG (10 SAAT)'
                                : 'TEST 10S BACKGROUND SCHEDULE',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              color: UIHelpers.primaryAdaptive(context),
                              letterSpacing: 0.3,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(42),
                            side: BorderSide(
                                color: UIHelpers.primaryAdaptive(context)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6)),
                          ),
                        ),
                      ],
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

  Widget _buildSectionCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: UIHelpers.clinicalCardDecoration(context, borderRadius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: UIHelpers.textMain(context),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: UIHelpers.textMuted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildSwitchRow(
      BuildContext context,
      String title,
      String subtitle,
      bool value,
      Function(bool) onChanged,
      ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: UIHelpers.textMain(context),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: UIHelpers.textMuted(context),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          value: value,
          onChanged: onChanged,
          activeColor: Colors.white,
          activeTrackColor:
              UIHelpers.isDark(context) ? UIHelpers.rosePink : UIHelpers.deepNavy,
        ),
      ],
    );
  }
}