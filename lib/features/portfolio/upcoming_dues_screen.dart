import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../app/page_header.dart';
import 'policy_repository.dart';
import 'upcoming_dues_tab.dart';

class UpcomingDuesScreen extends StatefulWidget {
  const UpcomingDuesScreen({
    super.key,
    required this.repository,
    required this.policyRevision,
    required this.initialDays,
    required this.onDaysChanged,
    required this.onOpenDetail,
  });

  final PolicyRepository repository;
  final ValueListenable<int> policyRevision;
  final int initialDays;
  final ValueChanged<int> onDaysChanged;
  final Future<void> Function(BuildContext context, String policyId)
  onOpenDetail;

  @override
  State<UpcomingDuesScreen> createState() => _UpcomingDuesScreenState();
}

class _UpcomingDuesScreenState extends State<UpcomingDuesScreen> {
  late int _days = widget.initialDays;
  String? _openingPolicyId;

  Future<void> _openDetail(String id) async {
    if (_openingPolicyId != null) return;
    setState(() => _openingPolicyId = id);
    try {
      await widget.onOpenDetail(context, id);
    } finally {
      if (mounted) setState(() => _openingPolicyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PageHeader(
        title: 'Upcoming Dues',
        actions: [
          PopupMenuButton<int>(
            tooltip: 'Filter upcoming dues ($_days days selected)',
            icon: const Icon(Icons.filter_list),
            onSelected: (days) {
              setState(() => _days = days);
              widget.onDaysChanged(days);
            },
            itemBuilder: (_) => [
              for (final days in [15, 7])
                CheckedPopupMenuItem(
                  value: days,
                  checked: _days == days,
                  child: Text('Due in $days days'),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 568),
            child: ValueListenableBuilder(
              valueListenable: widget.policyRevision,
              builder: (context, revision, _) => UpcomingDuesTab(
                days: _days,
                policyRevision: revision,
                repository: widget.repository,
                openingPolicyId: _openingPolicyId,
                onOpenDetail: _openingPolicyId == null ? _openDetail : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
