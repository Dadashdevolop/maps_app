import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user_model.dart';

// Auth State Provider
final authStateProvider = StreamProvider<User?>((ref) {
  return FirebaseAuth.instance.authStateChanges();
});

// Auth Service Provider
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

// Auth Controller Provider
final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
  (ref) {
    final authService = ref.read(authServiceProvider);
    return AuthController(authService);
  },
);

// Auth State
class AuthState {
  final bool isLoading;
  final String? errorMessage;
  final User? user;

  AuthState({this.isLoading = false, this.errorMessage, this.user});

  AuthState copyWith({bool? isLoading, String? errorMessage, User? user}) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      user: user ?? this.user,
    );
  }
}

// Auth Controller
class AuthController extends StateNotifier<AuthState> {
  final AuthService _authService;

  AuthController(this._authService) : super(AuthState());

  Future<bool> signInWithEmailAndPassword(String email, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final userCredential = await _authService.signInWithEmailAndPassword(
        email,
        password,
      );
      state = state.copyWith(isLoading: false, user: userCredential.user);
      return true;
    } on FirebaseAuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _firebaseCodeToMsg(e.code),
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Beklenmeyen hata: $e',
      );
      return false;
    }
  }

  Future<bool> createUserWithEmailAndPassword(
    String email,
    String password, {
    String? name,
    String? surname,
    int? age,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final userCredential = await _authService.createUserWithEmailAndPassword(
        email,
        password,
      );

      // Save additional user data to Firestore
      if (userCredential.user != null &&
          name != null &&
          surname != null &&
          age != null) {
        await _authService.saveUserData(
          userCredential.user!.uid,
          name,
          surname,
          age,
          email,
        );
      }

      state = state.copyWith(isLoading: false, user: userCredential.user);
      return true;
    } on FirebaseAuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _firebaseCodeToMsg(e.code),
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Beklenmeyen hata: $e',
      );
      return false;
    }
  }

  Future<void> signOut() async {
    await _authService.signOut();
    state = AuthState();
  }

  String _firebaseCodeToMsg(String code) {
    switch (code) {
      case 'user-not-found':
        return 'Kullanıcı bulunamadı';
      case 'wrong-password':
        return 'Şifre hatalı';
      case 'invalid-email':
        return 'Geçersiz e-posta';
      case 'user-disabled':
        return 'Hesap devre dışı';
      case 'too-many-requests':
        return 'Çok fazla deneme, sonra tekrar deneyin';
      case 'email-already-in-use':
        return 'E-posta zaten kullanımda';
      case 'weak-password':
        return 'Zayıf şifre (en az 6 karakter)';
      default:
        return 'Bir hata oluştu ($code)';
    }
  }
}

// Auth Service
class AuthService {
  final FirebaseAuth _fa = FirebaseAuth.instance;
  final FirebaseFirestore _fs = FirebaseFirestore.instance;

  Future<UserCredential> signInWithEmailAndPassword(
    String email,
    String password,
  ) {
    return _fa.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<UserCredential> createUserWithEmailAndPassword(
    String email,
    String password,
  ) {
    return _fa.createUserWithEmailAndPassword(email: email, password: password);
  }

  Future<void> saveUserData(
    String uid,
    String name,
    String surname,
    int age,
    String email,
  ) async {
    final userModel = UserModel(
      uid: uid,
      name: name,
      surname: surname,
      age: age,
      email: email,
      createdAt: DateTime.now(),
    );

    await _fs.collection('users').doc(uid).set(userModel.toMap());
  }

  Future<void> signOut() => _fa.signOut();

  User? get currentUser => _fa.currentUser;
}
