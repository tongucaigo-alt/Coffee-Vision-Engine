import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../secure_session.dart';
import '../atlas_account.dart';
import 'ai_store.dart';
import 'ai_contract.dart';

class CoffeeCloud {
  static const enabled = bool.fromEnvironment('ATLAS_COFFEE_CLOUD');
  static const _url = 'https://tvefxpmmasoirdypjckq.supabase.co';
  static const _key = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const mobile = bool.fromEnvironment('ATLAS_MOBILE_COFFEE');
  static const mobileProfile = AiProfile(
    id: 'atlas-mobile',
    name: 'Atlas',
    url: '$_url/functions/v1/atlas-coffee',
    model: 'atlas',
    provider: AiProvider.atlas,
  );
  static bool isMobile(AiProfile p) =>
      mobile &&
      p.id == mobileProfile.id &&
      p.url == mobileProfile.url &&
      p.provider == AiProvider.atlas;
  static Future<SupabaseClient>? _initializing;

  static Future<SupabaseClient> client() async {
    try {
      return await (_initializing ??= _connect());
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  static Future<SupabaseClient> _connect() async {
    await Supabase.initialize(
      url: _url,
      publishableKey: _key,
      authOptions: const FlutterAuthClientOptions(
        localStorage: SecureSessionStorage(),
      ),
    );
    final db = Supabase.instance.client;
    if (db.auth.currentSession == null) await db.auth.signInAnonymously();
    try {
      await AtlasAccount.resume(db);
    } catch (_) {
      // A failed network request keeps the recovery journal for the next attempt.
    }
    if (kDebugMode) {
      final fingerprint = sha256.convert(utf8.encode(db.auth.currentUser!.id));
      debugPrint('Atlas coffee guest fingerprint $fingerprint');
    }
    return db;
  }

  static bool uses(AiProfile profile) =>
      enabled &&
      profile.provider == AiProvider.atlas &&
      (mobile
          ? isMobile(profile)
          : profile.url == 'http://127.0.0.1:8787' &&
                profile.id == 'atlas-usb');

  static Future<String> accessToken() async {
    final db = await client();
    if (db.auth.currentSession!.isExpired) await db.auth.refreshSession();
    return db.auth.currentSession!.accessToken;
  }

  // Local drafts carry the photo, focus and UI history. Reopening one only
  // reads its server result; it never submits a generation request.
  static Future<void> restore(
    AiStore store, {
    String? unfinishedSession,
  }) async {
    final db = await client();
    final owner = db.auth.currentUser!.id;
    final local = (await store.read())['results'] as List;
    for (final row in local.cast<Map>()) {
      if (unfinishedSession != null &&
          (row['sessionId'] != unfinishedSession ||
              row['state'] == 'completed')) {
        continue;
      }
      final answers = row['answers'] as List;
      final legacyTest = answers.any(
        (a) => a['profileId'] == 'atlas-usb' && a['jobId'] != null,
      );
      if (row['cloudOwner'] == null && !legacyTest) {
        continue;
      }
      final remote = await db
          .from('coffee_requests')
          .select('job_id,state,answer')
          .eq('request_id', row['id'] as String)
          .eq('owner_id', row['originOwner'] ?? row['cloudOwner'] ?? owner)
          .maybeSingle();
      if (remote == null) continue;
      if (remote['state'] == 'queued' && row['state'] != 'interrupted') {
        await store.saveResult({
          ...Map<String, dynamic>.from(row),
          'state': 'interrupted',
        });
      }
      if (remote['state'] != 'completed') continue;
      final answer = Map<String, dynamic>.from(remote['answer'] as Map);
      if (answer['model'] != 'kimi-k3.1-pro' ||
          answer['promptVersion'] != 'atlas-fortune-prompt-v24') {
        continue;
      }
      await store.saveResult({
        ...Map<String, dynamic>.from(row),
        'cloudOwner': owner,
        'originOwner': row['originOwner'] ?? row['cloudOwner'] ?? owner,
        'state': 'completed',
        'answers': [
          {
            ...answer,
            'jobId': remote['job_id'],
            'profileId': mobile ? mobileProfile.id : 'atlas-usb',
            'profileName': 'Atlas',
            'profileUrl': mobile ? mobileProfile.url : 'http://127.0.0.1:8787',
          },
        ],
      });
      if (kDebugMode) {
        debugPrint('Atlas coffee restored from Frankfurt ${remote['job_id']}');
      }
    }
  }
}
