import 'package:flutter/material.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class AuthenticateScreen extends StatefulWidget {
  const AuthenticateScreen({super.key});

  @override
  State<AuthenticateScreen> createState() => _AuthenticateScreenState();
}

class _AuthenticateScreenState extends State<AuthenticateScreen> {
  bool showSignIn = true;

  void toggleView() {
    setState(() {
      showSignIn = !showSignIn;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (showSignIn) {
      // Pass the toggle function to the Login screen
      // (You'll need to slightly update login_screen.dart to accept this,
      // or we can wrap it in a gesture detector below the login button).
      return LoginScreen(onToggleView: toggleView);
    } else {
      return RegisterScreen(onToggleView: toggleView);
    }
  }
}