import 'package:flutter/material.dart';
import '../api_service.dart';
import '../theme.dart';
import 'auth_screen.dart';

const List<String> kSchemeCategories = [
  'All',
  'Farmers & Irrigation',
  'Women & Child',
  'SC / ST Welfare',
  'OBC & Minorities',
  'Students & Education',
  'Senior Citizens',
  'Youth & Employment',
  'Health & Sanitation',
  'Housing & Infrastructure',
  'Differently Abled (PwD)',
  'Small Business & MSME',
];

class CitizenHome extends StatefulWidget {
  const CitizenHome({super.key});

  @override
  State<CitizenHome> createState() => _CitizenHomeState();
}

class _CitizenHomeState extends State<CitizenHome> {
  int _index = 0;

  void _logout() {
    ApiService.logout();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ApiService.currentUser ?? {};
    final name = (user['name'] ?? 'Citizen').toString();
    final ward = user['ward_number'] ?? 1;

    final pages = [
      const _SchemesAlertsView(),
      const _AskAIView(),
      _SubmitComplaintView(defaultName: name, defaultWard: ward is int ? ward : 1),
      const _TrackComplaintsView(),
    ];

    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.campaign_outlined),
        selectedIcon: Icon(Icons.campaign),
        label: 'Schemes',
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
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 750;
        return Scaffold(
          appBar: AppBar(
            title: Text('Welcome, $name'),
            actions: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Ward $ward',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.logout),
                tooltip: 'Logout',
                onPressed: _logout,
              ),
            ],
          ),
          body: Row(
            children: [
              if (isWide)
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: destinations
                      .map((d) => NavigationRailDestination(
                            icon: d.icon,
                            selectedIcon: d.selectedIcon,
                            label: Text(d.label),
                          ))
                      .toList(),
                ),
              Expanded(child: pages[_index]),
            ],
          ),
          bottomNavigationBar: isWide
              ? null
              : NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: destinations,
                ),
        );
      },
    );
  }
}

class _SchemesAlertsView extends StatefulWidget {
  const _SchemesAlertsView();

  @override
  State<_SchemesAlertsView> createState() => _SchemesAlertsViewState();
}

class _SchemesAlertsViewState extends State<_SchemesAlertsView> {
  late Future<List<dynamic>> _future;
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _future = ApiService.getSchemes();
  }

  void _refresh() {
    setState(() {
      _future = ApiService.getSchemes();
    });
  }

  IconData _iconForCategory(String group) {
    final g = group.toLowerCase();
    if (g.contains('farm') || g.contains('irrig')) return Icons.agriculture;
    if (g.contains('women') || g.contains('child')) return Icons.family_restroom;
    if (g.contains('sc') || g.contains('st') || g.contains('obc') || g.contains('minor')) {
      return Icons.diversity_3;
    }
    if (g.contains('student') || g.contains('educat')) return Icons.school;
    if (g.contains('senior')) return Icons.elderly;
    if (g.contains('youth') || g.contains('employ')) return Icons.work_outline;
    if (g.contains('health') || g.contains('sanit')) return Icons.local_hospital_outlined;
    if (g.contains('hous') || g.contains('infra')) return Icons.home_work_outlined;
    if (g.contains('pwd') || g.contains('abled')) return Icons.accessible;
    if (g.contains('business') || g.contains('msme')) return Icons.storefront;
    return Icons.campaign;
  }

  bool _matchesCategory(Map<String, dynamic> scheme) {
    if (_selectedCategory == 'All') return true;
    final raw = (scheme['target_group'] ?? '').toString().toLowerCase().trim();
    final sel = _selectedCategory.toLowerCase();
    if (raw == sel) return true;
    // Match legacy short values saved before the expanded categories
    if (raw == 'all') return true;
    if (sel.contains('farm') && raw.contains('farm')) return true;
    if (sel.contains('women') && raw.contains('women')) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 58,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            itemCount: kSchemeCategories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final cat = kSchemeCategories[i];
              final selected = cat == _selectedCategory;
              return ChoiceChip(
                label: Text(cat),
                selected: selected,
                selectedColor: AppTheme.primary.withValues(alpha: 0.16),
                labelStyle: TextStyle(
                  color: selected ? AppTheme.primary : Colors.grey.shade800,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 13,
                ),
                onSelected: (_) => setState(() => _selectedCategory = cat),
              );
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: FutureBuilder<List<dynamic>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                final allItems = (snap.data ?? []).cast<Map<String, dynamic>>();
                final filtered = allItems.where(_matchesCategory).toList();
                if (filtered.isEmpty) {
                  return ListView(
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: Text(
                          'No schemes found in "$_selectedCategory" yet.',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ),
                    ],
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final s = filtered[i];
                    final group = (s['target_group'] ?? 'All').toString();
                    final deadline = (s['deadline'] ?? '').toString().trim();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              backgroundColor: Colors.green.shade100,
                              child: Icon(
                                _iconForCategory(group),
                                color: Colors.green.shade900,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (s['title'] ?? '').toString(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    (s['summary'] ?? '').toString(),
                                    style: TextStyle(
                                      color: Colors.grey.shade800,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      Chip(
                                        label: Text(
                                          group,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        backgroundColor:
                                            AppTheme.primary.withValues(alpha: 0.1),
                                        side: BorderSide.none,
                                      ),
                                      if (deadline.isNotEmpty)
                                        Chip(
                                          avatar: const Icon(Icons.event, size: 14),
                                          label: Text(
                                            'Deadline: $deadline',
                                            style: const TextStyle(fontSize: 11),
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          backgroundColor: Colors.amber.shade50,
                                          side: BorderSide.none,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _AskAIView extends StatefulWidget {
  const _AskAIView();

  @override
  State<_AskAIView> createState() => _AskAIViewState();
}

class _AskAIViewState extends State<_AskAIView> {
  final _ctrl = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _result;
  String? _error;

  Future<void> _ask() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty) {
      await showAppDialog(
        context,
        title: 'Missing Details',
        message: 'Please enter a question about a government scheme first.',
        isError: true,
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
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Research Schemes with Local AI',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _ctrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'e.g., Who is eligible for PM-KISAN installment?',
                  ),
                  onSubmitted: (_) => _ask(),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : _ask,
                  icon: _loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: const Text('Ask Local AI'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Card(
            color: Colors.red.shade50,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(_error!, style: TextStyle(color: Colors.red.shade900)),
            ),
          ),
        if (_result != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Chip(
                    label: Text(
                      _result!['grounded'] == true ? 'Grounded in Official PDF' : 'Not Found in Docs',
                    ),
                    backgroundColor: _result!['grounded'] == true
                        ? Colors.green.shade100
                        : Colors.red.shade100,
                  ),
                  const SizedBox(height: 10),
                  Text(_result!['answer'] ?? '', style: const TextStyle(fontSize: 15, height: 1.4)),
                  if ((_result!['sources'] as List?)?.isNotEmpty ?? false) ...[
                    const Divider(height: 24),
                    const Text('Citations:', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    ...(_result!['sources'] as List).map(
                      (s) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• ${s['scheme_name']} (Page ${s['page_number']}) — score ${s['score']}',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SubmitComplaintView extends StatefulWidget {
  final String defaultName;
  final int defaultWard;
  const _SubmitComplaintView({required this.defaultName, required this.defaultWard});

  @override
  State<_SubmitComplaintView> createState() => _SubmitComplaintViewState();
}

class _SubmitComplaintViewState extends State<_SubmitComplaintView> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _wardCtrl;
  final _textCtrl = TextEditingController();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.defaultName);
    _wardCtrl = TextEditingController(text: widget.defaultWard.toString());
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final ward = int.tryParse(_wardCtrl.text.trim());
    final text = _textCtrl.text.trim();

    if (name.isEmpty || ward == null || ward <= 0 || text.isEmpty) {
      await showAppDialog(
        context,
        title: 'Missing Details',
        message: 'Please fill in Citizen Name, a valid Ward Number, and the issue description.',
        isError: true,
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final res = await ApiService.submitComplaint(
        citizenName: name,
        wardNumber: ward,
        rawText: text,
      );
      _textCtrl.clear();
      if (!mounted) return;
      final dup = res['is_duplicate'] == true
          ? '\nNote: Flagged as duplicate of ${res['duplicate_of_id']}.'
          : '';
      await showAppDialog(
        context,
        title: 'Complaint Submitted',
        message:
            'Ticket ID: ${res['id']}\nCategory: ${res['category']}\nUrgency: ${res['urgency']}$dup',
      );
    } catch (e) {
      if (!mounted) return;
      await showAppDialog(
        context,
        title: 'Submission Failed',
        message: e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Raise a Civic Complaint',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Citizen Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _wardCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Ward Number'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _textCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Describe the issue',
                    hintText: 'AI will auto-classify category, urgency, and duplicates',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: _loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.upload),
                  label: const Text('Submit Complaint'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TrackComplaintsView extends StatefulWidget {
  const _TrackComplaintsView();

  @override
  State<_TrackComplaintsView> createState() => _TrackComplaintsViewState();
}

class _TrackComplaintsViewState extends State<_TrackComplaintsView> {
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

  Color _statusColor(String status) {
    switch (status) {
      case 'resolved':
        return Colors.green.shade100;
      case 'in_progress':
        return Colors.amber.shade100;
      default:
        return Colors.grey.shade200;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final items = snap.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No complaints submitted yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final c = items[i] as Map<String, dynamic>;
              final status = (c['status'] ?? 'open').toString();
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  title: Text(
                    '${c['id']} • ${c['category']}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${c['short_summary']}\nWard ${c['ward_number']} • Urgency: ${c['urgency']}',
                  ),
                  isThreeLine: true,
                  trailing: Chip(
                    label: Text(status, style: const TextStyle(fontSize: 12)),
                    backgroundColor: _statusColor(status),
                    side: BorderSide.none,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
