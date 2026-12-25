import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app/page_header.dart';
import 'policy_form_screen.dart';
import 'policy_detail_screen.dart';
import 'policy_import_screen.dart';
import 'policy_repository.dart';
import 'portfolio_drawer.dart';
import 'portfolio_home.dart';
import 'portfolio_navigation_bar.dart';
import 'upcoming_dues_screen.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({
    super.key,
    this.profileName = '',
    this.profilePhone = '',
    this.profilePhoto,
    required VoidCallback this.onOpenProfile,
    required VoidCallback this.onOpenInsurerInfo,
    required VoidCallback this.onOpenPlanInfo,
    required Future<void> Function() this.onSignOut,
    required PolicyRepository Function() this.createPolicyRepository,
  });

  const PortfolioScreen.restoringSession({super.key})
    : profileName = '',
      profilePhone = '',
      profilePhoto = null,
      onOpenProfile = null,
      onOpenInsurerInfo = null,
      onOpenPlanInfo = null,
      onSignOut = null,
      createPolicyRepository = null;

  final String profileName;
  final String profilePhone;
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

enum _DraftAction { newDraft, importCsv }

class _PortfolioScreenState extends State<PortfolioScreen> {
  int _tab = 0;
  int _dueDays = 15;
  bool _isSigningOut = false;
  bool _isDraftMenuOpen = false;
  bool _isPolicyImportOpen = false;
  ({_PolicyFormSource source, String? draftId})? _openingPolicyForm;
  String? _openingPolicyId;
  String? _deletingDraftId;
  final _policyListRevision = ValueNotifier(0);
  late final _policyRepository = widget.createPolicyRepository!();
  Future<List<ActivePolicy>>? _activePolicies;
  Future<List<Map<String, dynamic>>>? _drafts;

  bool get _isOpeningPolicyScreen =>
      _openingPolicyForm != null ||
      _openingPolicyId != null ||
      _isPolicyImportOpen;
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

  @override
  void dispose() {
    _policyListRevision.dispose();
    super.dispose();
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

  Future<List<ActivePolicy>> _refreshActivePolicies() =>
      _activePolicies = _policyRepository.listActive();

  void _invalidatePolicyLists() {
    _activePolicies = null;
    _policyListRevision.value++;
  }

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
          _invalidatePolicyLists();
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

  Future<void> _openPolicyImport() async {
    if (_isDraftActionPending) return;
    setState(() => _isPolicyImportOpen = true);
    final result = await Navigator.of(context).push<PolicyImportResult>(
      MaterialPageRoute(
        builder: (_) => PolicyImportScreen(repository: _policyRepository),
      ),
    );
    if (!mounted) return;
    setState(() {
      _isPolicyImportOpen = false;
      _drafts = _loadDrafts();
    });
    if (result == null) return;

    final (imported: imported, skipped: skipped) = result;
    final summary = imported == 1
        ? 'Imported 1 draft.'
        : 'Imported $imported drafts.';
    _showMessage(
      skipped == 0
          ? summary
          : '$summary Skipped $skipped matching ${skipped == 1 ? 'policy' : 'policies'}.',
    );
  }

  Future<bool> _setPolicyArchived(String policyId, bool archived) async {
    final changed = await _policyRepository.setPolicyArchived(
      policyId,
      archived: archived,
    );
    if (changed && mounted) {
      setState(_invalidatePolicyLists);
      _showMessage(archived ? 'Policy archived.' : 'Policy restored.');
    }
    return changed;
  }

  Future<void> _openPolicyDetail(
    String policyId,
    bool archived, {
    BuildContext? from,
  }) async {
    if (_isOpeningPolicyScreen) return;
    final launchContext = from ?? context;
    setState(() => _openingPolicyId = policyId);
    try {
      final details = await (archived
          ? _policyRepository.getArchivedPolicyDetails(policyId)
          : _policyRepository.getActivePolicyDetails(policyId));
      if (!mounted ||
          !launchContext.mounted ||
          ModalRoute.of(launchContext)?.isCurrent != true) {
        return;
      }
      if (details == null) {
        _showMessage('Could not load policy details (null returned).');
        return;
      }
      await Navigator.of(launchContext).push<void>(
        MaterialPageRoute(
          builder: (_) => PolicyDetailScreen(
            policy: details,
            agent: (name: widget.profileName, phone: widget.profilePhone),
            onSetArchived: (archived) => _setPolicyArchived(policyId, archived),
          ),
        ),
      );
    } catch (e, stackTrace) {
      if (mounted &&
          launchContext.mounted &&
          ModalRoute.of(launchContext)?.isCurrent == true) {
        _showMessage('Error loading policy details: $e');
      }
      print('Error in _openPolicyDetail: $e');
      print('StackTrace: $stackTrace');
    } finally {
      if (mounted) setState(() => _openingPolicyId = null);
    }
  }

  Future<void> _openUpcomingDues() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => UpcomingDuesScreen(
        repository: _policyRepository,
        policyRevision: _policyListRevision,
        initialDays: _dueDays,
        onDaysChanged: (days) => _dueDays = days,
        onOpenDetail: (context, id) =>
            _openPolicyDetail(id, false, from: context),
      ),
    ),
  );

  Widget _buildTabBody(int tabIndex) {
    switch (tabIndex) {
      case 1:
      case 3:
        final archived = tabIndex == 3;
        return _SavedPoliciesTab(
          key: ValueKey(archived),
          archived: archived,
          policyRevision: _policyListRevision.value,
          loadPolicies: archived
              ? _policyRepository.listArchived
              : () => _activePolicies ?? _refreshActivePolicies(),
          refreshPolicies: archived ? null : _refreshActivePolicies,
          onOpenDetail: _isOpeningPolicyScreen
              ? null
              : (policy) => _openPolicyDetail(policy.id, archived),
          openingPolicyId: _openingPolicyId,
        );
      case 2:
        return _buildDrafts();
      default:
        return PortfolioHome(
          policyRevision: _policyListRevision.value,
          repository: _policyRepository,
          onViewAll: _openUpcomingDues,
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

  Widget _buildDraftMenu() {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<_DraftAction>(
      tooltip: _isDraftMenuOpen ? 'Close draft actions' : 'Draft actions',
      enabled: !_isDraftActionPending,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: colors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      icon: _openingPolicyForm?.source == _PolicyFormSource.newDraftButton
          ? const SizedBox.square(dimension: 22, child: _newDraftProgress)
          : AnimatedRotation(
              turns: _isDraftMenuOpen ? 0.125 : 0,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeInOut,
              child: const Icon(Icons.add),
            ),
      onOpened: () => setState(() => _isDraftMenuOpen = true),
      onCanceled: () => setState(() => _isDraftMenuOpen = false),
      onSelected: (action) {
        setState(() => _isDraftMenuOpen = false);
        switch (action) {
          case _DraftAction.newDraft:
            _openPolicyForm(_PolicyFormSource.newDraftButton);
          case _DraftAction.importCsv:
            _openPolicyImport();
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: _DraftAction.newDraft,
          child: Row(
            spacing: 12,
            children: [Icon(Icons.note_add_outlined), Text('New Draft')],
          ),
        ),
        PopupMenuItem(
          value: _DraftAction.importCsv,
          child: Row(
            spacing: 12,
            children: [Icon(Icons.upload_file_outlined), Text('Import CSV')],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = widget.onSignOut != null;
    final canSignOut = hasSession && !_isSigningOut;
    return Scaffold(
      extendBody: _tab != 0,
      appBar: PageHeader(
        title: PortfolioNavigationBar.destinations[_tab].label,
        actions: [if (hasSession && _tab == 2) _buildDraftMenu()],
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
    required this.policyRevision,
    required this.loadPolicies,
    this.refreshPolicies,
    required this.onOpenDetail,
    required this.openingPolicyId,
  });

  final bool archived;
  final int policyRevision;
  final Future<List<ActivePolicy>> Function() loadPolicies;
  final Future<List<ActivePolicy>> Function()? refreshPolicies;
  final void Function(ActivePolicy)? onOpenDetail;
  final String? openingPolicyId;

  @override
  State<_SavedPoliciesTab> createState() => _SavedPoliciesTabState();
}

class _SavedPoliciesTabState extends State<_SavedPoliciesTab> {
  final _search = TextEditingController();
  late Future<List<ActivePolicy>> _policies;
  RegExp? _searchPattern;

  @override
  void initState() {
    super.initState();
    _policies = widget.loadPolicies();
  }

  @override
  void didUpdateWidget(_SavedPoliciesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.policyRevision != widget.policyRevision) {
      _policies = widget.loadPolicies();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _searchPolicies(String value) {
    final query = value.trim();
    setState(() {
      _searchPattern = query.isEmpty
          ? null
          : RegExp(RegExp.escape(query), caseSensitive: false, unicode: true);
    });
  }

  Future<void> _refresh() async {
    final policies = (widget.refreshPolicies ?? widget.loadPolicies)();
    setState(() {
      _policies = policies;
    });
    try {
      await policies;
    } catch (_) {
      // The FutureBuilder displays the error and offers a retry.
    }
  }

  @override
  Widget build(BuildContext context) {
    final openDetail = widget.onOpenDetail;
    final statusLabel = widget.archived ? 'archived' : 'active';
    final physics = widget.archived
        ? null
        : const AlwaysScrollableScrollPhysics();
    final policyList = FutureBuilder<List<ActivePolicy>>(
      future: _policies,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Loading $statusLabel policies',
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Could not load $statusLabel policies.'),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            ),
          );
        }

        final allPolicies = snapshot.requireData;
        final search = _searchPattern;
        final policies = search == null
            ? allPolicies
            : [
                for (final policy in allPolicies)
                  if (search.hasMatch(policy.policyNumber) ||
                      search.hasMatch(policy.policyholderName ?? ''))
                    policy,
              ];
        if (policies.isEmpty) {
          final emptyState = Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              allPolicies.isEmpty
                  ? 'No $statusLabel policies yet.'
                  : 'No matching active policies.',
              textAlign: TextAlign.center,
            ),
          );
          return widget.archived
              ? emptyState
              : ListView(physics: physics, children: [emptyState]);
        }

        return ListView.builder(
          key: search == null
              ? PageStorageKey('$statusLabel-policies')
              : ValueKey(search.pattern),
          physics: physics,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
    if (widget.archived) return policyList;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _search,
            onChanged: _searchPolicies,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Search by name or policy number',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        _searchPolicies('');
                      },
                    ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(onRefresh: _refresh, child: policyList),
        ),
      ],
    );
  }
}
