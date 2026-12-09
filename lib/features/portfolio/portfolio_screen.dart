import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app/page_header.dart';
import 'policy_form_screen.dart';
import 'policy_detail_screen.dart';
import 'policy_repository.dart';
import 'portfolio_drawer.dart';
import 'portfolio_navigation_bar.dart';
import 'upcoming_dues_tab.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({
    super.key,
    this.profileName = '',
    this.profilePhoto,
    required VoidCallback this.onOpenProfile,
    required VoidCallback this.onOpenInsurerInfo,
    required VoidCallback this.onOpenPlanInfo,
    required Future<void> Function() this.onSignOut,
    required PolicyRepository Function() this.createPolicyRepository,
  });

  const PortfolioScreen.restoringSession({super.key})
    : profileName = '',
      profilePhoto = null,
      onOpenProfile = null,
      onOpenInsurerInfo = null,
      onOpenPlanInfo = null,
      onSignOut = null,
      createPolicyRepository = null;

  final String profileName;
  final Future<Uint8List?>? profilePhoto;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenInsurerInfo;
  final VoidCallback? onOpenPlanInfo;
  final Future<void> Function()? onSignOut;
  final PolicyRepository Function()? createPolicyRepository;

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

enum _PolicyFormSource { newDraftButton, emptyStateButton, savedDraft }

class _PortfolioScreenState extends State<PortfolioScreen> {
  int _tab = 0;
  int _dueDays = 15;
  bool _isSigningOut = false;
  ({_PolicyFormSource source, String? draftId})? _openingPolicyForm;
  String? _openingPolicyId;
  String? _deletingDraftId;
  int _policyListRevision = 0;
  late final _policyRepository = widget.createPolicyRepository!();
  Future<List<Map<String, dynamic>>>? _drafts;

  bool get _isOpeningPolicyScreen =>
      _openingPolicyForm != null || _openingPolicyId != null;
  bool get _isDraftActionPending =>
      _isOpeningPolicyScreen || _deletingDraftId != null;

  static const _newDraftProgress = CircularProgressIndicator(
    strokeWidth: 2,
    semanticsLabel: 'Loading new draft',
  );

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

  void _selectTab(int index) {
    setState(() {
      _tab = index;
      if (index == 2 && widget.createPolicyRepository != null) {
        _drafts ??= _loadDrafts();
      }
    });
  }

  Future<void> _openPolicyForm(
    _PolicyFormSource source, [
    Map<String, dynamic>? draft,
  ]) async {
    if (_isDraftActionPending) return;

    try {
      final draftId = draft == null ? null : draft['id'] as String;
      setState(() => _openingPolicyForm = (source: source, draftId: draftId));

      final repository = _policyRepository;
      final options = await repository.loadOptions();
      if (!mounted) return;

      final id = draftId ?? PolicyRepository.newId();

      final saved = await Navigator.of(context).push<PolicySaveMode>(
        MaterialPageRoute(
          builder: (_) => PolicyFormScreen(
            initialData: draft,
            options: options,
            loadPolicyholders: repository.listPolicyholders,
            createPolicyholder: repository.createPolicyholder,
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
      if (mounted) setState(() => _openingPolicyForm = null);
    }
  }

  Future<void> _deleteDraft(String id, String title) async {
    if (_isDraftActionPending) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Delete draft?'),
        content: Text('The draft “$title” will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _isDraftActionPending) return;

    setState(() => _deletingDraftId = id);
    final bool deleted;
    try {
      deleted = await _policyRepository.deleteDraft(id);
    } catch (_) {
      if (mounted) _showMessage('Could not delete the draft. Try again.');
      return;
    } finally {
      if (mounted) setState(() => _deletingDraftId = null);
    }
    if (!mounted) return;
    setState(() {
      _drafts = _loadDrafts();
    });
    _showMessage(
      deleted ? 'Draft deleted.' : 'This draft is no longer available.',
    );
  }

  Future<bool> _setPolicyArchived(String policyId, bool archived) async {
    final changed = await _policyRepository.setPolicyArchived(
      policyId,
      archived: archived,
    );
    if (changed && mounted) {
      setState(() => _policyListRevision++);
      _showMessage(archived ? 'Policy archived.' : 'Policy restored.');
    }
    return changed;
  }

  Future<void> _openPolicyDetail(String policyId, bool archived) async {
    if (_isOpeningPolicyScreen) return;
    setState(() => _openingPolicyId = policyId);
    try {
      final details = await (archived
          ? _policyRepository.getArchivedPolicyDetails(policyId)
          : _policyRepository.getActivePolicyDetails(policyId));
      if (!mounted) return;
      if (details == null) {
        _showMessage('Could not load policy details (null returned).');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PolicyDetailScreen(
            policy: details,
            onSetArchived: (archived) => _setPolicyArchived(policyId, archived),
          ),
        ),
      );
    } catch (e, stackTrace) {
      if (!mounted) return;
      _showMessage('Error loading policy details: $e');
      print('Error in _openPolicyDetail: $e');
      print('StackTrace: $stackTrace');
    } finally {
      if (mounted) setState(() => _openingPolicyId = null);
    }
  }

  Widget _buildTabBody(int tabIndex) {
    switch (tabIndex) {
      case 1:
      case 3:
        final archived = tabIndex == 3;
        return _SavedPoliciesTab(
          key: ValueKey((archived, _policyListRevision)),
          archived: archived,
          loadPolicies: archived
              ? _policyRepository.listArchived
              : _policyRepository.listActive,
          onOpenDetail: _isOpeningPolicyScreen
              ? null
              : (policy) => _openPolicyDetail(policy.id, archived),
          openingPolicyId: _openingPolicyId,
        );
      case 2:
        return _buildDrafts();
      default:
        return UpcomingDuesTab(
          days: _dueDays,
          policyRevision: _policyListRevision,
          repository: _policyRepository,
          openingPolicyId: _openingPolicyId,
          onOpenDetail: _isOpeningPolicyScreen
              ? null
              : (id) => _openPolicyDetail(id, false),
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
                onPressed: () => setState(() {
                  _drafts = _loadDrafts();
                }),
                child: const Text('Retry'),
              ),
            ],
          );
        }
        final drafts = snapshot.requireData;
        if (drafts.isEmpty) return _buildDraftsEmptyState(context);

        final openingDraftId = _openingPolicyForm?.draftId;
        return ListView.builder(
          itemCount: drafts.length,
          itemBuilder: (context, index) {
            final draft = drafts[index];
            final id = draft['id'] as String;
            final title =
                draft['policy_number'] as String? ??
                draft['plan_name_as_printed'] as String? ??
                'Untitled draft';
            return ListTile(
              title: Text(title),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Delete draft $title',
                    onPressed: _isDraftActionPending
                        ? null
                        : () => _deleteDraft(id, title),
                    icon: _deletingDraftId == id
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: 'Deleting draft',
                            ),
                          )
                        : const Icon(Icons.delete_outline),
                  ),
                  if (openingDraftId == id)
                    const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Loading draft',
                      ),
                    )
                  else
                    const Icon(Icons.chevron_right),
                ],
              ),
              onTap: _isDraftActionPending
                  ? null
                  : () => _openPolicyForm(_PolicyFormSource.savedDraft, draft),
            );
          },
        );
      },
    );
  }

  Widget _buildDraftsEmptyState(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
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
            onPressed: _isDraftActionPending
                ? null
                : () => _openPolicyForm(_PolicyFormSource.emptyStateButton),
            icon:
                _openingPolicyForm?.source == _PolicyFormSource.emptyStateButton
                ? const SizedBox.square(dimension: 18, child: _newDraftProgress)
                : const Icon(Icons.add),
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
    final hasSession = widget.onSignOut != null;
    final canSignOut = hasSession && !_isSigningOut;
    return Scaffold(
      extendBody: true,
      appBar: PageHeader(
        title: PortfolioNavigationBar.destinations[_tab].label,
        actions: [
          if (hasSession && _tab == 0)
            PopupMenuButton<int>(
              tooltip: 'Filter upcoming dues ($_dueDays days selected)',
              icon: const Icon(Icons.filter_list),
              onSelected: (days) => setState(() => _dueDays = days),
              itemBuilder: (_) => [
                for (final days in [15, 7])
                  CheckedPopupMenuItem(
                    value: days,
                    checked: _dueDays == days,
                    child: Text('Due in $days days'),
                  ),
              ],
            ),
          if (hasSession && _tab == 2)
            IconButton(
              tooltip: 'New Draft',
              onPressed: _isDraftActionPending
                  ? null
                  : () => _openPolicyForm(_PolicyFormSource.newDraftButton),
              icon:
                  _openingPolicyForm?.source == _PolicyFormSource.newDraftButton
                  ? const SizedBox.square(
                      dimension: 22,
                      child: _newDraftProgress,
                    )
                  : const Icon(Icons.add),
            ),
        ],
      ),
      drawer: PortfolioDrawer(
        profileName: widget.profileName,
        profilePhoto: widget.profilePhoto,
        onOpenProfile: widget.onOpenProfile,
        onOpenInsurers: widget.onOpenInsurerInfo,
        onOpenPlans: widget.onOpenPlanInfo,
        onSignOut: canSignOut ? _signOut : null,
      ),
      body: Center(
        child: hasSession
            ? _buildTabBody(_tab)
            : const CircularProgressIndicator(
                semanticsLabel: 'Restoring session',
              ),
      ),
      bottomNavigationBar: PortfolioNavigationBar(
        selectedIndex: _tab,
        onSelected: _selectTab,
      ),
    );
  }
}

class _SavedPoliciesTab extends StatefulWidget {
  const _SavedPoliciesTab({
    super.key,
    required this.archived,
    required this.loadPolicies,
    required this.onOpenDetail,
    required this.openingPolicyId,
  });

  final bool archived;
  final Future<List<ActivePolicy>> Function() loadPolicies;
  final void Function(ActivePolicy)? onOpenDetail;
  final String? openingPolicyId;

  @override
  State<_SavedPoliciesTab> createState() => _SavedPoliciesTabState();
}

class _SavedPoliciesTabState extends State<_SavedPoliciesTab> {
  late Future<List<ActivePolicy>> _policies;

  @override
  void initState() {
    super.initState();
    _policies = widget.loadPolicies();
  }

  @override
  Widget build(BuildContext context) {
    final openDetail = widget.onOpenDetail;
    final statusLabel = widget.archived ? 'archived' : 'active';
    return FutureBuilder(
      future: _policies,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return CircularProgressIndicator(
            semanticsLabel: 'Loading $statusLabel policies',
          );
        }
        if (snapshot.hasError) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Could not load $statusLabel policies.'),
              TextButton(
                onPressed: () => setState(() {
                  _policies = widget.loadPolicies();
                }),
                child: const Text('Retry'),
              ),
            ],
          );
        }

        final policies = snapshot.requireData;
        if (policies.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No $statusLabel policies yet.',
              textAlign: TextAlign.center,
            ),
          );
        }

        return ListView.builder(
          key: PageStorageKey('$statusLabel-policies'),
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
                onTap: openDetail == null ? null : () => openDetail(policy),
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
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                fontSize: 16,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (policy.id == widget.openingPolicyId)
                            const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Loading policy details',
                              ),
                            )
                          else
                            Icon(
                              Icons.chevron_right,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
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
