import 'package:flutter/material.dart';
import 'api_service.dart';

void main() {
  runApp(const EGramPanchayatApp());
}

Future<void> showValidationPopup(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Missing Details'),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

Future<void> showSuccessPopup(BuildContext context, String title, String message) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class EGramPanchayatApp extends StatelessWidget {
  const EGramPanchayatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Digital E-Gram Panchayat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B5E20)),
        useMaterial3: true,
      ),
      home: const HomeNavigation(),
    );
  }
}

class HomeNavigation extends StatefulWidget {
  const HomeNavigation({super.key});

  @override
  State<HomeNavigation> createState() => _HomeNavigationState();
}

class _HomeNavigationState extends State<HomeNavigation> {
  int _selectedIndex = 0;

  final List<Widget> _pages = const [
    AlertsTab(),
    AskAITab(),
    SubmitComplaintTab(),
    TrackComplaintsTab(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Digital E-Gram Panchayat'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: _pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: 'Alerts',
          ),
          NavigationDestination(
            icon: Icon(Icons.smart_toy_outlined),
            selectedIcon: Icon(Icons.smart_toy),
            label: 'Ask AI',
          ),
          NavigationDestination(
            icon: Icon(Icons.report_problem_outlined),
            selectedIcon: Icon(Icons.report_problem),
            label: 'Complain',
          ),
          NavigationDestination(
            icon: Icon(Icons.track_changes_outlined),
            selectedIcon: Icon(Icons.track_changes),
            label: 'Track',
          ),
        ],
      ),
    );
  }
}

// 1. SCHEME ALERTS & NOTIFICATIONS TAB
class AlertsTab extends StatefulWidget {
  const AlertsTab({super.key});

  @override
  State<AlertsTab> createState() => _AlertsTabState();
}

class _AlertsTabState extends State<AlertsTab> {
  late Future<List<dynamic>> _futureNotifs;

  @override
  void initState() {
    super.initState();
    _futureNotifs = ApiService.getNotifications(wardNumber: 3, targetGroup: 'farmers');
  }

  void _refresh() {
    setState(() {
      _futureNotifs = ApiService.getNotifications(wardNumber: 3, targetGroup: 'farmers');
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: FutureBuilder<List<dynamic>>(
        future: _futureNotifs,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}\nIs FastAPI running?'));
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No alerts yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final n = items[i] as Map<String, dynamic>;
              final isScheme = n['notif_type'] == 'new_scheme';
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isScheme ? Colors.green.shade100 : Colors.orange.shade100,
                    child: Icon(
                      isScheme ? Icons.agriculture : Icons.mark_email_read,
                      color: isScheme ? Colors.green.shade900 : Colors.orange.shade900,
                    ),
                  ),
                  title: Text(n['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(n['body'] ?? ''),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// 2. ASK SCHEME AI (RAG) TAB
class AskAITab extends StatefulWidget {
  const AskAITab({super.key});

  @override
  State<AskAITab> createState() => _AskAITabState();
}

class _AskAITabState extends State<AskAITab> {
  final _controller = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _result;
  String? _error;

  Future<void> _ask() async {
    final q = _controller.text.trim();
    if (q.isEmpty) {
      await showValidationPopup(
        context,
        'Please enter a question about a government scheme before asking the AI.',
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService.askSchemeAI(q);
      setState(() => _result = res);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            decoration: const InputDecoration(
              labelText: 'Ask about a government scheme (e.g., PM-KISAN)',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _ask(),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _loading ? null : _ask,
            icon: _loading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
            label: const Text('Ask Local AI'),
          ),
          const SizedBox(height: 16),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
          if (_result != null)
            Expanded(
              child: SingleChildScrollView(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Chip(
                          label: Text(_result!['grounded'] == true ? 'Grounded in PDF' : 'Not Found in Docs'),
                          backgroundColor: _result!['grounded'] == true ? Colors.green.shade100 : Colors.red.shade100,
                        ),
                        const SizedBox(height: 8),
                        Text(_result!['answer'] ?? '', style: const TextStyle(fontSize: 15)),
                        const SizedBox(height: 12),
                        if ((_result!['sources'] as List?)?.isNotEmpty ?? false) ...[
                          const Divider(),
                          const Text('Sources:', style: TextStyle(fontWeight: FontWeight.bold)),
                          ...(_result!['sources'] as List).map(
                            (s) => Text('• ${s['scheme_name']} (Page ${s['page_number']}) — score ${s['score']}'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// 3. RAISE COMPLAINT TAB
class SubmitComplaintTab extends StatefulWidget {
  const SubmitComplaintTab({super.key});

  @override
  State<SubmitComplaintTab> createState() => _SubmitComplaintTabState();
}

class _SubmitComplaintTabState extends State<SubmitComplaintTab> {
  final _nameCtrl = TextEditingController();
  final _wardCtrl = TextEditingController(text: '3');
  final _textCtrl = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _ticket;
  String? _error;

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final ward = int.tryParse(_wardCtrl.text.trim());
    final text = _textCtrl.text.trim();

    if (name.isEmpty || ward == null || ward <= 0 || text.isEmpty) {
      await showValidationPopup(
        context,
        'Please fill in all required fields: Citizen Name, a valid Ward Number, and the issue description.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService.submitComplaint(
        citizenName: name,
        wardNumber: ward,
        rawText: text,
      );
      setState(() => _ticket = res);
      _textCtrl.clear();

      if (!mounted) return;
      final dupText = res['is_duplicate'] == true
          ? '\nNote: Flagged as duplicate of ${res['duplicate_of_id']}.'
          : '';
      await showSuccessPopup(
        context,
        'Complaint Submitted',
        'Ticket ID: ${res['id']}\nCategory: ${res['category']}\nUrgency: ${res['urgency']}$dupText',
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Citizen Name', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _wardCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Ward Number', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _textCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Describe the issue',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _loading ? null : _submit,
            icon: _loading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.upload),
            label: const Text('Submit Complaint'),
          ),
          const SizedBox(height: 16),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
          if (_ticket != null)
            Card(
              color: Colors.green.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ticket Created: ${_ticket!['id']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    Text('Category: ${_ticket!['category']}'),
                    Text('Urgency: ${_ticket!['urgency']}'),
                    Text('Summary: ${_ticket!['short_summary']}'),
                    if (_ticket!['is_duplicate'] == true)
                      Text(
                        'Flagged as duplicate of: ${_ticket!['duplicate_of_id']}',
                        style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// 4. TRACK COMPLAINTS TAB
class TrackComplaintsTab extends StatefulWidget {
  const TrackComplaintsTab({super.key});

  @override
  State<TrackComplaintsTab> createState() => _TrackComplaintsTabState();
}

class _TrackComplaintsTabState extends State<TrackComplaintsTab> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.getComplaints();
  }

  void _refresh() {
    setState(() {
      _future = ApiService.getComplaints();
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No complaints submitted yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final c = items[i] as Map<String, dynamic>;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text('${c['id']} • ${c['category']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${c['short_summary']}\nWard ${c['ward_number']} • Urgency: ${c['urgency']}'),
                  isThreeLine: true,
                  trailing: Chip(label: Text(c['status'] ?? 'open')),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
