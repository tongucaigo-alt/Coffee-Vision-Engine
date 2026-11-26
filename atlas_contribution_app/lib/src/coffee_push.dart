import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'ai/coffee_cloud.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show HttpMethod;

class CoffeePush {
  static final navigator = GlobalKey<NavigatorState>();
  static Future<bool>? _initializing;
  static String? _pending, _visible;
  static Future<bool> initialize() => _initializing ??= _setup().then(
    (ready) {
      if (!ready) _initializing = null;
      return ready;
    },
    onError: (Object _) {
      _initializing = null;
      return false;
    },
  );

  static Future<bool> _setup() async {
    if (Firebase.apps.isEmpty) {
      try {
        await Firebase.initializeApp();
      } catch (_) {
        final db = await CoffeeCloud.client();
        final response = await db.functions.invoke(
          'atlas-coffee/push-config',
          method: HttpMethod.get,
          headers: {
            'X-Atlas-Package': (await PackageInfo.fromPlatform()).packageName,
          },
        );
        final v = response.data['android'];
        if (v == null) return false;
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: v['apiKey'],
            appId: v['appId'],
            messagingSenderId: v['messagingSenderId'],
            projectId: v['projectId'],
          ),
        );
      }
    }
    FirebaseMessaging.onMessageOpenedApp.listen(_onOpen);
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _onOpen(initial);
    return true;
  }

  static Future<String?> deviceForReading() async {
    try {
      if (!await initialize().timeout(const Duration(seconds: 5))) return null;
      final permission = await FirebaseMessaging.instance.requestPermission();
      if (permission.authorizationStatus != AuthorizationStatus.authorized) {
        return null;
      }
      // The HTTP v1 message.token field requires an FCM registration token.
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken().timeout(
        const Duration(seconds: 6),
      );
    } catch (_) {
      return null;
    }
  }

  static void _onOpen(RemoteMessage message) {
    final id = message.data['jobId'];
    if (id is! String || !RegExp(r'^[a-f0-9-]{36}$').hasMatch(id)) return;
    _pending = id;
    openPending();
  }

  static void openPending() {
    final nav = navigator.currentState;
    final id = _pending;
    if (nav == null || id == null) return;
    _pending = null;
    if (_visible == id) return;
    _visible = id;
    nav
        .push<void>(MaterialPageRoute(builder: (_) => _SavedCoffee(job: id)))
        .whenComplete(() {
          if (_visible == id) _visible = null;
        });
  }
}

class _SavedCoffee extends StatefulWidget {
  const _SavedCoffee({required this.job});
  final String job;
  @override
  State<_SavedCoffee> createState() => _SavedCoffeeState();
}

class _SavedCoffeeState extends State<_SavedCoffee> {
  late Future<String?> reading = _load();
  Future<String?> _load() async {
    final db = await CoffeeCloud.client();
    final row = await db
        .from('coffee_requests')
        .select('answer')
        .eq('job_id', widget.job)
        .eq('state', 'completed')
        .eq('kind', 'coffee')
        .maybeSingle();
    return row?['answer']?['text'] as String?;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kahve falın')),
    body: SafeArea(
      child: FutureBuilder<String?>(
        future: reading,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                child: const Text('Tekrar yükle'),
                onPressed: () => setState(() => reading = _load()),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              SelectableText(snapshot.data ?? 'Bu hesapta bu fal bulunamadı.'),
            ],
          );
        },
      ),
    ),
  );
}
