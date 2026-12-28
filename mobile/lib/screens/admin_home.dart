import 'package:flutter/material.dart';
import '../api_service.dart';
import '../theme.dart' hide kSchemeCategories;
import 'auth_screen.dart';
import 'citizen_home.dart';

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _index = 0;

  void _logout() {
    ApiService.logout();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = const [
      _AdminOverviewTab(),
      _AdminSchemesTab(),
      _AdminComplaintsTab(),
      _AdminUsersTab(),
    ];

    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard),
        label: 'Overview',
      ),
      NavigationDestination(
        icon: Icon(Icons.campaign_outlined),
        selectedIcon: Icon(Icons.campaign),
        label: 'Schemes',
      ),
      NavigationDestination(
        icon: Icon(Icons.assignment_outlined),
        selectedIcon: Icon(Icons.assignment),
        label: 'Tickets',
      ),
      NavigationDestination(
        icon: Icon(Icons.people_outline),
        selectedIcon: Icon(Icons.people),
        label: 'Users',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 750;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Admin Dashboard'),
            actions: [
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

class _AdminOverviewTab extends StatefulWidget {
  const _AdminOverviewTab();

  @override
  State<_AdminOverviewTab> createState() => _AdminOverviewTabState();
}

class _AdminOverviewTabState extends State<_AdminOverviewTab> {
  late Future<List<dynamic>> _statsFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _statsFuture = Future.wait([
      ApiService.getUsers(),
      ApiService.getSchemes(),
      ApiService.getComplaints(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => setState(() => _load()),
      child: FutureBuilder<List<dynamic>>(
        future: _statsFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final users = snap.data![0] as List<dynamic>;
          final schemes = snap.data![1] as List<dynamic>;
          final complaints = snap.data![2] as List<dynamic>;
          final highUrgency = complaints
              .where((c) => (c as Map)['urgency'] == 'high')
              .length;

          return GridView.count(
            padding: const EdgeInsets.all(16),
            crossAxisCount: MediaQuery.of(context).size.width >= 750 ? 4 : 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.4,
            children: [
              _kpiCard('Total Users', '${users.length}', Icons.people, AppTheme.primary),
              _kpiCard('Active Schemes', '${schemes.length}', Icons.campaign, Colors.teal),
              _kpiCard('Complaints', '${complaints.length}', Icons.assignment, Colors.indigo),
              _kpiCard('High Urgency', '$highUrgency', Icons.priority_high, Colors.deepOrange),
            ],
          );
        },
      ),
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: color, size: 28),
            Text(value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
            Text(label, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _AdminSchemesTab extends StatefulWidget {
  const _AdminSchemesTab();

  @override
  State<_AdminSchemesTab> createState() => _AdminSchemesTabState();
}

class _AdminSchemesTabState extends State<_AdminSchemesTab> {
  late Future<List<dynamic>> _future;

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

  String _normalizeCategory(String raw) {
    final trimmed = raw.trim();
    if (kSchemeCategories.contains(trimmed)) return trimmed;
    final lower = trimmed.toLowerCase();
    if (lower.contains('farm') || lower.contains('irrig')) return 'Farmers & Irrigation';
    if (lower.contains('women') || lower.contains('child')) return 'Women & Child';
    if (lower.contains('sc') || lower.contains('st')) return 'SC / ST Welfare';
    if (lower.contains('obc') || lower.contains('minor')) return 'OBC & Minorities';
    if (lower.contains('student') || lower.contains('educat')) return 'Students & Education';
    if (lower.contains('senior')) return 'Senior Citizens';
    if (lower.contains('youth') || lower.contains('employ')) return 'Youth & Employment';
    if (lower.contains('health') || lower.contains('sanit')) return 'Health & Sanitation';
    if (lower.contains('hous') || lower.contains('infra')) return 'Housing & Infrastructure';
    if (lower.contains('pwd') || lower.contains('abled')) return 'Differently Abled (PwD)';
    if (lower.contains('business') || lower.contains('msme')) return 'Small Business & MSME';
    return 'All';
  }

  Future<void> _openSchemeDialog({Map<String, dynamic>? existing}) async {
    final titleCtrl = TextEditingController(text: existing?['title'] ?? '');
    final summaryCtrl = TextEditingController(text: existing?['summary'] ?? '');
    final deadlineCtrl = TextEditingController(text: existing?['deadline'] ?? '');
    String group = _normalizeCategory((existing?['target_group'] ?? 'All').toString());

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Text(existing == null ? 'Publish Scheme' : 'Edit Scheme'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: group,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: kSchemeCategories
                      .map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDState(() => group = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: summaryCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Summary'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: deadlineCtrl,
                  decoration: InputDecoration(
                    labelText: 'Deadline (dd/mm/yyyy)',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.calendar_today),
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: now,
                          firstDate: now.subtract(const Duration(days: 365)),
                          lastDate: DateTime(now.year + 10),
                        );
                        if (picked != null) {
                          final dd = picked.day.toString().padLeft(2, '0');
                          final mm = picked.month.toString().padLeft(2, '0');
                          setDState(() => deadlineCtrl.text = '$dd/$mm/${picked.year}');
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;

    final title = titleCtrl.text.trim();
    final summary = summaryCtrl.text.trim();
    final deadline = deadlineCtrl.text.trim();
    if (title.isEmpty || summary.isEmpty) {
      if (!mounted) return;
      await showAppDialog(
        context,
        title: 'Missing Details',
        message: 'Title and Summary are required.',
        isError: true,
      );
      return;
    }

    try {
      if (existing == null) {
        await ApiService.publishScheme(
          title: title,
          targetGroup: group,
          summary: summary,
          deadline: deadline,
        );
      } else {
        await ApiService.updateScheme(
          schemeId: existing['id'],
          title: title,
          targetGroup: group,
          summary: summary,
          deadline: deadline,
        );
      }
      _refresh();
    } catch (e) {
      if (!mounted) return;
      await showAppDialog(
        context,
        title: 'Error',
        message: e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _deleteScheme(String id) async {
    await ApiService.deleteScheme(id);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSchemeDialog(),
        icon: const Icon(Icons.add),
        label: const Text('New Scheme'),
      ),
      body: RefreshIndicator(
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
              return const Center(child: Text('No schemes published yet.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final s = items[i] as Map<String, dynamic>;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text(s['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${s['summary']}\nCategory: ${s['target_group']} • Deadline: ${s['deadline'] ?? 'N/A'}',
                    ),
                    isThreeLine: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit),
                          onPressed: () => _openSchemeDialog(existing: s),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => _deleteScheme(s['id']),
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
    );
  }
}

class _AdminComplaintsTab extends StatefulWidget {
  const _AdminComplaintsTab();

  @override
  State<_AdminComplaintsTab> createState() => _AdminComplaintsTabState();
}

class _AdminComplaintsTabState extends State<_AdminComplaintsTab> {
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

  Future<void> _respond(Map<String, dynamic> c) async {
    String status = (c['status'] ?? 'open').toString();
    final replyCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Text('Update ${c['id']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: status,
                items: const [
                  DropdownMenuItem(value: 'open', child: Text('open')),
                  DropdownMenuItem(value: 'in_progress', child: Text('in_progress')),
                  DropdownMenuItem(value: 'resolved', child: Text('resolved')),
                ],
                onChanged: (v) {
                  if (v != null) setDState(() => status = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: replyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Official Reply (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved == true) {
      await ApiService.respondToComplaint(
        complaintId: c['id'],
        status: status,
        officialResponse: replyCtrl.text.trim().isEmpty ? null : replyCtrl.text.trim(),
      );
      _refresh();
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
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final c = items[i] as Map<String, dynamic>;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text('${c['id']} • ${c['category']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${c['short_summary']}\nWard ${c['ward_number']} • Status: ${c['status']}'),
                  isThreeLine: true,
                  trailing: IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: () => _respond(c),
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

class _AdminUsersTab extends StatefulWidget {
  const _AdminUsersTab();

  @override
  State<_AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<_AdminUsersTab> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.getUsers();
  }

  void _refresh() {
    setState(() {
      _future = ApiService.getUsers();
    });
  }

  Future<void> _toggle(String userId, bool next) async {
    try {
      await ApiService.toggleUserAccess(userId, next);
      _refresh();
    } catch (e) {
      if (!mounted) return;
      await showAppDialog(
        context,
        title: 'Cannot Update',
        message: e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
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
          final users = snap.data ?? [];
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: users.length,
            itemBuilder: (context, i) {
              final u = users[i] as Map<String, dynamic>;
              final active = u['is_active'] == true;
              final isAdmin = u['role'] == 'admin';
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: isAdmin ? Colors.amber.shade100 : Colors.green.shade100,
                    child: Icon(
                      isAdmin ? Icons.admin_panel_settings : Icons.person,
                      color: isAdmin ? Colors.amber.shade900 : Colors.green.shade900,
                    ),
                  ),
                  title: Text(u['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${u['email']} • ${u['role']} • Ward ${u['ward_number']}'),
                  trailing: Switch(
                    value: active,
                    onChanged: (val) => _toggle(u['id'], val),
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
