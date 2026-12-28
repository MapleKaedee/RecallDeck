import 'package:flutter/material.dart';

import 'data/auth_session_store.dart';
import 'data/catalog_api_client.dart';
import 'data/supabase_auth_client.dart';
import 'formatters.dart';
import 'models.dart';

Future<String?> showDeclineSubmissionDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    builder: (context) => const DeclineSubmissionDialog(),
  );
}

class DeclineSubmissionDialog extends StatefulWidget {
  const DeclineSubmissionDialog({super.key});

  @override
  State<DeclineSubmissionDialog> createState() =>
      _DeclineSubmissionDialogState();
}

class _DeclineSubmissionDialogState extends State<DeclineSubmissionDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _reasonController.text.trim();
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 312),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Text(
                  'Decline submission?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    height: 26 / 20,
                    color: Color(0xFF1B1C22),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Text(
                  'Explain what needs to be fixed so the creator can update '
                  'and resubmit.',
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    color: Color(0xFF565862),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextField(
                  key: const Key('decline_reason_field'),
                  controller: _reasonController,
                  minLines: 3,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    color: Color(0xFF1B1C22),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Write rejection reason...',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF6C6E78),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFECE9E0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('decline_dialog_cancel'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF565862),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      key: const Key('decline_dialog_confirm'),
                      onPressed: trimmed.isEmpty
                          ? null
                          : () => Navigator.of(context).pop(trimmed),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFBE3119),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Decline',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ModerationQueuePage extends StatefulWidget {
  const ModerationQueuePage({
    super.key,
    required this.authClient,
    required this.catalogApiClient,
    required this.session,
    required this.onSessionUpdated,
    required this.onCatalogChanged,
  });

  final SupabaseAuthClient authClient;
  final CatalogApiClient catalogApiClient;
  final AuthSession session;
  final ValueChanged<AuthSession> onSessionUpdated;
  final Future<void> Function() onCatalogChanged;

  @override
  State<ModerationQueuePage> createState() => _ModerationQueuePageState();
}

class _ModerationQueuePageState extends State<ModerationQueuePage> {
  late AuthSession _session;
  List<DeckSubmission> _submissions = const [];
  SubmissionStatus _selectedStatus = SubmissionStatus.pending;
  bool _isLoading = true;
  bool _isOffline = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _loadQueue();
  }

  Future<void> _ensureFreshSession() async {
    final valid = await widget.authClient.ensureValidSession(_session);
    if (valid.accessToken != _session.accessToken ||
        valid.isAdmin != _session.isAdmin) {
      _session = valid;
      widget.onSessionUpdated(valid);
    }
  }

  Future<void> _loadQueue() async {
    setState(() {
      _isLoading = true;
      _isOffline = false;
      _errorMessage = null;
    });
    try {
      await _ensureFreshSession();
      final items = await widget.catalogApiClient.fetchModerationQueue(
        accessToken: _session.accessToken,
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

  Future<void> _openReview(DeckSubmission submission) async {
    final updated = await Navigator.of(context).push<DeckSubmission>(
      MaterialPageRoute(
        builder: (context) => SubmissionReviewPage(
          authClient: widget.authClient,
          catalogApiClient: widget.catalogApiClient,
          session: _session,
          onSessionUpdated: (next) {
            _session = next;
            widget.onSessionUpdated(next);
          },
          submission: submission,
        ),
      ),
    );
    if (!mounted || updated == null) {
      return;
    }
    setState(() {
      _submissions = _submissions
          .map((item) => item.slug == updated.slug ? updated : item)
          .toList();
    });
    await widget.onCatalogChanged();
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _submissions
        .where((item) => item.status == SubmissionStatus.pending)
        .length;
    final filtered = _submissions
        .where((item) => item.status == _selectedStatus)
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      appBar: AppBar(
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Moderation queue',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 22 / 18,
              ),
            ),
            Text(
              '$pendingCount pending review',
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
            tooltip: 'Refresh queue',
            onPressed: _isLoading ? null : _loadQueue,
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
                          : 'Unable to load moderation queue',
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
                      onPressed: _loadQueue,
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
                      _ModChip(
                        itemKey: const Key('mod_filter_pending'),
                        label: 'Pending ($pendingCount)',
                        isSelected: _selectedStatus == SubmissionStatus.pending,
                        onTap: () => setState(
                          () => _selectedStatus = SubmissionStatus.pending,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _ModChip(
                        itemKey: const Key('mod_filter_published'),
                        label: 'Published',
                        isSelected:
                            _selectedStatus == SubmissionStatus.published,
                        onTap: () => setState(
                          () => _selectedStatus = SubmissionStatus.published,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _ModChip(
                        itemKey: const Key('mod_filter_rejected'),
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
                    onRefresh: _loadQueue,
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 120),
                              Center(
                                child: Text(
                                  'No submissions in this queue',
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
                              return _QueueRow(
                                submission: item,
                                onReview: () => _openReview(item),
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

class _ModChip extends StatelessWidget {
  const _ModChip({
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

class _QueueRow extends StatelessWidget {
  const _QueueRow({required this.submission, required this.onReview});

  final DeckSubmission submission;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFDCD8CC))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                if (submission.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    submission.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: Color(0xFF565862),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  '${cardCountLabel(submission.cardCount)} · '
                  'by ${submission.authorName}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6C6E78),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            key: Key('moderation_review_${submission.slug}'),
            onPressed: onReview,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1E50A2),
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Review',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class SubmissionReviewPage extends StatefulWidget {
  const SubmissionReviewPage({
    super.key,
    required this.authClient,
    required this.catalogApiClient,
    required this.session,
    required this.onSessionUpdated,
    required this.submission,
  });

  final SupabaseAuthClient authClient;
  final CatalogApiClient catalogApiClient;
  final AuthSession session;
  final ValueChanged<AuthSession> onSessionUpdated;
  final DeckSubmission submission;

  @override
  State<SubmissionReviewPage> createState() => _SubmissionReviewPageState();
}

class _SubmissionReviewPageState extends State<SubmissionReviewPage> {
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

  final TextEditingController _searchController = TextEditingController();

  late AuthSession _session;
  List<BrowserCard> _cards = const [];
  String _query = '';
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _loadCards();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _ensureFreshSession() async {
    final valid = await widget.authClient.ensureValidSession(_session);
    if (valid.accessToken != _session.accessToken ||
        valid.isAdmin != _session.isAdmin) {
      _session = valid;
      widget.onSessionUpdated(valid);
    }
  }

  Future<void> _loadCards() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await _ensureFreshSession();
      final loaded = await widget.catalogApiClient.fetchSubmissionCards(
        widget.submission,
        accessToken: _session.accessToken,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _cards = loaded;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _errorMessage = '$error';
      });
    }
  }

  Future<void> _handleApprove() async {
    setState(() => _isSubmitting = true);
    try {
      await _ensureFreshSession();
      final updated = await widget.catalogApiClient.approveSubmission(
        accessToken: _session.accessToken,
        slug: widget.submission.slug,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(updated);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Unable to approve deck: $error')),
      );
    }
  }

  Future<void> _handleDecline() async {
    final reason = await showDeclineSubmissionDialog(context);
    if (reason == null || !mounted) {
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      await _ensureFreshSession();
      final updated = await widget.catalogApiClient.declineSubmission(
        accessToken: _session.accessToken,
        slug: widget.submission.slug,
        reason: reason,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(updated);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Unable to decline deck: $error')),
      );
    }
  }

  String _formatDate(DateTime utcDate) {
    final local = utcDate.toLocal();
    return '${_months[local.month - 1]} ${local.day}';
  }

  @override
  Widget build(BuildContext context) {
    final submission = widget.submission;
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
    final normalized = _query.trim().toLowerCase();
    final filteredCards = normalized.isEmpty
        ? _cards
        : _cards.where((card) {
            return card.term.toLowerCase().contains(normalized) ||
                card.reading.toLowerCase().contains(normalized) ||
                card.meaning.toLowerCase().contains(normalized) ||
                card.example.toLowerCase().contains(normalized);
          }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      appBar: AppBar(
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Review deck',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 22 / 18,
              ),
            ),
            Text(
              '${submission.status.displayLabel} · '
              '${cardCountLabel(submission.cardCount)}',
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFDCD8CC))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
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
                if (submission.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    submission.description,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: Color(0xFF565862),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  'By ${submission.authorName} · '
                  '${cardCountLabel(submission.cardCount)} · '
                  'Submitted ${_formatDate(submission.createdAt)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6C6E78),
                  ),
                ),
                if (submission.status == SubmissionStatus.rejected &&
                    submission.rejectionReason.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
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
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFECE9E0),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(Icons.search, size: 20, color: Color(0xFF565862)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('review_search_field'),
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF1B1C22),
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Search cards in submission',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF565862),
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFDCD8CC)),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF1E50A2)),
                  )
                : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF565862),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _loadCards,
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
                : filteredCards.isEmpty
                ? const Center(
                    child: Text(
                      'No matching cards',
                      style: TextStyle(fontSize: 14, color: Color(0xFF565862)),
                    ),
                  )
                : ListView.builder(
                    itemCount: filteredCards.length,
                    itemBuilder: (context, index) {
                      final card = filteredCards[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0xFFDCD8CC)),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    card.reading.isNotEmpty
                                        ? '${card.term} ${card.reading}'
                                        : card.term,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF1B1C22),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    card.meaning,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF1B1C22),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (card.example.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                card.example,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6C6E78),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFDCD8CC))),
          ),
          child: Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const Key('review_decline_button'),
                  onPressed: _isSubmitting ? null : _handleDecline,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF6D7D2),
                    foregroundColor: const Color(0xFFBE3119),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Decline',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('review_approve_button'),
                  onPressed: _isSubmitting ? null : _handleApprove,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF00763F),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Approve & Publish',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
