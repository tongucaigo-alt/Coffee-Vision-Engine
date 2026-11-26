import 'atlas_page_layout.dart';
import 'ai/coffee_cloud.dart';
import 'atlas_account_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'atlas_design.dart';
import 'theme.dart';
import 'user_profile_store.dart';
import 'umay_guide_scope.dart';
import 'umay_guide_catalog.dart';

class UserProfilePage extends StatefulWidget {
  const UserProfilePage({required this.store, super.key});
  final UserProfileStore store;

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  final _name = TextEditingController();
  final _age = TextEditingController();
  String? _ageError;
  int _section = 0;
  ZodiacSign? _zodiac;
  MaritalStatus? _maritalStatus;
  bool _useZodiacInReading = false;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await widget.store.read();
      if (!mounted) return;
      _name.text = profile.addressName;
      _age.text = profile.age?.toString() ?? '';
      _ageError = null;
      _zodiac = profile.zodiac;
      _maritalStatus = profile.maritalStatus;
      _useZodiacInReading = profile.useZodiacInReading;
    } catch (_) {
      if (mounted) {
        _error = 'Bilgilerin okunamadı. Yeniden deneyebilir veya silebilirsin.';
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_loading || _busy || _error != null) return;
    FocusScope.of(context).unfocus();
    final ageText = _age.text.trim();
    final age = ageText.isEmpty ? null : int.tryParse(ageText);
    if (ageText.isNotEmpty && (age == null || age < 18 || age > 120)) {
      setState(() {
        _section = 2;
        _ageError = '18 ile 120 arasında bir yaş yaz.';
      });
      return;
    }
    setState(() {
      _ageError = null;
      _busy = true;
    });
    try {
      await widget.store.save(
        UserProfile(
          addressName: _name.text,
          zodiac: _zodiac,
          useZodiacInReading: _useZodiacInReading,
          age: age,
          maritalStatus: _maritalStatus,
        ),
      );
      if (mounted) {
        _name.text = _name.text.trim();
        showNotice(context, 'Bilgilerin bu cihaza kaydedildi.');
      }
    } catch (_) {
      if (mounted) showNotice(context, 'Kaydedilemedi. Tekrar deneyebilirsin.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_loading || _busy) return;
    setState(() => _busy = true);
    final confirmed = await showAtlasDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bilgilerin silinsin mi?'),
        content: const Text(
          'Hitap adın, burcun, yaşın ve medeni durumun bu cihazdan silinir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    try {
      if (confirmed != true) return;
      await widget.store.delete();
      if (!mounted) return;
      setState(() {
        _section = 0;
        _name.clear();
        _age.clear();
        _ageError = null;
        _zodiac = null;
        _maritalStatus = null;
        _useZodiacInReading = false;
        _error = null;
      });
      showNotice(context, 'Bilgilerin silindi.');
    } catch (_) {
      if (mounted) showNotice(context, 'Silinemedi. Tekrar deneyebilirsin.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => UmayGuideOnce(
    id: 'profile',
    steps: umayProfileSteps,
    ready: !_loading && !_busy && _error == null,
    child: _buildProfile(context),
  );

  static const _sections = ['Hitap adı', 'Burç', 'Yaş', 'Medeni durum'];
  static const _information = [
    'İstersen doldur, istersen boş bırak. Falına her zamanki gibi devam edebilirsin.',
    'Burcunu seçersen falda kullanmayı da seçmiş olursun. Bilmiyorum / Belirtmek istemiyorum ile kaldırabilirsin.',
    'Yaşını yazıp kaydedersen yeni fal yorumunun dilini uyarlamak için yorum hizmetine gönderilir. Boş bırakabilirsin.',
    'Kısa kahve falında hitap adın ve medeni durumun, doldurursan yorum hizmetine gönderilir. Burcunu falda kullanmayı seçtiğinde burç bilgisi de ara sıra gönderilebilir. Boş bıraktığın bilgiler gönderilmez.',
  ];

  void _changeSection(int value) {
    FocusScope.of(context).unfocus();
    setState(() => _section = value);
  }

  Widget _profileField() => switch (_section) {
    0 => TextField(
      key: const ValueKey('profile-name'),
      controller: _name,
      enabled: !_busy && _error == null,
      maxLength: 60,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
      decoration: const InputDecoration(labelText: 'Hitap adı (isteğe bağlı)'),
    ),
    1 => Tooltip(
      message: 'Burç (isteğe bağlı)',
      child: OutlinedButton.icon(
        key: const ValueKey('profile-zodiac'),
        onPressed: !_busy && _error == null ? _chooseZodiac : null,
        icon: const Icon(Icons.expand_more, size: 18),
        label: Text(
          _zodiac?.label ?? 'Bilmiyorum / Belirtmek istemiyorum',
          textAlign: TextAlign.center,
        ),
      ),
    ),
    2 => TextField(
      key: const ValueKey('profile-age'),
      controller: _age,
      enabled: !_busy && _error == null,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      maxLength: 3,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
      onChanged: (_) {
        if (_ageError != null) setState(() => _ageError = null);
      },
      decoration: InputDecoration(
        labelText: 'Yaş (isteğe bağlı)',
        errorText: _ageError,
      ),
    ),
    _ => OutlinedButton.icon(
      key: const ValueKey('profile-marital'),
      onPressed: _busy || _error != null ? null : _chooseMarital,
      icon: const Icon(Icons.expand_more, size: 18),
      label: Text(
        _maritalStatus?.label ?? 'Belirtmek istemiyorum',
        textAlign: TextAlign.center,
      ),
    ),
  };

  Widget _buildProfile(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: !_busy,
      child: atlasScaffold(
        appBar: AppBar(
          title: const Text('Bilgilerim'),
          actions: [
            IconButton(
              tooltip: 'Bilgilerimi sil',
              onPressed: _loading || _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _sections[_section],
                            key: const ValueKey('profile-section-title'),
                            style: const TextStyle(
                              fontFamily: 'Literata',
                              fontSize: 16,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bilgi',
                          onPressed: () => showAtlasDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              scrollable: true,
                              title: Text(_sections[_section]),
                              content: Text(_information[_section]),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Tamam'),
                                ),
                              ],
                            ),
                          ),
                          icon: const Icon(Icons.info_outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : SingleChildScrollView(child: _profileContent()),
                    ),
                    if (keyboard)
                      TextButton.icon(
                        onPressed: () => FocusScope.of(context).unfocus(),
                        icon: const Icon(Icons.keyboard_hide),
                        label: const Text('Tamam'),
                      )
                    else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            key: const ValueKey('profile-previous'),
                            tooltip: 'Önceki bölüm',
                            onPressed: _section == 0 || _busy
                                ? null
                                : () => _changeSection(_section - 1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Text(
                            '${_section + 1} / 4',
                            key: const ValueKey('profile-step'),
                          ),
                          IconButton(
                            key: const ValueKey('profile-next'),
                            tooltip: 'Sonraki bölüm',
                            onPressed: _section == 3 || _busy
                                ? null
                                : () => _changeSection(_section + 1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      const Text(
                        'Doldurdukların fal hizmetine gönderilebilir.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          color: atlasMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      AtlasPrimaryButton(
                        key: const ValueKey('profile-save'),
                        onPressed: _loading || _busy || _error != null
                            ? null
                            : _save,
                        child: Text(_busy ? 'İşleniyor…' : 'Kaydet'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _profileContent() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_error != null) ...[
        AtlasNotice(_error!),
        TextButton(
          onPressed: _busy ? null : _load,
          child: const Text('Yeniden dene'),
        ),
      ],
      _profileField(),
      if (CoffeeCloud.enabled) const AtlasAccountPanel(),
    ],
  );

  Future<void> _chooseMarital() async {
    FocusScope.of(context).unfocus();
    final choice = await showAtlasBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final status in <MaritalStatus?>[
              null,
              ...MaritalStatus.values,
            ])
              ListTile(
                title: Text(status?.label ?? 'Belirtmek istemiyorum'),
                trailing: status == _maritalStatus
                    ? const Icon(Icons.check)
                    : null,
                onTap: () =>
                    Navigator.pop(context, status?.name ?? 'unspecified'),
              ),
          ],
        ),
      ),
    );
    if (mounted && choice != null) {
      setState(
        () => _maritalStatus = MaritalStatus.values
            .where((value) => value.name == choice)
            .firstOrNull,
      );
    }
  }

  Future<void> _chooseZodiac() async {
    if (_busy || _error != null) return;
    FocusScope.of(context).unfocus();
    final choice = await showAtlasBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .75,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Burcun',
                style: TextStyle(fontFamily: 'Literata', fontSize: 22),
              ),
            ),
            for (final sign in <ZodiacSign?>[null, ...ZodiacSign.values])
              ListTile(
                title: Text(
                  sign?.label ?? 'Bilmiyorum / Belirtmek istemiyorum',
                ),
                trailing: sign == _zodiac
                    ? const Icon(Icons.check, color: atlasSageInk)
                    : null,
                onTap: () =>
                    Navigator.pop(context, sign?.name ?? 'unspecified'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    setState(() {
      _zodiac = ZodiacSign.values
          .where((sign) => sign.name == choice)
          .firstOrNull;
      _useZodiacInReading = _zodiac != null;
    });
  }
}
