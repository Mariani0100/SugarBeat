import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/user_model.dart';

class EmailNotVerifiedException implements Exception {
  final String email;
  EmailNotVerifiedException(this.email);

  @override
  String toString() => 'EmailNotVerifiedException($email)';
}

class AuthService {
  static const String currentConsentVersion = 'v1.0';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  static bool _googleInitialized = false;

  Future<void> _ensureGoogleInitialized() async {
    if (!_googleInitialized) {
      await _googleSignIn.initialize();
      _googleInitialized = true;
    }
  }

  User? get currentUser => _auth.currentUser;

  bool get isPasswordUser =>
      _auth.currentUser?.providerData
          .any((provider) => provider.providerId == 'password') ??
          false;

  // 1. Google OAuth Sign-In (optional sign-in method on LoginScreen)
  // Returns null if the user cancels the Google popup
  Future<User?> signInWithGoogle() async {
    try {
      await _ensureGoogleInitialized();
      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate();

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      final GoogleSignInClientAuthorization? clientAuth =
          await googleUser.authorizationClient.authorizationForScopes(
        const ['email', 'profile'],
      );

      final OAuthCredential credential = GoogleAuthProvider.credential(
        accessToken: clientAuth?.accessToken,
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential =
          await _auth.signInWithCredential(credential);
      return userCredential.user;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      throw Exception('Google Sign-In failed: $e');
    } catch (e) {
      throw Exception('Google Sign-In failed: $e');
    }
  }

  // 2. Email & Password Sign-In (Enforces email verification)
  Future<User?> signInWithEmail(String email, String password) async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = result.user;
    if (user != null) {
      await user.reload();
      final refreshed = _auth.currentUser;
      if (refreshed != null && !refreshed.emailVerified) {
        await _auth.signOut();
        throw EmailNotVerifiedException(refreshed.email ?? email.trim());
      }
      return refreshed;
    }
    return null;
  }

  // Resends verification email by temporarily authenticating and signing out
  Future<void> resendVerificationEmail(String email, String password) async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = result.user;
    if (user != null && !user.emailVerified) {
      await user.sendEmailVerification();
    }
    await _auth.signOut();
  }

  // 3. Register with Email & Password + Full Health Profile -> Send Verification -> Sign Out
  // User must verify their email and then log in on LoginScreen.
  Future<void> registerWithEmail({
    required String email,
    required String password,
    required String name,
    required DateTime dateOfBirth,
    required String gender,
    required double weight,
    required double height,
    required List<String> conditions,
    String? hypertensionStage,
    String? diabetesType,
    required bool dataConsentAccepted,
    required bool clinicalDisclaimerAccepted,
    DateTime? dataConsentTimestamp,
    DateTime? clinicalDisclaimerTimestamp,
    String consentTextVersion = currentConsentVersion,
  }) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = result.user;
    if (user == null) {
      throw Exception('Registration failed.');
    }

    try {
      await user.updateDisplayName(name.trim());
      await completeHealthProfile(
        name: name,
        dateOfBirth: dateOfBirth,
        gender: gender,
        weight: weight,
        height: height,
        conditions: conditions,
        hypertensionStage: hypertensionStage,
        diabetesType: diabetesType,
        dataConsentAccepted: dataConsentAccepted,
        clinicalDisclaimerAccepted: clinicalDisclaimerAccepted,
        dataConsentTimestamp: dataConsentTimestamp,
        clinicalDisclaimerTimestamp: clinicalDisclaimerTimestamp,
        consentTextVersion: consentTextVersion,
      );
      await user.sendEmailVerification();
    } finally {
      // Always sign out so user must verify email and sign in manually
      await _auth.signOut();
    }
  }

  // 4. Save Health Profile & Versioned Consents with Timestamps
  Future<void> completeHealthProfile({
    required String name,
    required DateTime dateOfBirth,
    required String gender,
    required double weight,
    required double height,
    required List<String> conditions,
    String? hypertensionStage,
    String? diabetesType,
    required bool dataConsentAccepted,
    required bool clinicalDisclaimerAccepted,
    DateTime? dataConsentTimestamp,
    DateTime? clinicalDisclaimerTimestamp,
    String consentTextVersion = currentConsentVersion,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('No authenticated user found.');

    final now = DateTime.now();
    final bool bothConsented =
        dataConsentAccepted && clinicalDisclaimerAccepted;

    final newUser = UserModel(
      uid: user.uid,
      userName: name.trim(),
      userEmail: user.email ?? '',
      profilePictureUrl: null,
      dateOfBirth: dateOfBirth,
      userAge: UserModel.computeAge(dateOfBirth),
      userGender: gender,
      userWeight: weight,
      userHeight: height,
      userBmi: UserModel.computeBmi(weight, height),
      userConditions: conditions,
      hypertensionStage:
      conditions.contains('Hypertension') ? hypertensionStage : null,
      diabetesType: conditions.contains('Diabetes') ? diabetesType : null,
      hasConsented: bothConsented,
      dataConsentAccepted: dataConsentAccepted,
      dataConsentTimestamp:
      dataConsentAccepted ? (dataConsentTimestamp ?? now) : null,
      clinicalDisclaimerAccepted: clinicalDisclaimerAccepted,
      clinicalDisclaimerTimestamp:
      clinicalDisclaimerAccepted ? (clinicalDisclaimerTimestamp ?? now) : null,
      consentTextVersion: consentTextVersion,
    );

    await _db
        .collection('users')
        .doc(user.uid)
        .set(newUser.toMap(), SetOptions(merge: true));
  }

  // 5. Update Profile Fields Safely (Preserves consents, emergency contacts, doctor link & fcmToken)
  Future<void> updateProfile({
    required String name,
    DateTime? dateOfBirth,
    String? gender,
    double? weight,
    double? height,
    required List<String> conditions,
    String? hypertensionStage,
    String? diabetesType,
    String? emergencyContact,
    String? profilePictureUrl,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('No authenticated user found.');

    final Map<String, dynamic> updates = {
      'userName': name.trim(),
      'userEmail': user.email ?? '',
      'userGender': gender,
      'userWeight': weight,
      'userHeight': height,
      'userBmi': UserModel.computeBmi(weight, height),
      'userConditions': conditions,
      'hypertensionStage':
      conditions.contains('Hypertension') ? hypertensionStage : null,
      'diabetesType': conditions.contains('Diabetes') ? diabetesType : null,
    };

    if (emergencyContact != null) {
      updates['emergencyContact'] = emergencyContact.trim();
    }

    if (dateOfBirth != null) {
      updates['dateOfBirth'] = dateOfBirth.toIso8601String();
      updates['userAge'] = UserModel.computeAge(dateOfBirth);
    }

    if (profilePictureUrl != null) {
      updates['profilePictureUrl'] = profilePictureUrl;
    }

    await _db
        .collection('users')
        .doc(user.uid)
        .set(updates, SetOptions(merge: true));
  }

  // 5b. Immediately Persist Profile Picture Change to Firestore
  Future<void> updateProfilePicture(String? profilePictureUrl) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('No authenticated user found.');

    await _db.collection('users').doc(user.uid).set({
      'profilePictureUrl': profilePictureUrl ?? '',
    }, SetOptions(merge: true)).timeout(const Duration(seconds: 5));
  }

  // 5c. Save Multiple Emergency Contacts (CRUD) and sync primary phone string
  Future<void> saveEmergencyContacts(
      List<EmergencyContactItem> contacts,
      ) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('No authenticated user found.');

    List<EmergencyContactItem> normalized = List.from(contacts);
    if (normalized.isNotEmpty && !normalized.any((c) => c.isPrimary)) {
      normalized[0] = normalized[0].copyWith(isPrimary: true);
    }

    String primaryPhone = '';
    if (normalized.isNotEmpty) {
      final primary = normalized.firstWhere(
            (c) => c.isPrimary,
        orElse: () => normalized.first,
      );
      primaryPhone = primary.phone;
    }

    await _db.collection('users').doc(user.uid).set({
      'emergencyContacts': normalized.map((c) => c.toMap()).toList(),
      'emergencyContact': primaryPhone,
    }, SetOptions(merge: true)).timeout(const Duration(seconds: 5));
  }

  // 6. Account Security Helpers (for Email/Password accounts)
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> updatePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('No authenticated user found.');
    }
    final credential = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(credential);
    await user.updatePassword(newPassword);
  }

  Future<void> requestEmailUpdate({
    required String currentPassword,
    required String newEmail,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('No authenticated user found.');
    }
    final credential = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(credential);
    await user.verifyBeforeUpdateEmail(newEmail.trim());
  }

  // 7. Sign Out of BOTH Firebase and Google
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await _auth.signOut();
  }

  // 8. Auth State Stream
  Stream<User?> get userStream => _auth.authStateChanges();
}