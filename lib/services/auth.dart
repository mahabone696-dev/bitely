import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../data/database.dart';
import '../data/models.dart';

/// Salted PBKDF2-HMAC-SHA256 (RFC 8018), pure Dart so it runs identically on Android and iOS.
class PasswordHasher {
  static const iterations = 120000;
  static const keyBytes = 32;

  static Uint8List newSalt() {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(16, (_) => r.nextInt(256)));
  }

  static Uint8List pbkdf2(List<int> password, List<int> salt, int iterations, [int length = keyBytes]) {
    final hmac = Hmac(sha256, password);
    final out = BytesBuilder();
    var block = 1;
    while (out.length < length) {
      final s = Uint8List(salt.length + 4)
        ..setAll(0, salt)
        ..buffer.asByteData().setUint32(salt.length, block);
      var u = hmac.convert(s).bytes;
      final t = Uint8List.fromList(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
      block++;
    }
    return out.toBytes().sublist(0, length);
  }

  /// Runs the slow derivation off the UI isolate.
  static Future<String> hash(String password, List<int> salt, [int iters = iterations]) =>
      Isolate.run(() => base64.encode(pbkdf2(utf8.encode(password), salt, iters)));

  /// Constant-time comparison.
  static Future<bool> verify(String password, String saltB64, String hashB64, int iters) async {
    final a = base64.decode(await hash(password, base64.decode(saltB64), iters));
    final b = base64.decode(hashB64);
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

sealed class AuthResult {}

class AuthSuccess extends AuthResult {
  AuthSuccess(this.account);
  final UserAccount account;
}

class AuthError extends AuthResult {
  AuthError(this.message);
  final String message;
}

/// Local-only authentication: accounts live in SQLite on this device. There's no server, so
/// this protects the app UI, not data at rest. Swap for a real backend when accounts need sync.
class AuthService {
  AuthService(this._users, this._startSession, {this.iterations = PasswordHasher.iterations});
  final UserRepository _users;
  final Future<void> Function(UserAccount) _startSession;
  final int iterations;

  static final _email = RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

  String? validate(String? name, String email, String password) {
    if (name != null && name.trim().isEmpty) return 'Please enter your name';
    if (!_email.hasMatch(email.trim())) return 'Enter a valid email address';
    if (password.length < 8) return 'Password must be at least 8 characters';
    if (name != null && (!password.contains(RegExp(r'\d')) || !password.contains(RegExp(r'[A-Za-z]')))) {
      return 'Use at least one letter and one number';
    }
    return null;
  }

  Future<AuthResult> signUp(String name, String email, String password) async {
    final err = validate(name, email, password);
    if (err != null) return AuthError(err);
    final e = email.trim().toLowerCase();
    if (await _users.byEmail(e) != null) return AuthError('An account with this email already exists. Sign in instead.');
    final salt = PasswordHasher.newSalt();
    final hash = await PasswordHasher.hash(password, salt, iterations);
    final acc = UserAccount(
        name: name.trim(),
        email: e,
        passwordHash: hash,
        salt: base64.encode(salt),
        iterations: iterations,
        createdAtMillis: DateTime.now().millisecondsSinceEpoch);
    final id = await _users.insert(acc);
    final saved = UserAccount(
        id: id, name: acc.name, email: e, passwordHash: hash, salt: acc.salt, iterations: iterations, createdAtMillis: acc.createdAtMillis);
    await _startSession(saved);
    return AuthSuccess(saved);
  }

  Future<AuthResult> signIn(String email, String password) async {
    final err = validate(null, email, password);
    if (err != null) return AuthError(err);
    final acc = await _users.byEmail(email.trim().toLowerCase());
    if (acc == null || !await PasswordHasher.verify(password, acc.salt, acc.passwordHash, acc.iterations)) {
      return AuthError('Email or password is incorrect');
    }
    await _startSession(acc);
    return AuthSuccess(acc);
  }
}
