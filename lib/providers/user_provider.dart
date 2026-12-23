import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';

class UserProvider extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSubscription;

  UserModel? _userModel;
  bool _isLoading = true;
  String? _errorMessage;

  UserModel? get user => _userModel;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  // --- CONDITION-BASED FEATURE CONTROL ---
  bool get isHypertensionActive => _userModel?.isHypertensionActive ?? false;
  bool get isDiabetesActive => _userModel?.isDiabetesActive ?? false;
  bool get isBothActive => _userModel?.isBothActive ?? false;
  List<String> get activeConditions => _userModel?.userConditions ?? [];
  String get activeConditionLabel => _userModel?.activeConditionLabel ?? 'None';

  // --- DOCTOR LINKING STATE ---
  bool get hasLinkedDoctor => _userModel?.hasLinkedDoctor ?? false;
  String? get linkedDoctorId => _userModel?.linkedDoctorId;
  String? get linkedDoctorName => _userModel?.linkedDoctorName;
  String? get linkedClinicName => _userModel?.linkedClinicName;

  // --- CONVENIENCE DISPLAY HELPERS ---
  String get firstName {
    final name = _userModel?.userName.trim() ?? '';
    if (name.isEmpty) return 'User';
    return name.split(' ').first;
  }

  String get initial {
    final name = firstName;
    return name.isNotEmpty ? name[0].toUpperCase() : 'U';
  }

  UserProvider() {
    _initAuthListener();
  }

  void _initAuthListener() {
    try {
      _isLoading = _auth.currentUser != null;
      _authSubscription = _auth.authStateChanges().listen(
            (User? firebaseUser) {
          _userSubscription?.cancel();
          _userSubscription = null;
          _errorMessage = null;

          if (firebaseUser == null) {
            _userModel = null;
            _isLoading = false;
            notifyListeners();
          } else {
            _listenToUserDocument(firebaseUser.uid);
          }
        },
        onError: (e) {
          _errorMessage = e.toString();
          _isLoading = false;
          notifyListeners();
        },
      );
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
    }
  }

  void _listenToUserDocument(String uid) {
    _isLoading = true;
    notifyListeners();

    _userSubscription = _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen(
          (snapshot) {
        if (snapshot.exists && snapshot.data() != null) {
          _userModel = UserModel.fromMap(snapshot.data()!, snapshot.id);
        } else {
          _userModel = null;
        }
        _errorMessage = null;
        _isLoading = false;
        notifyListeners();
      },
      onError: (e) {
        _errorMessage = e.toString();
        _isLoading = false;
        notifyListeners();
      },
    );
  }

  Future<void> refreshUser() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists && doc.data() != null) {
        _userModel = UserModel.fromMap(doc.data()!, doc.id);
        _errorMessage = null;
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _userSubscription?.cancel();
    super.dispose();
  }
}