import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/user_model.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/auth_service.dart';
import '../utils/ui_helpers.dart';

class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key});

  @override
  State<EmergencyContactsScreen> createState() =>
      _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  final AuthService _authService = AuthService();
  bool _isSaving = false;

  Future<void> _callNumber(String phone, bool isMalay) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Tidak dapat membuka pendail telefon.'
              : 'Could not open phone dialer.',
        );
      }
    }
  }

  Future<void> _saveList(
      List<EmergencyContactItem> updated,
      String successMsg,
      ) async {
    setState(() => _isSaving = true);
    try {
      await _authService.saveEmergencyContacts(updated);
      if (mounted) {
        await context.read<UserProvider>().refreshUser();
      }
      if (mounted) {
        UIHelpers.showSuccess(context, successMsg);
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Failed to save contacts: $e');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openContactForm({
    EmergencyContactItem? existing,
    required List<EmergencyContactItem> currentList,
    required LanguageProvider lang,
  }) async {
    final isMalay = lang.isMalay;
    final isEdit = existing != null;

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final relationCtrl =
    TextEditingController(text: existing?.relationship ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    bool isPrimary = existing?.isPrimary ?? currentList.isEmpty;

    final result = await showDialog<EmergencyContactItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            backgroundColor: UIHelpers.cardBg(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: UIHelpers.inputBorderColor(context)),
            ),
            title: Text(
              isEdit
                  ? (isMalay ? 'Sunting Kenalan' : 'Edit Contact')
                  : (isMalay ? 'Tambah Kenalan Kecemasan' : 'Add Contact'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: UIHelpers.textMain(context),
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: _inputDeco(
                      context,
                      label: isMalay ? 'Nama Penuh' : 'Full Name',
                      hint: 'e.g. Ahmad Rahman',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: relationCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: _inputDeco(
                      context,
                      label: isMalay ? 'Hubungan' : 'Relationship',
                      hint: isMalay
                          ? 'cth. Anak, Pasangan, Jiran'
                          : 'e.g. Son, Daughter, Spouse',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: _inputDeco(
                      context,
                      label: isMalay ? 'Nombor Telefon' : 'Phone Number',
                      hint: 'e.g. 012-345 6789',
                    ),
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    value: isPrimary,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: UIHelpers.isDark(context)
                        ? UIHelpers.rosePink
                        : UIHelpers.deepNavy,
                    title: Text(
                      isMalay
                          ? 'Jadikan Kenalan Utama'
                          : 'Set as Primary Contact',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: UIHelpers.textMain(context),
                      ),
                    ),
                    onChanged: (val) =>
                        setDialogState(() => isPrimary = val ?? false),
                  ),
                ],
              ),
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
                      borderRadius: BorderRadius.circular(6)),
                ),
                onPressed: () {
                  final n = nameCtrl.text.trim();
                  final rel = relationCtrl.text.trim();
                  final ph = phoneCtrl.text.trim();

                  if (n.isEmpty || ph.isEmpty) {
                    UIHelpers.showError(
                      context,
                      isMalay
                          ? 'Nama dan nombor telefon diperlukan.'
                          : 'Name and phone number are required.',
                    );
                    return;
                  }

                  Navigator.pop(
                    ctx,
                    EmergencyContactItem(
                      id: existing?.id ??
                          DateTime.now().millisecondsSinceEpoch.toString(),
                      name: n,
                      relationship: rel.isNotEmpty ? rel : 'Family',
                      phone: ph,
                      isPrimary: isPrimary,
                    ),
                  );
                },
                child: Text(lang.tr('confirm')),
              ),
            ],
          );
        },
      ),
    );

    if (result == null) return;

    List<EmergencyContactItem> next = List.from(currentList);
    if (result.isPrimary) {
      next = next.map((c) => c.copyWith(isPrimary: false)).toList();
    }

    if (isEdit) {
      final idx = next.indexWhere((c) => c.id == existing.id);
      if (idx != -1) {
        next[idx] = result;
      } else {
        next.add(result);
      }
    } else {
      next.add(result);
    }

    await _saveList(
      next,
      isEdit
          ? (isMalay
          ? 'Kenalan kecemasan dikemas kini.'
          : 'Emergency contact updated.')
          : (isMalay
          ? 'Kenalan kecemasan ditambah.'
          : 'Emergency contact added.'),
    );
  }

  Future<void> _deleteContact(
      EmergencyContactItem target,
      List<EmergencyContactItem> currentList,
      LanguageProvider lang,
      ) async {
    final isMalay = lang.isMalay;
    final confirm = await UIHelpers.showConfirmationDialog(
      context,
      title: isMalay ? 'Padam Kenalan?' : 'Delete Contact?',
      content: isMalay
          ? 'Padam ${target.name} daripada senarai kenalan kecemasan anda?'
          : 'Remove ${target.name} from your emergency contacts?',
    );
    if (confirm != true) return;

    final next = currentList.where((c) => c.id != target.id).toList();
    await _saveList(
      next,
      isMalay ? 'Kenalan dipadamkan.' : 'Contact removed.',
    );
  }

  InputDecoration _inputDeco(
      BuildContext context, {
        required String label,
        required String hint,
      }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(fontSize: 12, color: UIHelpers.textMuted(context)),
      hintStyle: TextStyle(fontSize: 12, color: UIHelpers.textMuted(context)),
      filled: true,
      fillColor: UIHelpers.inputBg(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final isMalay = lang.isMalay;
    final contacts = userProv.user?.emergencyContacts ?? [];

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
                          isMalay
                              ? 'KENALAN KECEMASAN'
                              : 'EMERGENCY CONTACTS',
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
                              ? 'Dihubungi apabila bacaan kritikal dikesan'
                              : 'Alerted when a reading is critical',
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

            // CONTACTS LIST
            Expanded(
              child: contacts.isEmpty
                  ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.contact_phone_outlined,
                          size: 48, color: UIHelpers.textMuted(context)),
                      const SizedBox(height: 12),
                      Text(
                        isMalay
                            ? 'Tiada kenalan kecemasan disimpan.'
                            : 'No emergency contacts saved yet.',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: UIHelpers.textMain(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isMalay
                            ? 'Tambah ahli keluarga atau penjaga untuk dihubungi semasa kecemasan.'
                            : 'Add family members or caregivers to call quickly during a high-risk alert.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: UIHelpers.textMuted(context),
                        ),
                      ),
                    ],
                  ),
                ),
              )
                  : ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: contacts.length,
                itemBuilder: (context, index) {
                  final item = contacts[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: UIHelpers.clinicalCardDecoration(
                      context,
                      borderRadius: 10,
                      borderColor: item.isPrimary
                          ? UIHelpers.secondaryAdaptive(context)
                              .withValues(alpha: 0.45)
                          : null,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: item.isPrimary
                              ? UIHelpers.clinicalNavy
                              : UIHelpers.clinicalNavy.withValues(alpha: 0.75),
                          child: Text(
                            item.initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      item.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color:
                                        UIHelpers.textMain(context),
                                      ),
                                    ),
                                  ),
                                  if (item.isPrimary) ...[
                                    const SizedBox(width: 6),
                                    UIHelpers.buildClinicalBadge(
                                      text: isMalay ? 'UTAMA' : 'Primary',
                                      color:
                                          UIHelpers.secondaryAdaptive(context),
                                      fontSize: 8.5,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${item.relationship} • ${item.phone}',
                                style: UIHelpers.clinicalMonoStyle(
                                  fontSize: 11.5,
                                  color: UIHelpers.textMuted(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: () => _callNumber(item.phone, isMalay),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              color: UIHelpers.successGreen,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.phone_rounded,
                              color: Colors.white,
                              size: 17,
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 18,
                            color: UIHelpers.textMuted(context),
                          ),
                          color: UIHelpers.cardBg(context),
                          onSelected: (val) async {
                            if (val == 'edit') {
                              await _openContactForm(
                                existing: item,
                                currentList: contacts,
                                lang: lang,
                              );
                            } else if (val == 'primary') {
                              final next = contacts
                                  .map((c) => c.copyWith(
                                  isPrimary: c.id == item.id))
                                  .toList();
                              await _saveList(
                                next,
                                isMalay
                                    ? 'Kenalan utama ditetapkan.'
                                    : 'Primary contact updated.',
                              );
                            } else if (val == 'delete') {
                              await _deleteContact(item, contacts, lang);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(isMalay ? 'Sunting' : 'Edit'),
                            ),
                            if (!item.isPrimary)
                              PopupMenuItem(
                                value: 'primary',
                                child: Text(isMalay
                                    ? 'Jadikan Utama'
                                    : 'Set as Primary'),
                              ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                isMalay ? 'Padam' : 'Delete',
                                style: const TextStyle(
                                    color: UIHelpers.dangerRed),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // BOTTOM + ADD CONTACT BUTTON
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: ElevatedButton.icon(
                  onPressed: _isSaving
                      ? null
                      : () => _openContactForm(
                    currentList: contacts,
                    lang: lang,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    isMalay ? '+ Tambah Kenalan' : 'Add Contact',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: UIHelpers.clinicalNavy,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}