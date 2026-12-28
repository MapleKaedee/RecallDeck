import 'package:flutter/material.dart';

import 'data/auth_session_store.dart';
import 'data/catalog_api_client.dart';
import 'data/supabase_auth_client.dart';
import 'formatters.dart';
import 'models.dart';

class MySubmissionsPage extends StatefulWidget {
  const MySubmissionsPage({
    super.key,
    required this.authClient,
    required this.catalogApiClient,
    required this.session,
    required this.onSessionUpdated,
  });

  final SupabaseAuthClient authClient;
  final CatalogApiClient catalogApiClient;
  final AuthSession session;
  final ValueChanged<AuthSession> onSessionUpdated;

  @override
  State<MySubmissionsPage> createState() => _MySubmissionsPageState();
}

class _MySubmissionsPageState extends State<MySubmissionsPage> {
  static const _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  late AuthSession _session;
  List<DeckSubmission> _submissions = const [];
  SubmissionStatus? _selectedStatus;
  bool _isLoading = true;
  bool _isOffline = false;
  String? _errorMessage;
  Set<String> _busySlugs = <String>{};

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _loadSubmissions();
  }

  Future<void> _ensureFreshSession() async {
    final valid = await widget.authClient.ensureValidSession(_session);
    if (valid.accessToken != _session.accessToken ||
        valid.isAdmin != _session.isAdmin) {
      _session = valid;
      widget.onSessionUpdated(valid);
    }
  }

  Future<void> _loadSubmissions() async {
    setState(() {
      _isLoading = true;
      _isOffline = false;
      _errorMessage = null;
    });
    try {
      await _ensureFreshSession();
      final items = await widget.catalogApiClient.fetchMySubmissions(
        accessToken: _session.accessToken,
        authorId: _session.userId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _submissions = items;
        _isLoading = false;
      });
    } on AuthOfflineException {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _isOffline = true;
      });
    } on CatalogOfflineException {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _isOffline = true;
      });
    } on AuthApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _errorMessage = error.message;
      });
    } on CatalogApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _errorMessage = error.message;
      });
    }
  }

  Future<void> _deleteSubmission(DeckSubmission submission) async {
    if (_busySlugs.contains(submission.slug)) {
      return;
    }
    setState(() {
      _busySlugs = {..._busySlugs, submission.slug};
    });
    try {
      await _ensureFreshSession();
      await widget.catalogApiClient.deleteSubmission(
        accessToken: _session.accessToken,
        slug: submission.slug,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _submissions = _submissions
            .where((item) => item.slug != submission.slug)
            .toList();
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Unable to remove submission: $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          final next = Set<String>.of(_busySlugs)..remove(submission.slug);
          _busySlugs = next;
        });
      }
    }
  }

  String _formatDate(DateTime utcDate) {
    final local = utcDate.toLocal();
    return '${_months[local.month - 1]} ${local.day}';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedStatus == null
        ? _submissions
        : _submissions.where((item) => item.status == _selectedStatus).toList();
    final deckLabel = _submissions.length == 1 ? 'deck' : 'decks';

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      appBar: AppBar(
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'My submissions',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 22 / 18,
              ),
            ),
            Text(
              '${_submissions.length} $deckLabel submitted',
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh submissions',
            onPressed: _isLoading ? null : _loadSubmissions,
          ),
        ],
        backgroundColor: const Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF1E50A2)),
            )
          : (_isOffline || _errorMessage != null)
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isOffline
                          ? Icons.cloud_off_outlined
                          : Icons.error_outline,
                      size: 36,
                      color: const Color(0xFF565862),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _isOffline
                          ? 'No internet connection'
                          : 'Unable to load submissions',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1B1C22),
                      ),
                    ),
                    if (!_isOffline && _errorMessage != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF565862),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _loadSubmissions,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1E50A2),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    children: [
                      _StatusFilterChip(
                        itemKey: const Key('my_submissions_filter_all'),
                        label: 'All',
                        isSelected: _selectedStatus == null,
                        onTap: () => setState(() => _selectedStatus = null),
                      ),
                      const SizedBox(width: 8),
                      _StatusFilterChip(
                        itemKey: const Key('my_submissions_filter_pending'),
                        label: 'Pending',
                        isSelected: _selectedStatus == SubmissionStatus.pending,
                        onTap: () => setState(
                          () => _selectedStatus = SubmissionStatus.pending,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusFilterChip(
                        itemKey: const Key('my_submissions_filter_published'),
                        label: 'Published',
                        isSelected:
                            _selectedStatus == SubmissionStatus.published,
                        onTap: () => setState(
                          () => _selectedStatus = SubmissionStatus.published,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusFilterChip(
                        itemKey: const Key('my_submissions_filter_rejected'),
                        label: 'Rejected',
                        isSelected:
                            _selectedStatus == SubmissionStatus.rejected,
                        onTap: () => setState(
                          () => _selectedStatus = SubmissionStatus.rejected,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFDCD8CC),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: const Color(0xFF1E50A2),
                    onRefresh: _loadSubmissions,
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 120),
                              Center(
                                child: Text(
                                  'No submissions found',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF565862),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              return _SubmissionRow(
                                submission: item,
                                dateLabel: _formatDate(item.updatedAt),
                                isBusy: _busySlugs.contains(item.slug),
                                onDelete: () => _deleteSubmission(item),
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.itemKey,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Key itemKey;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: itemKey,
      color: isSelected ? const Color(0xFF1E50A2) : const Color(0xFFECE9E0),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isSelected ? Colors.white : const Color(0xFF565862),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SubmissionRow extends StatelessWidget {
  const _SubmissionRow({
    required this.submission,
    required this.dateLabel,
    required this.isBusy,
    required this.onDelete,
  });

  final DeckSubmission submission;
  final String dateLabel;
  final bool isBusy;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final (badgeBg, badgeFg) = switch (submission.status) {
      SubmissionStatus.published => (
        const Color(0xFFCFE6D9),
        const Color(0xFF00763F),
      ),
      SubmissionStatus.rejected => (
        const Color(0xFFF6D7D2),
        const Color(0xFFBE3119),
      ),
      _ => (const Color(0xFFF5E6C8), const Color(0xFF8A5300)),
    };

    final meta = switch (submission.status) {
      SubmissionStatus.published =>
        '${cardCountLabel(submission.cardCount)} · Live in Download decks · '
            'v${submission.version}',
      SubmissionStatus.rejected =>
        '${cardCountLabel(submission.cardCount)} · Reviewed $dateLabel',
      _ => '${cardCountLabel(submission.cardCount)} · Submitted $dateLabel',
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFDCD8CC))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        submission.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1B1C22),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDDE5F3),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        submission.level,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1E50A2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  submission.status.displayLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  meta,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6C6E78),
                  ),
                ),
              ),
              if (submission.status == SubmissionStatus.pending)
                TextButton(
                  key: Key('submission_withdraw_${submission.slug}'),
                  onPressed: isBusy ? null : onDelete,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF565862),
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Withdraw',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                )
              else if (submission.status == SubmissionStatus.rejected)
                TextButton(
                  key: Key('submission_delete_${submission.slug}'),
                  onPressed: isBusy ? null : onDelete,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFBE3119),
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Delete',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
            ],
          ),
          if (submission.status == SubmissionStatus.rejected &&
              submission.rejectionReason.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF2F0),
                borderRadius: BorderRadius.circular(6),
                border: const Border(
                  left: BorderSide(color: Color(0xFFBE3119), width: 3),
                ),
              ),
              child: Text(
                'Reason: ${submission.rejectionReason}',
                style: const TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: Color(0xFF8C2312),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
