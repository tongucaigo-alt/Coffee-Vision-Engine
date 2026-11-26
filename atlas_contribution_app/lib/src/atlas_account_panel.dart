import 'package:flutter/material.dart';
import 'ai/coffee_cloud.dart';
import 'dream_stone_pages.dart';
import 'dream_stone_wallet.dart';

class AtlasAccountPanel extends StatefulWidget {
  const AtlasAccountPanel({super.key});
  @override
  State<AtlasAccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends State<AtlasAccountPanel> {
  final wallet = DreamStoneWallet.instance;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    wallet.refresh().catchError((Object _) {});
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        showUmayNotice(
          context,
          e is FormatException
              ? e.message
              : 'İşlem tamamlanamadı. Tekrar deneyebilirsin.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: wallet,
    builder: (context, _) => Column(
      children: [
        ListTile(
          title: Text(
            wallet.google ? 'Google hesabın bağlı' : 'Misafir hesabı',
          ),
          subtitle: Text('${wallet.balance} Rüya Taşı'),
          trailing: wallet.google
              ? const Icon(Icons.verified_outlined)
              : TextButton(
                  onPressed: busy
                      ? null
                      : () => run(() async {
                          if (await wallet.connect() && context.mounted) {
                            showUmayNotice(context, 'Google hesabın bağlandı.');
                          }
                        }),
                  child: const Text('Google ile bağla'),
                ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await openStoneStore(context, wallet);
                    }),
              child: const Text('Taş mağazası'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      final db = await CoffeeCloud.client();
                      if (!context.mounted) return;
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _AccountReadings(
                            fetch: (from) async => await db
                                .from('coffee_requests')
                                .select('job_id,kind,answer,created_at')
                                .eq('state', 'completed')
                                .order('created_at', ascending: false)
                                .order('job_id')
                                .range(from, from + 24),
                          ),
                        ),
                      );
                    }),
              child: const Text('Hesabımdaki fallar'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _AccountReadings extends StatefulWidget {
  const _AccountReadings({required this.fetch});
  final Future<List<Map<String, dynamic>>> Function(int) fetch;
  @override
  State<_AccountReadings> createState() => _ReadingList();
}

class _ReadingList extends State<_AccountReadings> {
  final rows = <Map<String, dynamic>>[];
  bool loading = false, more = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final batch = await widget.fetch(rows.length);
      if (!mounted) return;
      rows.addAll(batch);
      more = batch.length == 25;
    } catch (_) {
      error = 'Kayıtlar okunamadı.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Hesabımdaki fallar')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (rows.isEmpty && !loading && error == null)
          const Text('Henüz kayıtlı falın yok.'),
        for (final r in rows)
          ExpansionTile(
            key: ValueKey(r['job_id']),
            title: Text(
              r['kind'] == 'coffee'
                  ? 'Kahve falı'
                  : r['kind'] == 'daily'
                  ? 'Günün Kartı'
                  : 'Üç kart Tarot',
            ),
            subtitle: Text((r['created_at'] as String).split('T').first),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(r['answer']['text']),
              ),
            ],
          ),
        if (error != null) Text(error!),
        if (loading) const Center(child: CircularProgressIndicator()),
        if (more && !loading)
          TextButton(
            onPressed: load,
            child: Text(error == null ? 'Daha fazla' : 'Tekrar dene'),
          ),
      ],
    ),
  );
}
