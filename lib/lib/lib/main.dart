import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kSeed = Color(0xFF6C4CF5);
const kTeal = Color(0xFF19C3B1);
final _money = NumberFormat('#,###');
final _dateFmt = DateFormat('yyyy-MM-dd');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store();
  await store.load();
  runApp(KarApp(store: store));
}

class Job {
  final String id;
  final String type;
  final double price;
  final String cur;
  final DateTime date;
  final String note;

  const Job({
    required this.id,
    required this.type,
    required this.price,
    required this.cur,
    required this.date,
    required this.note,
  });

  factory Job.fromJson(Map<String, dynamic> m) => Job(
        id: (m['id'] ?? '').toString(),
        type: (m['type'] ?? '').toString(),
        price: ((m['price'] ?? 0) as num).toDouble(),
        cur: (m['cur'] ?? 'دینار').toString(),
        date: DateTime.tryParse((m['date'] ?? '').toString()) ?? DateTime.now(),
        note: (m['note'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'price': price,
        'cur': cur,
        'date': date.toIso8601String(),
        'note': note,
      };
}

class Store extends ChangeNotifier {
  List<Job> jobs = [];
  late SharedPreferences _p;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final s = _p.getString('jobs');
    if (s != null) {
      try {
        jobs = (jsonDecode(s) as List)
            .map((e) => Job.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {}
    }
    _sort();
  }

  void _sort() => jobs.sort((a, b) => b.date.compareTo(a.date));

  void _commit() {
    _sort();
    _p.setString('jobs', jsonEncode(jobs.map((j) => j.toJson()).toList()));
    notifyListeners();
  }

  void upsert(Job j) {
    final i = jobs.indexWhere((x) => x.id == j.id);
    if (i >= 0) {
      jobs[i] = j;
    } else {
      jobs.add(j);
    }
    _commit();
  }

  void remove(String id) {
    jobs.removeWhere((j) => j.id == id);
    _commit();
  }

  String export() => jsonEncode({
        'app': 'kar',
        'v': 1,
        'jobs': jobs.map((j) => j.toJson()).toList(),
      });

  int import(String text) {
    final o = jsonDecode(text.trim());
    final list = (o is Map ? o['jobs'] : o) as List;
    final have = jobs.map((j) => j.id).toSet();
    var n = 0;
    for (final e in list) {
      final j = Job.fromJson(Map<String, dynamic>.from(e as Map));
      if (j.id.isEmpty || have.contains(j.id)) continue;
      jobs.add(j);
      have.add(j.id);
      n++;
    }
    _commit();
    return n;
  }
}

class KarApp extends StatelessWidget {
  final Store store;
  const KarApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'کارەکانم',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kSeed),
        scaffoldBackgroundColor: const Color(0xFFF4F3FF),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kSeed, brightness: Brightness.dark),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: HomePage(store: store),
    );
  }
}

class HomePage extends StatefulWidget {
  final Store store;
  const HomePage({super.key, required this.store});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _q = '';

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _openForm([Job? job]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => JobForm(store: widget.store, job: job),
    );
  }

  Future<void> _confirmDelete(Job j) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سڕینەوە'),
        content: Text('«${j.type}» بسڕدرێتەوە؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('بەڵێ')),
        ],
      ),
    );
    if (ok == true) widget.store.remove(j.id);
  }

  Future<void> _backup() async {
    await Share.share(widget.store.export(), subject: 'کۆپی کارەکانم');
  }

  Future<void> _restore() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('گەڕاندنەوەی زانیاری'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('ئیمەیڵی کۆپییەکەت بکەرەوە، دەقەکەی Copy بکە و لێرە بیلکێنە.'),
            const SizedBox(height: 8),
            TextField(
              controller: c,
              maxLines: 4,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            TextButton.icon(
              onPressed: () async {
                final d = await Clipboard.getData('text/plain');
                c.text = d?.text ?? '';
              },
              icon: const Icon(Icons.paste),
              label: const Text('لکاندن لە کلیپبۆرد'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('گەڕاندنەوە')),
        ],
      ),
    );
    if (!mounted || text == null || text.trim().isEmpty) return;
    try {
      final n = widget.store.import(text);
      _snack('$n کار گەڕێندرایەوە');
    } catch (_) {
      _snack('دەقەکە دروست نییە');
    }
  }

  Widget _tile(Job j) {
    final first = j.type.isEmpty ? '?' : String.fromCharCode(j.type.runes.first);
    final sub = j.note.isEmpty
        ? _dateFmt.format(j.date)
        : '${_dateFmt.format(j.date)} • ${j.note}';
    return Card(
      margin: const EdgeInsets.only(top: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        onTap: () => _openForm(j),
        leading: CircleAvatar(
          backgroundColor: kSeed,
          foregroundColor: Colors.white,
          child: Text(first),
        ),
        title: Text(j.type, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text('${_money.format(j.price)} ${j.cur}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              color: Colors.redAccent,
              onPressed: () => _confirmDelete(j),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🛠️ کارەکانم'),
        backgroundColor: Colors.transparent,
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'backup') _backup();
              if (v == 'restore') _restore();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'backup', child: Text('📤 پاراستن بۆ Gmail / Drive')),
              PopupMenuItem(value: 'restore', child: Text('📥 گەڕاندنەوەی زانیاری')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('کارێکی نوێ'),
      ),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final jobs = widget.store.jobs;
          final q = _q.trim().toLowerCase();
          final shown = q.isEmpty
              ? jobs
              : jobs
                  .where((j) =>
                      j.type.toLowerCase().contains(q) || j.note.toLowerCase().contains(q))
                  .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              _Summary(jobs: jobs),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: 'گەڕان…',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(jobs.isEmpty
                        ? 'هێشتا هیچ کارێکت تۆمار نەکردووە 🛠️'
                        : 'هیچ ئەنجامێک نەدۆزرایەوە'),
                  ),
                ),
              ...shown.map(_tile),
            ],
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final List<Job> jobs;
  const _Summary({required this.jobs});

  @override
  Widget build(BuildContext context) {
    final sums = <String, double>{};
    for (final j in jobs) {
      sums[j.cur] = (sums[j.cur] ?? 0) + j.price;
    }
    if (sums.isEmpty) sums['دینار'] = 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [kSeed, kTeal],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('کۆی داهات', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 4),
          ...sums.entries.map(
            (e) => Text('${_money.format(e.value)} ${e.key}',
                style: const TextStyle(
                    color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 8),
          Text('${jobs.length} کار تۆمارکراوە',
              style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

class JobForm extends StatefulWidget {
  final Store store;
  final Job? job;
  const JobForm({super.key, required this.store, this.job});

  @override
  State<JobForm> createState() => _JobFormState();
}

class _JobFormState extends State<JobForm> {
  late final TextEditingController _type =
      TextEditingController(text: widget.job?.type ?? '');
  late final TextEditingController _price = TextEditingController(
      text: widget.job == null
          ? ''
          : widget.job!.price.toString().replaceAll(RegExp(r'\.0$'), ''));
  late final TextEditingController _note =
      TextEditingController(text: widget.job?.note ?? '');
  late String _cur = widget.job?.cur ?? 'دینار';
  late DateTime _date = widget.job?.date ?? DateTime.now();
  String? _err;

  @override
  void dispose() {
    _type.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = d);
  }

  void _save() {
    final type = _type.text.trim();
    final price = double.tryParse(_price.text.trim().replaceAll(',', ''));
    if (type.isEmpty) {
      setState(() => _err = 'جۆری کار بنووسە');
      return;
    }
    if (price == null || price < 0) {
      setState(() => _err = 'نرخێکی دروست بنووسە');
      return;
    }
    widget.store.upsert(Job(
      id: widget.job?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      price: price,
      cur: _cur,
      date: _date,
      note: _note.text.trim(),
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.job == null ? 'کارێکی نوێ' : 'دەستکاریکردنی کار',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _type,
              decoration: const InputDecoration(
                labelText: 'جۆری کار',
                hintText: 'نموونە: چاککردنەوەی مۆبایل',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'نرخ',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'دینار', label: Text('دینار')),
                ButtonSegment(value: '\$', label: Text('\$')),
              ],
              selected: {_cur},
              onSelectionChanged: (s) => setState(() => _cur = s.first),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today),
              label: Text(_dateFmt.format(_date)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'تێبینی (ئارەزوومەندانە)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_err != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_err!, style: const TextStyle(color: Colors.redAccent)),
              ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _save,
              child: const Text('پاشەکەوتکردن'),
            ),
          ],
        ),
      ),
    );
  }
}
