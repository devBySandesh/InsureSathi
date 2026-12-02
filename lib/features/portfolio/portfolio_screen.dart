import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../../app/app_branding.dart';
import 'policy_form_screen.dart';
import 'policy_detail_screen.dart';
import 'policy_repository.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({
    super.key,
    required VoidCallback this.onOpenProfile,
    required VoidCallback this.onOpenInsurerInfo,
    required VoidCallback this.onOpenPlanInfo,
    required Future<void> Function() this.onSignOut,
    required PolicyRepository Function() this.createPolicyRepository,
  });

  const PortfolioScreen.restoringSession({super.key})
    : onOpenProfile = null,
      onOpenInsurerInfo = null,
      onOpenPlanInfo = null,
      onSignOut = null,
      createPolicyRepository = null;

  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenInsurerInfo;
  final VoidCallback? onOpenPlanInfo;
  final Future<void> Function()? onSignOut;
  final PolicyRepository Function()? createPolicyRepository;

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  int _tab = 0;
  bool _isSigningOut = false;
  bool _isOpeningPolicyForm = false;
  late final _policyRepository = widget.createPolicyRepository!();
  Future<List<Map<String, dynamic>>>? _drafts;

  static final _appBarDecoration = appEdgeFade(appThemeColor);

  @override
  void didUpdateWidget(PortfolioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_tab == 2 && widget.createPolicyRepository != null) {
      _drafts ??= _loadDrafts();
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (_isSigningOut || signOut == null) return;
    setState(() => _isSigningOut = true);
    try {
      await signOut();
    } catch (_) {
      if (mounted) _showMessage('Could not sign out. Try again.');
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  Future<List<Map<String, dynamic>>> _loadDrafts() async =>
      _policyRepository.listDrafts();

  Future<List<ActivePolicy>> _loadActivePolicies() async =>
      _policyRepository.listActive();

  void _selectTab(int index) {
    setState(() {
      _tab = index;
      if (index == 2 && widget.createPolicyRepository != null) {
        _drafts ??= _loadDrafts();
      }
    });
  }

  Future<void> _openPolicyForm([Map<String, dynamic>? draft]) async {
    if (_isOpeningPolicyForm) return;
    setState(() => _isOpeningPolicyForm = true);

    try {
      final repository = _policyRepository;
      final options = await repository.loadOptions();
      if (!mounted) return;

      final id = draft == null
          ? PolicyRepository.newId()
          : draft['id'] as String;

      final saved = await Navigator.of(context).push<PolicySaveMode>(
        MaterialPageRoute(
          builder: (_) => PolicyFormScreen(
            initialData: draft,
            options: options,
            onSave: (data, mode) => repository.save(id, data, mode),
          ),
        ),
      );

      print('_openPolicyForm completed with saved=$saved');

      if (!mounted) {
        print('Not mounted after push, returning');
        return;
      }

      if (!mounted || saved == null) return;
      if (saved == PolicySaveMode.approved) {
        setState(() {
          _drafts = null;
          _tab = 1;
        });
        _showMessage('Policy saved.');
      } else {
        setState(() {
          _drafts = _loadDrafts();
        });
        _showMessage('Draft saved.');
      }
    } catch (e, stackTrace) {
      print('Error in _openPolicyForm: $e');
      print('StackTrace: $stackTrace');
      if (mounted) {
        _showMessage('Could not load the policy form: $e');
      }
    } finally {
      if (mounted) setState(() => _isOpeningPolicyForm = false);
    }
  }

  Future<void> _openPolicyDetail(ActivePolicy policy) async {
    final details = await _policyRepository.getActivePolicyDetails(policy.policyNumber);
    if (!mounted) return;
    if (details == null) {
      _showMessage('Could not load policy details.');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PolicyDetailScreen(policy: details),
      ),
    );
  }

  Widget _buildTabBody(int tabIndex) {
    switch (tabIndex) {
      case 1:
        return _ActivePoliciesTab(
          loadPolicies: _loadActivePolicies,
          onOpenDetail: _openPolicyDetail,
        );
      case 2:
        return _buildDrafts();
      default:
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No premiums due in the next 15 days.',
            textAlign: TextAlign.center,
          ),
        );
    }
  }

  Widget _buildDrafts() {
    return FutureBuilder(
      future: _drafts,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const CircularProgressIndicator(
            semanticsLabel: 'Loading drafts',
          );
        }
        if (snapshot.hasError) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load drafts.'),
              TextButton(
                onPressed: () => setState(() => _drafts = _loadDrafts()),
                child: const Text('Retry'),
              ),
            ],
          );
        }
        final drafts = snapshot.requireData;
        if (drafts.isEmpty) return _buildDraftsEmptyState();

        return ListView.builder(
          itemCount: drafts.length,
          itemBuilder: (context, index) {
            final draft = drafts[index];
            final title =
                draft['policy_number'] as String? ??
                draft['plan_name_as_printed'] as String? ??
                'Untitled draft';
            return ListTile(
              title: Text(title),
              trailing: const Icon(Icons.chevron_right),
              onTap: _isOpeningPolicyForm ? null : () => _openPolicyForm(draft),
            );
          },
        );
      },
    );
  }

  Widget _buildDraftsEmptyState() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 24,
        children: [
          Icon(
            Icons.edit_note_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          Text(
            'No saved drafts yet.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          FilledButton.icon(
            onPressed: _isOpeningPolicyForm ? null : _openPolicyForm,
            icon: const Icon(Icons.add),
            label: const Text('Create new draft'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              textStyle: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final openProfile = widget.onOpenProfile;
    final openInsurerInfo = widget.onOpenInsurerInfo;
    final openPlanInfo = widget.onOpenPlanInfo;
    final hasSession = widget.onSignOut != null;
    final canSignOut = hasSession && !_isSigningOut;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          appName,
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        scrolledUnderElevation: 0,
        flexibleSpace: DecoratedBox(decoration: _appBarDecoration),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Builder(
            builder: (context) => ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Profile'),
                  enabled: openProfile != null,
                  onTap: openProfile == null
                      ? null
                      : () {
                          Scaffold.of(context).closeDrawer();
                          openProfile();
                        },
                ),
                ListTile(
                  leading: const Icon(Icons.business_outlined),
                  title: const Text('Insurer Info'),
                  enabled: openInsurerInfo != null,
                  onTap: openInsurerInfo == null
                      ? null
                      : () {
                          Scaffold.of(context).closeDrawer();
                          openInsurerInfo();
                        },
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Plan Info'),
                  enabled: openPlanInfo != null,
                  onTap: openPlanInfo == null
                      ? null
                      : () {
                          Scaffold.of(context).closeDrawer();
                          openPlanInfo();
                        },
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  enabled: canSignOut,
                  onTap: canSignOut
                      ? () {
                          Scaffold.of(context).closeDrawer();
                          _signOut();
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
      body: Center(
        child: hasSession
            ? _buildTabBody(_tab)
            : const CircularProgressIndicator(
                semanticsLabel: 'Restoring session',
              ),
      ),
      floatingActionButton: hasSession && _tab == 2
          ? FloatingActionButton.extended(
              onPressed: _isOpeningPolicyForm ? null : _openPolicyForm,
              icon: const Icon(Icons.add),
              label: const Text('New Draft'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'Upcoming Dues',
          ),
          NavigationDestination(
            icon: Icon(Icons.policy_outlined),
            label: 'Active',
          ),
          NavigationDestination(icon: Icon(Icons.edit_note), label: 'Drafts'),
        ],
      ),
    );
  }
}

class _ActivePoliciesTab extends StatefulWidget {
  const _ActivePoliciesTab({
    required this.loadPolicies,
    required this.onOpenDetail,
  });

  final Future<List<ActivePolicy>> Function() loadPolicies;
  final void Function(ActivePolicy) onOpenDetail;

  @override
  State<_ActivePoliciesTab> createState() => _ActivePoliciesTabState();
}

class _ActivePoliciesTabState extends State<_ActivePoliciesTab> {
  late Future<List<ActivePolicy>> _policies;

  @override
  void initState() {
    super.initState();
    _policies = widget.loadPolicies();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _policies,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const CircularProgressIndicator(
            semanticsLabel: 'Loading active policies',
          );
        }
        if (snapshot.hasError) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load active policies.'),
              TextButton(
                onPressed: () =>
                    setState(() => _policies = widget.loadPolicies()),
                child: const Text('Retry'),
              ),
            ],
          );
        }

        final policies = snapshot.requireData;
        if (policies.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No active policies yet.', textAlign: TextAlign.center),
          );
        }

        return ListView.builder(
          key: const PageStorageKey('active-policies'),
          itemCount: policies.length,
          itemBuilder: (context, index) {
            final policy = policies[index];
            final details = [
              policy.policyholderName,
              policy.insurerName,
            ].nonNulls.join(' • ');
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: InkWell(
                onTap: () => widget.onOpenDetail(policy),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        policy.policyNumber,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 20,
                        ),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          details,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontSize: 16,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Icon(
                            Icons.chevron_right,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            size: 20,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
