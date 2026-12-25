
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

void main() {
  runApp(const SmartSplitApp());
}

class PersonData {
  String name;
  final TextEditingController nameController;
  final TextEditingController amountController;
  bool isPaid;

  PersonData({
    required this.name,
    String amount = '',
    this.isPaid = false,
  })  : nameController = TextEditingController(text: name),
        amountController = TextEditingController(text: amount);

  void dispose() {
    nameController.dispose();
    amountController.dispose();
  }
}

class PaymentHistory {
  final String name;
  final double amount;
  final String status;
  final DateTime date;

  PaymentHistory({
    required this.name,
    required this.amount,
    required this.status,
    required this.date,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'amount': amount,
      'status': status,
      'date': date.toIso8601String(),
    };
  }

  factory PaymentHistory.fromJson(Map<String, dynamic> json) {
    return PaymentHistory(
      name: json['name'] ?? '',
      amount: (json['amount'] as num).toDouble(),
      status: json['status'] ?? 'Pending',
      date: DateTime.parse(json['date']),
    );
  }
}

class SmartSplitApp extends StatelessWidget {
  const SmartSplitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SmartSplit',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B1020),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B5CF6),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SmartSplitHome(),
    );
  }
}

class SmartSplitHome extends StatefulWidget {
  const SmartSplitHome({super.key});

  @override
  State<SmartSplitHome> createState() => _SmartSplitHomeState();
}

class _SmartSplitHomeState extends State<SmartSplitHome> {
  final TextEditingController billController = TextEditingController();

  double tipPercentage = 10;
  bool customSplit = false;
  bool historyLoaded = false;

  final List<PersonData> people = [
    PersonData(name: 'Hema'),
    PersonData(name: 'Divya'),
    PersonData(name: 'Manoj'),
    PersonData(name: 'Suba'),
  ];

  List<PaymentHistory> history = [];

  static const Color purple = Color(0xFF8B5CF6);
  static const Color green = Color(0xFF22C55E);
  static const Color orange = Color(0xFFF59E0B);

  double get billAmount =>
      double.tryParse(billController.text) ?? 0;

  double get tipAmount => billAmount * tipPercentage / 100;

  double get totalAmount => billAmount + tipAmount;

  double get equalAmount =>
      people.isEmpty ? 0 : totalAmount / people.length;

  double get customTotal {
    return people.fold(
      0,
      (sum, person) =>
          sum + (double.tryParse(person.amountController.text) ?? 0),
    );
  }

  double get remainingAmount => totalAmount - customTotal;

  bool get allocationValid {
    if (!customSplit) return true;
    return people.isNotEmpty && (customTotal - totalAmount).abs() < 0.01;
  }

  double amountForPerson(int index) {
    if (customSplit) {
      return double.tryParse(
            people[index].amountController.text,
          ) ??
          0;
    }
    return equalAmount;
  }

  double get paidAmount {
    double amount = 0;

    for (int i = 0; i < people.length; i++) {
      if (people[i].isPaid) {
        amount += amountForPerson(i);
      }
    }

    return amount;
  }

  double get pendingAmount =>
      (totalAmount - paidAmount).clamp(0, double.infinity);

  int get paidCount =>
      people.where((person) => person.isPaid).length;

  int get pendingCount => people.length - paidCount;

  double get paymentProgress {
    if (totalAmount <= 0) return 0;
    return (paidAmount / totalAmount).clamp(0, 1);
  }

  @override
  void initState() {
    super.initState();
    loadHistory();
  }

  // LOAD SAVED HISTORY
  Future<void> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();

    final saved = prefs.getString('smartsplit_payment_history');

    if (saved != null) {
      try {
        final List<dynamic> decoded = jsonDecode(saved);

        history = decoded
            .map(
              (item) => PaymentHistory.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList();
      } catch (_) {
        history = [];
      }
    }

    // Restore previous payment status for existing people.
    for (final person in people) {
      final existing = history.where(
        (item) => item.name == person.name,
      );

      if (existing.isNotEmpty) {
        final latest = existing.reduce(
          (a, b) => a.date.isAfter(b.date) ? a : b,
        );

        person.isPaid = latest.status == 'Paid';
      } else {
        history.add(
          PaymentHistory(
            name: person.name,
            amount: 0,
            status: 'Pending',
            date: DateTime.now(),
          ),
        );
      }
    }

    if (mounted) {
      setState(() {
        historyLoaded = true;
      });
    }

    await saveHistory();
  }

  // SAVE HISTORY PERMANENTLY
  Future<void> saveHistory() async {
    final prefs = await SharedPreferences.getInstance();

    final encoded = jsonEncode(
      history.map((item) => item.toJson()).toList(),
    );

    await prefs.setString(
      'smartsplit_payment_history',
      encoded,
    );
  }

  // UPDATE PAYMENT STATUS
  Future<void> recordPayment(int index, bool paid) async {
    final person = people[index];

    setState(() {
      person.isPaid = paid;

      final existingIndex = history.indexWhere(
        (item) => item.name == person.name,
      );

      final updatedEntry = PaymentHistory(
        name: person.name,
        amount: amountForPerson(index),
        status: paid ? 'Paid' : 'Pending',
        date: DateTime.now(),
      );

      if (existingIndex != -1) {
        history[existingIndex] = updatedEntry;
      } else {
        history.insert(0, updatedEntry);
      }
    });

    await saveHistory();
  }

  void addPerson() {
    setState(() {
      people.add(
        PersonData(name: 'Person ${people.length + 1}'),
      );
    });

    addPendingHistory(people.last);
  }

  Future<void> addPendingHistory(PersonData person) async {
    final existingIndex = history.indexWhere(
      (item) => item.name == person.name,
    );

    if (existingIndex == -1) {
      setState(() {
        history.add(
          PaymentHistory(
            name: person.name,
            amount: amountForPerson(people.length - 1),
            status: 'Pending',
            date: DateTime.now(),
          ),
        );
      });

      await saveHistory();
    }
  }

  void removePerson(int index) {
    if (people.length <= 1) return;

    final removedName = people[index].name;

    setState(() {
      people[index].dispose();
      people.removeAt(index);
      history.removeWhere((item) => item.name == removedName);
    });

    saveHistory();
  }

  Future<void> updatePersonName(int index, String newName) async {
    final oldName = people[index].name;
    final cleanName = newName.trim();

    if (cleanName.isEmpty || cleanName == oldName) return;

    setState(() {
      people[index].name = cleanName;

      final historyIndex = history.indexWhere(
        (item) => item.name == oldName,
      );

      if (historyIndex != -1) {
        final old = history[historyIndex];

        history[historyIndex] = PaymentHistory(
          name: cleanName,
          amount: old.amount,
          status: old.status,
          date: old.date,
        );
      }
    });

    await saveHistory();
  }

  String money(double amount) =>
      '₹${amount.toStringAsFixed(2)}';

  // DIGITAL RECEIPT
  String buildReceipt() {
    final buffer = StringBuffer();

    buffer.writeln('SMARTSPLIT - DIGITAL RECEIPT');
    buffer.writeln('----------------------------');
    buffer.writeln('Bill Amount: ${money(billAmount)}');
    buffer.writeln('Tip: ${tipPercentage.toStringAsFixed(0)}%');
    buffer.writeln('Tip Amount: ${money(tipAmount)}');
    buffer.writeln('Total Amount: ${money(totalAmount)}');
    buffer.writeln(
      'Split Mode: ${customSplit ? 'Custom' : 'Equal'}',
    );
    buffer.writeln('----------------------------');

    for (int i = 0; i < people.length; i++) {
      buffer.writeln(
        '${people[i].name}: ${money(amountForPerson(i))} - '
        '${people[i].isPaid ? 'PAID' : 'PENDING'}',
      );
    }

    buffer.writeln('----------------------------');
    buffer.writeln('Paid: ${money(paidAmount)}');
    buffer.writeln('Pending: ${money(pendingAmount)}');
    buffer.writeln('People Paid: $paidCount / ${people.length}');

    return buffer.toString();
  }

  Future<void> shareReceipt() async {
    await SharePlus.instance.share(
      ShareParams(
        title: 'SmartSplit Receipt',
        subject: 'SmartSplit Digital Receipt',
        text: buildReceipt(),
      ),
    );
  }

  // PDF RECEIPT
  Future<void> generatePdf() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'SMARTSPLIT - DIGITAL RECEIPT',
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 20),
              pw.Text('Bill Amount: ${money(billAmount)}'),
              pw.Text(
                'Tip: ${tipPercentage.toStringAsFixed(0)}%',
              ),
              pw.Text('Tip Amount: ${money(tipAmount)}'),
              pw.Text('Total Amount: ${money(totalAmount)}'),
              pw.Text(
                'Split Mode: ${customSplit ? 'Custom' : 'Equal'}',
              ),
              pw.SizedBox(height: 20),
              pw.TableHelper.fromTextArray(
                headers: ['Person', 'Amount', 'Status'],
                data: List.generate(
                  people.length,
                  (i) => [
                    people[i].name,
                    money(amountForPerson(i)),
                    people[i].isPaid ? 'Paid' : 'Pending',
                  ],
                ),
              ),
              pw.SizedBox(height: 20),
              pw.Text('Paid Amount: ${money(paidAmount)}'),
              pw.Text('Pending Amount: ${money(pendingAmount)}'),
              pw.Text('People Paid: $paidCount / ${people.length}'),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => pdf.save(),
      name: 'SmartSplit_Receipt.pdf',
    );
  }

  void showReceipt() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF171E33),
          title: const Text('Digital Receipt'),
          content: SingleChildScrollView(
            child: SelectableText(buildReceipt()),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                shareReceipt();
              },
              child: const Text('Share'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget sectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 12,
        top: 22,
      ),
      child: Row(
        children: [
          Icon(icon, color: purple),
          const SizedBox(width: 9),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget dashboardCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF171E33),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 23),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 5),
          FittedBox(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // DASHBOARD
  Widget buildDashboard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(
          'Payment Dashboard',
          Icons.analytics_outlined,
        ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.45,
          children: [
            dashboardCard(
              'Total Bill',
              money(totalAmount),
              Icons.receipt_long,
              purple,
            ),
            dashboardCard(
              'Paid Amount',
              money(paidAmount),
              Icons.check_circle_outline,
              green,
            ),
            dashboardCard(
              'Pending Amount',
              money(pendingAmount),
              Icons.pending_actions,
              orange,
            ),
            dashboardCard(
              'People Paid',
              '$paidCount / ${people.length}',
              Icons.groups_outlined,
              Colors.lightBlueAccent,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: const Color(0xFF171E33),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Payment Progress',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: 0,
                  end: paymentProgress,
                ),
                duration: const Duration(milliseconds: 700),
                builder: (context, value, child) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 12,
                      backgroundColor: Colors.white12,
                      valueColor:
                          const AlwaysStoppedAnimation(green),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(paymentProgress * 100).toStringAsFixed(1)}% completed',
                    style: const TextStyle(
                      color: green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '$pendingCount pending',
                    style: const TextStyle(color: Colors.white60),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // PERSON CARD
  Widget buildPersonCard(int index) {
    final person = people[index];
    final paid = person.isPaid;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF171E33),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: paid
              ? green.withValues(alpha: 0.4)
              : Colors.white10,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: purple.withValues(alpha: 0.2),
                child: Text(
                  person.name.isEmpty
                      ? '?'
                      : person.name[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: person.nameController,
                  onChanged: (value) {
                    person.name = value;
                    setState(() {});
                  },
                  decoration: const InputDecoration(
                    hintText: 'Person name',
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => removePerson(index),
                icon: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
          if (customSplit) ...[
            const SizedBox(height: 8),
            TextField(
              controller: person.amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Custom amount',
                prefixText: '₹ ',
                filled: true,
                fillColor: const Color(0xFF0B1020),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                money(amountForPerson(index)),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                children: [
                  Icon(
                    paid ? Icons.check_circle : Icons.pending,
                    color: paid ? green : orange,
                    size: 18,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    paid ? 'Paid' : 'Pending',
                    style: TextStyle(
                      color: paid ? green : orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Switch(
                    value: paid,
                    activeThumbColor: green,
                    onChanged: (value) =>
                        recordPayment(index, value),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // PAYMENT HISTORY
  Widget buildHistory() {
    final paidHistory = history
        .where((item) => item.status == 'Paid')
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final pendingHistory = history
        .where((item) => item.status == 'Pending')
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final allHistory = [...history]
      ..sort((a, b) => b.date.compareTo(a.date));

    Widget historyCard(PaymentHistory item) {
      final isPaid = item.status == 'Paid';

      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF171E33),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor:
                  (isPaid ? green : orange).withValues(alpha: 0.15),
              child: Icon(
                isPaid ? Icons.check_circle : Icons.pending,
                color: isPaid ? green : orange,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.date.day.toString().padLeft(2, '0')}/'
                    '${item.date.month.toString().padLeft(2, '0')}/'
                    '${item.date.year}  '
                    '${item.date.hour.toString().padLeft(2, '0')}:'
                    '${item.date.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  money(item.amount),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  item.status,
                  style: TextStyle(
                    color: isPaid ? green : orange,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    Widget historySection(
      String title,
      List<PaymentHistory> items,
      Color color,
    ) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Icon(Icons.circle, color: color, size: 10),
                const SizedBox(width: 8),
                Text(
                  '$title (${items.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'No records available',
                style: TextStyle(color: Colors.white54),
              ),
            )
          else
            ...items.map(historyCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle('Payment History', Icons.history),
        if (!historyLoaded)
          const Center(child: CircularProgressIndicator())
        else ...[
          historySection(
            'Paid History',
            paidHistory,
            green,
          ),
          const Divider(color: Colors.white24),
          historySection(
            'Pending History',
            pendingHistory,
            orange,
          ),
          const Divider(color: Colors.white24),
          historySection(
            'All Transactions',
            allHistory,
            purple,
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    billController.dispose();

    for (final person in people) {
      person.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1020),
        title: const Row(
          children: [
            Icon(
              Icons.account_balance_wallet,
              color: purple,
            ),
            SizedBox(width: 9),
            Text(
              'SmartSplit',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share receipt',
            onPressed: shareReceipt,
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            // HEADER
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF6338C8),
                    Color(0xFF29245D),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SPLIT SMART. PAY FAIR.',
                    style: TextStyle(
                      color: Colors.white70,
                      letterSpacing: 1.5,
                      fontSize: 11,
                    ),
                  ),
                  SizedBox(height: 9),
                  Text(
                    'Manage bills effortlessly.',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Your group expenses, all in one place.',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),

            // DASHBOARD
            buildDashboard(),

            // BILL DETAILS
            sectionTitle(
              'Bill Details',
              Icons.receipt_long,
            ),
            TextField(
              controller: billController,
              keyboardType:
                  const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Enter bill amount',
                prefixText: '₹ ',
                filled: true,
                fillColor: const Color(0xFF171E33),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),

            const SizedBox(height: 17),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Tip Percentage'),
                Text(
                  '${tipPercentage.toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: purple,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ],
            ),

            Slider(
              value: tipPercentage,
              min: 0,
              max: 30,
              divisions: 30,
              activeColor: purple,
              label: '${tipPercentage.toStringAsFixed(0)}%',
              onChanged: (value) {
                setState(() => tipPercentage = value);
              },
            ),

            Wrap(
              spacing: 8,
              children: [0, 5, 10, 15, 20].map((value) {
                return ChoiceChip(
                  label: Text('$value%'),
                  selected: tipPercentage == value.toDouble(),
                  onSelected: (_) {
                    setState(() {
                      tipPercentage = value.toDouble();
                    });
                  },
                );
              }).toList(),
            ),

            // SPLIT SETTINGS
            sectionTitle(
              'Split Settings',
              Icons.people_alt_outlined,
            ),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Custom Split'),
              subtitle: const Text(
                'Set a different amount for each person',
              ),
              activeThumbColor: purple,
              value: customSplit,
              onChanged: (value) {
                setState(() {
                  customSplit = value;

                  if (!value) {
                    for (final person in people) {
                      person.amountController.clear();
                    }
                  }
                });
              },
            ),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'People',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                FilledButton.icon(
                  onPressed: addPerson,
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Add Person'),
                ),
              ],
            ),

            const SizedBox(height: 12),

            ...List.generate(
              people.length,
              buildPersonCard,
            ),

            if (customSplit) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF171E33),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Allocated: ${money(customTotal)}'),
                    const SizedBox(height: 5),
                    Text(
                      'Remaining: ${money(remainingAmount)}',
                      style: TextStyle(
                        color: allocationValid ? green : orange,
                      ),
                    ),
                    if (!allocationValid)
                      const Padding(
                        padding: EdgeInsets.only(top: 5),
                        child: Text(
                          'Custom amounts must equal the total bill.',
                          style: TextStyle(
                            color: Colors.orangeAccent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // BILL SUMMARY
            sectionTitle(
              'Bill Summary',
              Icons.calculate_outlined,
            ),

            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: const Color(0xFF171E33),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Column(
                children: [
                  summaryRow(
                    'Bill Amount',
                    money(billAmount),
                  ),
                  summaryRow(
                    'Tip (${tipPercentage.toStringAsFixed(0)}%)',
                    money(tipAmount),
                  ),
                  const Divider(height: 24),
                  summaryRow(
                    'Total Amount',
                    money(totalAmount),
                    bold: true,
                  ),
                  if (!customSplit)
                    summaryRow(
                      'Per Person',
                      money(equalAmount),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: billAmount > 0 && allocationValid
                    ? showReceipt
                    : null,
                icon: const Icon(Icons.receipt_long),
                label: const Text('Generate Digital Receipt'),
                style: FilledButton.styleFrom(
                  backgroundColor: purple,
                ),
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                onPressed: billAmount > 0 && allocationValid
                    ? generatePdf
                    : null,
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Download / Print PDF Receipt'),
              ),
            ),

            // HISTORY
            buildHistory(),

            const SizedBox(height: 25),

            Center(
              child: Text(
                'SMARTSPLIT • SPLIT SMART. PAY FAIR.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.4),
                  fontSize: 10,
                  letterSpacing: 1.3,
                ),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget summaryRow(
    String title,
    String value, {
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              color: bold ? Colors.white : Colors.white60,
              fontWeight:
                  bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 19 : 15,
              fontWeight:
                  bold ? FontWeight.bold : FontWeight.w500,
              color: bold ? purple : Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
