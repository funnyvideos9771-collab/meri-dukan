import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';

// ------------------------------------------------------------- models
class KEntry {
  String id, note, itemId;
  double amount, q;
  bool udhaar; // true = udhaar diya, false = paisa mila
  int ts, saleTs;
  KEntry({
    required this.id,
    required this.amount,
    required this.udhaar,
    required this.ts,
    this.note = '',
    this.itemId = '',
    this.q = 0,
    this.saleTs = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id, 'amount': amount, 'udhaar': udhaar, 'ts': ts,
        'note': note, 'itemId': itemId, 'q': q, 'saleTs': saleTs,
      };

  factory KEntry.fromJson(Map<String, dynamic> j) => KEntry(
        id: j['id'].toString(),
        amount: (j['amount'] as num).toDouble(),
        udhaar: j['udhaar'] == true,
        ts: (j['ts'] as num).toInt(),
        note: (j['note'] ?? '').toString(),
        itemId: (j['itemId'] ?? '').toString(),
        q: (j['q'] as num?)?.toDouble() ?? 0,
        saleTs: (j['saleTs'] as num?)?.toInt() ?? 0,
      );
}

class Customer {
  String id, name, phone, address;
  double limit;
  List<KEntry> entries;
  Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.limit = 0,
    List<KEntry>? entries,
  }) : entries = entries ?? [];

  // plus = customer se lena hai, minus = customer ko dena hai
  double get balance => entries.fold(0.0, (s, e) => s + (e.udhaar ? e.amount : -e.amount));
  int get lastTs => entries.fold(0, (m, e) => e.ts > m ? e.ts : m);

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'phone': phone, 'address': address, 'limit': limit,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
        id: j['id'].toString(),
        name: j['name'].toString(),
        phone: (j['phone'] ?? '').toString(),
        address: (j['address'] ?? '').toString(),
        limit: (j['limit'] as num?)?.toDouble() ?? 0,
        entries: ((j['entries'] ?? []) as List)
            .map((e) => KEntry.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

// ------------------------------------------------------------ helpers
String newId() => DateTime.now().microsecondsSinceEpoch.toString();

String dmy(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
}

String balanceText(double b) {
  if (b > 0.005) return 'Aapka baaki: ${money(b)}';
  if (b < -0.005) return 'Aapka jama (advance): ${money(-b)}';
  return 'Hisab barabar hai';
}

String waPhone(String p) {
  var d = p.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  if (d.length == 10) d = '91$d';
  return d;
}

void toast(BuildContext context, String m) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
}

Future<bool> confirm(BuildContext context, String title, String body) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF151A33),
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nahi')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Haan')),
      ],
    ),
  );
  return ok == true;
}

Future<void> sendMessage(BuildContext context, String phone, String msg) async {
  final num = waPhone(phone);
  if (num.length < 11) {
    await Clipboard.setData(ClipboardData(text: msg));
    if (context.mounted) toast(context, 'Mobile number sahi nahi hai. Message copy ho gaya.');
    return;
  }
  final how = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: const Color(0xFF12162B),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(msg)),
          ListTile(
              leading: const Icon(Icons.chat, color: kGreen),
              title: const Text('WhatsApp par bhejein'),
              onTap: () => Navigator.pop(ctx, 'wa')),
          ListTile(
              leading: const Icon(Icons.sms, color: kTeal),
              title: const Text('SMS bhejein'),
              onTap: () => Navigator.pop(ctx, 'sms')),
          ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Abhi nahi'),
              onTap: () => Navigator.pop(ctx)),
        ]),
      ),
    ),
  );
  if (how == null) return;
  final text = Uri.encodeComponent(msg);
  final uri = Uri.parse(how == 'wa' ? 'https://wa.me/$num?text=$text' : 'sms:+$num?body=$text');
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok) {
    await Clipboard.setData(ClipboardData(text: msg));
    if (context.mounted) toast(context, 'App nahi khula. Message copy ho gaya.');
  }
}

Future<Customer?> customerForm(BuildContext context, {Customer? edit}) {
  final name = TextEditingController(text: edit?.name ?? '');
  final phone = TextEditingController(text: edit?.phone ?? '');
  final address = TextEditingController(text: edit?.address ?? '');
  final limit = TextEditingController(text: edit == null || edit.limit == 0 ? '' : qty(edit.limit));
  return showDialog<Customer>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF151A33),
      title: Text(edit == null ? 'Naya Customer' : 'Customer Badlein'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: dec('Naam', icon: Icons.person)),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: dec('Mobile number', icon: Icons.phone)),
          const SizedBox(height: 10),
          TextField(controller: address, decoration: dec('Pata (marzi)', icon: Icons.home)),
          const SizedBox(height: 10),
          TextField(
              controller: limit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: dec('Udhaar limit (marzi)', icon: Icons.speed)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              final c = edit ?? Customer(id: newId(), name: '');
              c.name = name.text.trim();
              c.phone = phone.text.trim();
              c.address = address.text.trim();
              c.limit = double.tryParse(limit.text) ?? 0;
              Navigator.pop(ctx, c);
            },
            child: const Text('Save')),
      ],
    ),
  );
}

// ------------------------------------------------------- khata list
class KhataPage extends StatefulWidget {
  final String shop;
  final List<Customer> customers;
  final List<Item> items;
  final List<Sale> sales;
  final VoidCallback onChanged;
  final VoidCallback onBackup, onRestore;
  const KhataPage({
    super.key,
    required this.shop,
    required this.customers,
    required this.items,
    required this.sales,
    required this.onChanged,
    required this.onBackup,
    required this.onRestore,
  });
  @override
  State<KhataPage> createState() => _KhataPageState();
}

class _KhataPageState extends State<KhataPage> {
  final search = TextEditingController();
  int filter = 0, sort = 0;

  Future<void> _open(Customer c) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CustomerPage(
          shop: widget.shop,
          customer: c,
          customers: widget.customers,
          items: widget.items,
          sales: widget.sales,
          onChanged: widget.onChanged,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _total(String label, double v, Color c) => Expanded(
        child: glass(
          colors: [c.withOpacity(0.28), Colors.black.withOpacity(0.40)],
          child: Column(children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 4),
            FittedBox(child: Text(money(v), style: TextStyle(color: c, fontSize: 21, fontWeight: FontWeight.w900))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    double lena = 0, dena = 0;
    for (final c in widget.customers) {
      final b = c.balance;
      if (b > 0) {
        lena += b;
      } else {
        dena -= b;
      }
    }
    final q = search.text.trim().toLowerCase();
    final shown = widget.customers.where((c) {
      final b = c.balance;
      if (filter == 1 && b <= 0.005) return false;
      if (filter == 2 && b >= -0.005) return false;
      if (filter == 3 && b.abs() > 0.005) return false;
      return q.isEmpty || c.name.toLowerCase().contains(q) || c.phone.contains(q);
    }).toList();
    shown.sort((a, b) {
      if (sort == 1) return b.balance.compareTo(a.balance);
      if (sort == 2) return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return b.lastTs.compareTo(a.lastTs);
    });

    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          child: Row(children: [
            const Icon(Icons.menu_book, color: kTeal),
            const SizedBox(width: 10),
            const Expanded(child: Text('KHATA BOOK', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2))),
            PopupMenuButton<int>(
              onSelected: (v) => v == 0 ? widget.onBackup() : widget.onRestore(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 0, child: Text('Backup copy karein')),
                PopupMenuItem(value: 1, child: Text('Backup se wapas laayein')),
              ],
            ),
          ]),
        ),
      ),
      Row(children: [
        _total('Lena hai', lena, kRed),
        const SizedBox(width: 10),
        _total('Dena hai', dena, kGreen),
      ]),
      SizedBox(
        height: 52,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: kTeal, foregroundColor: Colors.black),
          icon: const Icon(Icons.person_add),
          label: const Text('Naya Customer', style: TextStyle(fontWeight: FontWeight.w900)),
          onPressed: () async {
            final c = await customerForm(context);
            if (c == null || !mounted) return;
            widget.customers.add(c);
            widget.onChanged();
            await _open(c);
          },
        ),
      ),
      const SizedBox(height: 12),
      TextField(controller: search, onChanged: (_) => setState(() {}), decoration: dec('Naam ya mobile se dhundhein', icon: Icons.search)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        for (final f in const ['Sab', 'Lena', 'Dena', 'Barabar'].asMap().entries)
          ChoiceChip(label: Text(f.value), selected: filter == f.key, onSelected: (_) => setState(() => filter = f.key)),
      ]),
      Wrap(spacing: 8, children: [
        for (final f in const ['Haal ke', 'Zyada baaki', 'Naam A-Z'].asMap().entries)
          ChoiceChip(label: Text(f.value), selected: sort == f.key, onSelected: (_) => setState(() => sort = f.key)),
      ]),
      const SizedBox(height: 10),
      if (shown.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Koi customer nahi mila'))),
      for (final c in shown)
        glass(
          onTap: () => _open(c),
          child: Row(children: [
            CircleAvatar(backgroundColor: kPurple, child: Text(c.name.isEmpty ? '?' : c.name[0].toUpperCase())),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(c.entries.isEmpty ? 'Koi entry nahi' : 'Aakhri entry ${dmy(c.lastTs)}',
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
                if (c.limit > 0 && c.balance > c.limit)
                  const Text('Limit paar ho gayi', style: TextStyle(color: kOrange, fontSize: 12)),
              ]),
            ),
            Text(money(c.balance.abs()),
                style: TextStyle(color: c.balance > 0.005 ? kRed : kGreen, fontSize: 17, fontWeight: FontWeight.w900)),
          ]),
        ),
    ]);
  }
}

// -------------------------------------------------------- customer page
class CustomerPage extends StatefulWidget {
  final String shop;
  final Customer customer;
  final List<Customer> customers;
  final List<Item> items;
  final List<Sale> sales;
  final VoidCallback onChanged;
  const CustomerPage({
    super.key,
    required this.shop,
    required this.customer,
    required this.customers,
    required this.items,
    required this.sales,
    required this.onChanged,
  });
  @override
  State<CustomerPage> createState() => _CustomerPageState();
}

class _CustomerPageState extends State<CustomerPage> {
  Customer get c => widget.customer;

  void _changed() {
    widget.onChanged();
    if (mounted) setState(() {});
  }

  List<KEntry> get _ordered => [...c.entries]..sort((a, b) => a.ts.compareTo(b.ts));

  String _entryMessage(KEntry e) => 'Namaste ${c.name} ji,\n'
      '${widget.shop}\n'
      '${dmy(e.ts)}: ${e.udhaar ? 'Udhaar' : 'Jama (paisa mila)'} ${money(e.amount)}\n'
      '${e.note.isEmpty ? '' : 'Vivaran: ${e.note}\n'}'
      '${balanceText(c.balance)}\n'
      'Dhanyavaad.';

  String _statement() {
    final all = _ordered;
    final last = all.length > 15 ? all.sublist(all.length - 15) : all;
    final lines = last
        .map((e) => '${dmy(e.ts)}  ${e.udhaar ? 'Udhaar' : 'Jama'} ${money(e.amount)}${e.note.isEmpty ? '' : ' (${e.note})'}')
        .join('\n');
    return 'Namaste ${c.name} ji,\n${widget.shop} - aapka hisab\n\n'
        '${all.length > 15 ? 'Aakhri 15 entry:\n' : ''}$lines\n\n${balanceText(c.balance)}';
  }

  Future<void> _entry({required bool udhaar, KEntry? edit}) async {
    final amount = TextEditingController(text: edit == null ? '' : qty(edit.amount));
    final note = TextEditingController(text: edit?.note ?? '');
    var date = edit == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(edit.ts);
    final linked = edit != null && edit.itemId.isNotEmpty;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: const Color(0xFF151A33),
          title: Text(udhaar ? 'Udhaar diya' : 'Paisa mila'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: amount,
                  autofocus: !linked,
                  enabled: !linked,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  decoration: dec('Rakam', suffix: '₹')),
              const SizedBox(height: 10),
              TextField(controller: note, decoration: dec('Vivaran (marzi)', icon: Icons.note)),
              const SizedBox(height: 10),
              if (!linked)
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today),
                  label: Text(dmy(date.millisecondsSinceEpoch)),
                  onPressed: () async {
                    final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime.now());
                    if (d != null) {
                      setS(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute, date.second, date.millisecond));
                    }
                  },
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
                onPressed: () {
                  if ((double.tryParse(amount.text) ?? 0) > 0) Navigator.pop(ctx, true);
                },
                child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    final e = edit ?? KEntry(id: newId(), amount: 0, udhaar: udhaar, ts: 0);
    e.amount = double.parse(amount.text);
    e.note = note.text.trim();
    e.ts = date.millisecondsSinceEpoch;
    if (edit == null) c.entries.add(e);
    _changed();
    await sendMessage(context, c.phone, _entryMessage(e));
  }

  // Master list se saman udhaar: stock ghatega aur bikri me bhi judega
  Future<void> _itemUdhaar() async {
    var find = '';
    final it = await showDialog<Item>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final list = widget.items.where((i) => i.stock > 0 && i.name.toLowerCase().contains(find.toLowerCase())).toList();
        return AlertDialog(
          backgroundColor: const Color(0xFF151A33),
          title: const Text('Saman chunein'),
          content: SizedBox(
            width: double.maxFinite,
            height: 360,
            child: Column(children: [
              TextField(onChanged: (v) => setS(() => find = v), decoration: dec('Item dhundhein', icon: Icons.search)),
              Expanded(
                child: ListView(children: [
                  for (final i in list)
                    ListTile(
                      title: Text(i.name),
                      subtitle: Text('${money(i.sell)}  •  Stock ${qty(i.stock)} ${i.unit}'),
                      onTap: () => Navigator.pop(ctx, i),
                    ),
                ]),
              ),
            ]),
          ),
        );
      }),
    );
    if (it == null || !mounted) return;

    final qc = TextEditingController();
    final n = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151A33),
        title: Text('${it.name} kitna diya?'),
        content: TextField(
            controller: qc,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            decoration: dec('Matra', suffix: it.unit)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(qc.text)), child: const Text('OK')),
        ],
      ),
    );
    if (n == null || n <= 0 || !mounted) return;
    if (n > it.stock) {
      toast(context, 'Stock sirf ${qty(it.stock)} ${it.unit} hai');
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = KEntry(
      id: newId(),
      amount: it.sell * n,
      udhaar: true,
      ts: now,
      saleTs: now,
      itemId: it.id,
      q: n,
      note: '${it.name} ${qty(n)} ${it.unit}',
    );
    it.stock -= n;
    widget.sales.add(Sale(name: it.name, unit: it.unit, qty: n, buy: it.buy, sell: it.sell, ts: now));
    c.entries.add(e);
    _changed();
    await sendMessage(context, c.phone, _entryMessage(e));
  }

  Future<void> _deleteEntry(KEntry e) async {
    final linked = e.itemId.isNotEmpty;
    final ok = await confirm(context, 'Entry hatani hai?',
        '${money(e.amount)} ${dmy(e.ts)}${linked ? '\nSaman stock me wapas jud jayega.' : ''}');
    if (!ok) return;
    if (linked) {
      for (final i in widget.items.where((i) => i.id == e.itemId)) {
        i.stock += e.q;
      }
      widget.sales.removeWhere((s) => s.ts == e.saleTs);
    }
    c.entries.remove(e);
    _changed();
  }

  Widget _action(String label, IconData icon, Color color, VoidCallback onTap) => Expanded(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.black, minimumSize: const Size(0, 50)),
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: FittedBox(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    var running = 0.0;
    final rows = <MapEntry<KEntry, double>>[];
    for (final e in _ordered) {
      running += e.udhaar ? e.amount : -e.amount;
      rows.add(MapEntry(e, running));
    }
    final b = c.balance;

    return Scaffold(
      backgroundColor: kBg1,
      appBar: AppBar(
        backgroundColor: kBg2,
        title: Text(c.name),
        actions: [
          IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () async {
                if (await customerForm(context, edit: c) != null) _changed();
              }),
          IconButton(
              icon: const Icon(Icons.delete, color: kRed),
              onPressed: () async {
                final ok = await confirm(context, 'Customer hatana hai?',
                    '${c.name} ka poora khata mit jayega.\n${balanceText(b)}');
                if (!ok || !mounted) return;
                widget.customers.remove(c);
                widget.onChanged();
                Navigator.of(this.context).pop();
              }),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        glass(
          colors: [(b > 0.005 ? kRed : kGreen).withOpacity(0.28), Colors.black.withOpacity(0.35)],
          child: Column(children: [
            Text(balanceText(b).replaceFirst('Aapka baaki', 'Lena hai').replaceFirst('Aapka jama (advance)', 'Dena hai'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            if (c.phone.isNotEmpty) Text(c.phone, style: const TextStyle(color: Colors.white70)),
            if (c.address.isNotEmpty) Text(c.address, style: const TextStyle(color: Colors.white70)),
            if (c.limit > 0)
              Text('Limit ${money(c.limit)}${b > c.limit ? ' - paar ho gayi' : ''}',
                  style: TextStyle(color: b > c.limit ? kOrange : Colors.white70)),
          ]),
        ),
        Row(children: [
          _action('Udhaar diya', Icons.north_east, kRed, () => _entry(udhaar: true)),
          const SizedBox(width: 10),
          _action('Paisa mila', Icons.south_west, kGreen, () => _entry(udhaar: false)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _action('Saman udhaar', Icons.shopping_bag, kOrange, _itemUdhaar),
          const SizedBox(width: 10),
          _action('Poora hisab', Icons.send, kTeal, () => sendMessage(context, c.phone, _statement())),
        ]),
        const SizedBox(height: 10),
        if (b > 0.005)
          OutlinedButton.icon(
            icon: const Icon(Icons.notifications_active),
            label: const Text('Payment yaad dilayein'),
            onPressed: () => sendMessage(context, c.phone,
                'Namaste ${c.name} ji,\n${widget.shop} me aapka ${money(b)} baaki hai. Kripya jaldi jama karein. Dhanyavaad.'),
          ),
        const SizedBox(height: 10),
        for (final r in rows.reversed)
          glass(
            onTap: () => _entry(udhaar: r.key.udhaar, edit: r.key),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r.key.udhaar ? 'Udhaar' : 'Jama'} ${money(r.key.amount)}',
                      style: TextStyle(color: r.key.udhaar ? kRed : kGreen, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text('${dmy(r.key.ts)}${r.key.note.isEmpty ? '' : '  •  ${r.key.note}'}',
                      style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  Text('Is ke baad baaki: ${money(r.value)}', style: const TextStyle(color: Colors.white38, fontSize: 11)),
                ]),
              ),
              IconButton(icon: const Icon(Icons.send, color: kTeal, size: 20), onPressed: () => sendMessage(context, c.phone, _entryMessage(r.key))),
              IconButton(icon: const Icon(Icons.delete, color: kRed, size: 20), onPressed: () => _deleteEntry(r.key)),
            ]),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------- storage
List<Customer> customersFromJson(String s) => (jsonDecode(s) as List)
    .map((e) => Customer.fromJson(Map<String, dynamic>.from(e as Map)))
    .toList();

String customersToJson(List<Customer> list) => jsonEncode(list.map((e) => e.toJson()).toList());
