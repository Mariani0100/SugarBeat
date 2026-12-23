import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/ui_helpers.dart';
import 'authenticate_screen.dart';
import 'register_screen.dart';
import 'main_layout.dart';

class Wrapper extends StatelessWidget {
  const Wrapper({super.key});

  bool _isUnverifiedPasswordUser(User user) {
    final isPassword =
    user.providerData.any((p) => p.providerId == 'password');
    return isPassword && !user.emailVerified;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: UIHelpers.bg(context),
            body: Center(
              child: CircularProgressIndicator(
                  color: UIHelpers.primaryAdaptive(context)),
            ),
          );
        }

        final User? user = authSnapshot.data;

        // 1. Not signed in OR unverified email/password user -> AuthenticateScreen
        if (user == null || _isUnverifiedPasswordUser(user)) {
          return const AuthenticateScreen();
        }

        // 2. Signed in & verified -> Check if user has completed Health Profile & Consent
        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(
                backgroundColor: UIHelpers.bg(context),
                body: Center(
                  child: CircularProgressIndicator(
                      color: UIHelpers.primaryAdaptive(context)),
                ),
              );
            }

            // If offline error occurs while already logged in, allow Dashboard access
            if (profileSnapshot.hasError) {
              return const MainLayout();
            }

            final doc = profileSnapshot.data;
            final data = doc?.data() as Map<String, dynamic>?;
            final bool hasConsented = doc != null &&
                doc.exists &&
                data != null &&
                data['hasConsented'] == true;

            // First-time Google user -> Complete Health Profile & Consent
            if (!hasConsented) {
              return const RegisterScreen();
            }

            // Returning verified user -> Main App Dashboard
            return const MainLayout();
          },
        );
      },
    );
  }
}