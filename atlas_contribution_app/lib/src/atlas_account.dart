import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'secure_session.dart';

class AtlasAccount {
  static const storage = FlutterSecureStorage();
  static const _pending = 'atlas-pending-google-merge';
  static const project = 'https://tvefxpmmasoirdypjckq.supabase.co';
  static const publicKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const clientId = String.fromEnvironment('ATLAS_GOOGLE_WEB_CLIENT_ID');
  static Future<void>? _initializeGoogle;
  static Future<bool>? _linking;

  static bool linked(User? user) =>
      user != null &&
      !user.isAnonymous &&
      (user.identities ?? []).any((i) => i.provider == 'google');

  static Future<bool> link(SupabaseClient db) =>
      _linking ??= _link(db).whenComplete(() => _linking = null);

  static Future<bool> _link(SupabaseClient db) async {
    final raw = await storage.read(key: _pending);
    final pending = raw == null
        ? null
        : jsonDecode(raw) as Map<String, dynamic>;
    try {
      await resume(db);
    } on PostgrestException {
      if (pending == null) rethrow;
    } on AuthException {
      if (pending == null) rethrow;
    }
    if (linked((await db.auth.getUser()).user)) {
      await db.auth.refreshSession();
      return true;
    }
    if (clientId.isEmpty) {
      throw const FormatException(
        'Atlas için Google test girişi henüz yapılandırılmadı.',
      );
    }
    final sdk = GoogleSignIn.instance;
    await (_initializeGoogle ??= sdk.initialize(serverClientId: clientId));
    String? idToken;
    try {
      idToken = (await sdk.authenticate()).authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
    if (idToken == null) return false;
    final source = db.auth.currentUser!.id;
    if (pending != null && pending['source'] != source) {
      throw StateError('Misafir oturumu değişti.');
    }
    if (pending == null) {
      await db.rpc('atlas_wallet');
      try {
        final result = await db.auth.linkIdentityWithIdToken(
          provider: OAuthProvider.google,
          idToken: idToken,
        );
        if (result.user?.id != source) throw StateError('Beklenmeyen hesap.');
        await db.auth.refreshSession();
        if (!linked((await db.auth.getUser()).user)) {
          throw StateError('Google kimliği doğrulanamadı.');
        }
        return true;
      } on AuthException catch (e) {
        if (![
          'identity_already_exists',
          'user_already_exists',
          'email_exists',
        ].contains(e.code)) {
          rethrow;
        }
      }
    }
    final response = await db.functions.invoke(
      'atlas-account',
      body: {'action': 'prepare_merge', 'idToken': idToken},
    );
    final journal = Map<String, dynamic>.from(response.data as Map);
    if (pending != null &&
        journal['session']['user']['id'] != pending['session']['user']['id']) {
      throw const FormatException(
        'Başladığın bağlantıyı aynı Google hesabıyla tamamla.',
      );
    }
    journal['source'] = source;
    await storage.write(key: _pending, value: jsonEncode(journal));
    await resume(db);
    return linked(db.auth.currentUser);
  }

  static Future<void> resume(SupabaseClient db) async {
    final raw = await storage.read(key: _pending);
    if (raw == null) return;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final session = Session.fromJson(j['session'])!;
    if (db.auth.currentUser?.id == session.user.id) {
      await storage.delete(key: _pending);
      return;
    }
    if (db.auth.currentUser?.id != j['source']) {
      throw StateError('Misafir oturumu değişti.');
    }
    final second = SupabaseClient(
      project,
      publicKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    try {
      final response = session.isExpired
          ? await second.auth.setSession(session.refreshToken!)
          : await second.auth.recoverSession(jsonEncode(session.toJson()));
      final valid = response.session!;
      if (valid.user.id != session.user.id || !linked(valid.user)) {
        throw StateError('Google kimliği eşleşmedi.');
      }
      j['session'] = valid.toJson();
      await storage.write(key: _pending, value: jsonEncode(j));
      final owner = await second.rpc(
        'atlas_complete_merge',
        params: {'ticket': j['ticket']},
      );
      if (owner != valid.user.id) throw StateError('Hesap birleştirilemedi.');
      await db.auth.recoverSession(jsonEncode(valid.toJson()));
      // Persist the adopted session before retiring the recovery journal.
      await const SecureSessionStorage().persistSession(
        jsonEncode(valid.toJson()),
      );
      await storage.delete(key: _pending);
    } finally {
      await second.dispose();
    }
  }
}
