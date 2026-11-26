import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

final readingRouteObserver = RouteObserver<ModalRoute<dynamic>>();

/// Exactly one on-device voice. No AI request or remote audio service.
class ReadingSpeech extends ChangeNotifier with WidgetsBindingObserver {
  ReadingSpeech._() {
    WidgetsBinding.instance.addObserver(this);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'finished' && call.arguments == _session) {
        _owner = null;
        notifyListeners();
      }
      if (call.method == 'failed' && call.arguments == _session) {
        _owner = null;
        error =
            'Türkçe ses okunamadı. Telefonunun metin okuma ayarlarını kontrol et.';
        notifyListeners();
      }
    });
  }
  static ReadingSpeech? _instance;
  static ReadingSpeech get instance => _instance ??= ReadingSpeech._();
  static const channel = MethodChannel('atlas.app/reading-speech');
  Object? _owner;
  int _session = 0;
  String? error;
  bool owns(Object owner) => identical(_owner, owner);
  Future<void> stop([Object? owner]) async {
    if (owner != null && !owns(owner)) return;
    _session++;
    _owner = null;
    notifyListeners();
    try {
      await channel.invokeMethod<void>('stop');
    } catch (_) {
      /* No platform in unit tests. */
    }
  }

  Future<void> speak(Object owner, String text) async {
    final session = ++_session;
    _owner = owner;
    error = null;
    notifyListeners();
    try {
      final status = await channel.invokeMethod<String>('speak', {
        'text': text,
        'session': session,
      });
      if (session != _session) return;
      if (status != 'started') {
        _owner = null;
        error =
            'Telefonda çevrimdışı Türkçe okuma sesi bulunamadı. Ayarlar → Metin okuma bölümünden Türkçe ses verilerini indirip yeniden dene.';
        notifyListeners();
      }
    } catch (_) {
      if (session != _session) return;
      _owner = null;
      error =
          'Sesli okuma bu cihazda kullanılamıyor. Telefonunun Türkçe metin okuma ayarlarını kontrol et.';
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(stop());
  }
}

class ReadingSpeechButton extends StatefulWidget {
  const ReadingSpeechButton(this.text, {super.key});
  final String text;
  @override
  State<ReadingSpeechButton> createState() => _ReadingSpeechButtonState();
}

class _ReadingSpeechButtonState extends State<ReadingSpeechButton>
    with RouteAware {
  final _owner = Object();
  late final _speech = ReadingSpeech.instance;
  ModalRoute<dynamic>? _route;
  bool _requested = false;
  @override
  void initState() {
    super.initState();
    _speech.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      readingRouteObserver.unsubscribe(this);
      _route = route;
      if (route != null) readingRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didUpdateWidget(ReadingSpeechButton old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) unawaited(_speech.stop(_owner));
  }

  @override
  void didPushNext() => unawaited(_speech.stop(_owner));
  @override
  void didPop() => unawaited(_speech.stop(_owner));
  @override
  void dispose() {
    readingRouteObserver.unsubscribe(this);
    _speech.removeListener(_changed);
    unawaited(_speech.stop(_owner));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final speaking = _speech.owns(_owner);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () {
            _requested = true;
            unawaited(
              speaking
                  ? _speech.stop(_owner)
                  : _speech.speak(_owner, widget.text),
            );
          },
          icon: Icon(
            speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
          ),
          label: Text(speaking ? 'Dinlemeyi durdur' : 'Sesli dinle'),
        ),
        if (_requested && _speech.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_speech.error!),
          ),
      ],
    );
  }
}
