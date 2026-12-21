import 'package:flutter/foundation.dart';

import '../../../core/localization/app_language.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../profile/profile_service.dart';
import '../../reports/models/safety_report.dart';
import '../../reports/screens/report_screen.dart';
import '../../reports/services/report_service.dart';
import '../../offers/screens/request_offers_screen.dart';
import '../../offers/services/offer_service.dart';
import '../../messaging/services/message_service.dart';
import '../models/help_request.dart';
import '../services/request_service.dart';
import 'request_form_screen.dart';
import '../ratings/request_rating_panel.dart';
import '../ratings/request_rating_repository.dart';
import '../scheduling/assistance_schedule_panel.dart';
import '../scheduling/assistance_schedule_repository.dart';
import '../photos/request_photo_panel.dart';
import '../photos/request_photo_repository.dart';

class RequestDetailScreen extends StatefulWidget {
  final String requestId;
  final double? distanceKm;

  // Optional dependencies for automated testing.
  final RequestRepository? requestRepository;
  final ProfileService? profileService;
  final OfferRepository? offerRepository;
  final MessageRepository? messageRepository;
  final ReportRepository? reportRepository;
  final RequestPhotoRepository? photoRepository;

  const RequestDetailScreen({
    super.key,
    required this.requestId,
    this.distanceKm,
    this.requestRepository,
    this.profileService,
    this.offerRepository,
    this.messageRepository,
    this.reportRepository,
    this.photoRepository,
  });

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  static const _showOwnershipDiagnostics =
      kDebugMode && bool.fromEnvironment('SHOW_OWNERSHIP_DIAGNOSTICS');

  late final RequestRepository _repository;
  late final bool _ownsRepository;

  late final ProfileService _profileService;
  late final bool _ownsProfileService;

  HelpRequest? _request;

  bool _loading = true;
  bool _updating = false;
  bool _loadingProfile = true;

  String? _error;
  String? _actionError;
  String? _profileError;

  // Internal FastAPI application user ID.
  String? _applicationUserId;

  String? get _supabaseUserId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  bool _isOwner(HelpRequest request) {
    return _applicationUserId != null &&
        request.requesterId == _applicationUserId;
  }

  bool _canManage(HelpRequest request) {
    return _isOwner(request) && request.isActive;
  }

  String _diagnostics(HelpRequest request) {
    final isOwner = _isOwner(request);
    final isActive = request.isActive;

    return [
      '========== REQUEST OWNERSHIP ==========',
      'Supabase user ID: ${_supabaseUserId ?? "NULL"}',
      'Application user ID: ${_applicationUserId ?? "NULL"}',
      'Request owner ID: ${request.requesterId}',
      'Request ID: ${request.id}',
      'Request status: ${request.status}',
      'Profile loading: $_loadingProfile',
      'Profile error: ${_profileError ?? "None"}',
      'Is owner: $isOwner',
      'Is active: $isActive',
      'Can manage: ${isOwner && isActive}',
      '=======================================',
    ].join('\n');
  }

  void _logOwnership(HelpRequest request) {
    if (!_showOwnershipDiagnostics) return;

    debugPrint(_diagnostics(request));
  }

  Future<void> _copyDiagnostics(HelpRequest request) async {
    final strings = AppStrings.of(context);
    await Clipboard.setData(ClipboardData(text: _diagnostics(request)));

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.diagnosticsCopied)));
  }

  @override
  void initState() {
    super.initState();

    _ownsRepository = widget.requestRepository == null;
    _repository = widget.requestRepository ?? RequestService();

    _ownsProfileService = widget.profileService == null;
    _profileService = widget.profileService ?? ProfileService();

    _loadProfile();
    _loadRequest();
  }

  /// Retrieves the internal application user ID.
  Future<void> _loadProfile() async {
    if (!mounted) return;

    setState(() {
      _loadingProfile = true;
      _profileError = null;
      _applicationUserId = null;
    });

    try {
      final profile = await _profileService.getProfile();

      if (!mounted) return;

      setState(() {
        _applicationUserId = profile.id;
        _loadingProfile = false;
      });

      if (_showOwnershipDiagnostics) {
        debugPrint('Application profile loaded: ${profile.id}');
      }

      final request = _request;

      if (request != null) {
        _logOwnership(request);
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loadingProfile = false;
        _profileError = error.toString();
        _applicationUserId = null;
      });

      if (kDebugMode) {
        debugPrint('Profile loading failed: $error');
      }
    }
  }

  /// Retrieves the latest request details.
  Future<void> _loadRequest() async {
    if (_updating) return;

    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
    });

    try {
      final result = await _repository.getRequestDetail(widget.requestId);

      if (!mounted) return;

      setState(() {
        _request = result;
        _loading = false;
      });

      _logOwnership(result);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  /// CCVO-70: Opens the safety reporting form.
  Future<void> _openReport(ReportTargetType targetType) async {
    final request = _request;

    if (request == null ||
        _applicationUserId == null ||
        _loadingProfile ||
        _profileError != null ||
        _updating ||
        _isOwner(request)) {
      return;
    }

    final targetId = targetType == ReportTargetType.request
        ? request.id
        : request.requesterId;

    final targetLabel = targetType == ReportTargetType.request
        ? request.title
        : 'Requester of "${request.title}"';

    final repository = _repository;

    final reports =
        widget.reportRepository ??
        (repository is RequestService
            ? ReportService(transport: repository)
            : null);

    if (reports == null) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReportScreen(
          targetType: targetType,
          targetId: targetId,
          targetLabel: targetLabel,
          repository: reports,
        ),
      ),
    );
  }

  /// Opens the request's offers and messaging screen.
  Future<void> _openOffers() async {
    final request = _request;
    final currentUserId = _applicationUserId;

    if (request == null ||
        currentUserId == null ||
        _loadingProfile ||
        _updating) {
      return;
    }

    final requestRepository = _repository;

    final api = requestRepository is RequestService ? requestRepository : null;

    final offers =
        widget.offerRepository ??
        (api == null ? null : ApiOfferRepository(api));

    if (offers == null) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RequestOffersScreen(
          requestId: request.id,
          requestOwnerId: request.requesterId,
          currentUserId: currentUserId,
          repository: offers,
          api: api,
          messageRepository: widget.messageRepository,
          isClosed: request.isClosed,
        ),
      ),
    );

    if (!mounted) return;

    await _loadRequest();
  }

  /// Opens the request form with existing information.
  Future<void> _editRequest() async {
    final strings = AppStrings.of(context);
    final request = _request;

    if (request == null || !_canManage(request) || _updating) {
      return;
    }

    final updated = await Navigator.of(context).push<HelpRequest>(
      MaterialPageRoute<HelpRequest>(
        builder: (_) => RequestFormScreen(
          existingRequest: request,
          requestRepository: _repository,
        ),
      ),
    );

    if (!mounted) return;

    if (updated != null) {
      setState(() {
        _request = updated;
        _actionError = null;
      });

      _logOwnership(updated);

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.requestUpdated)));

      await _loadRequest();
    }
  }

  /// Displays a confirmation before completing or canceling.
  Future<void> _confirmStatusChange({
    required String status,
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final request = _request;

    if (request == null || !_canManage(request) || _updating) {
      return;
    }

    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: Text(strings.goBack),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    final current = _request;

    if (current == null ||
        current.id != request.id ||
        !_canManage(current) ||
        _updating) {
      return;
    }

    await _changeStatus(status);
  }

  /// Sends PATCH /requests/{request_id}.
  Future<void> _changeStatus(String status) async {
    final strings = AppStrings.of(context);
    final request = _request;

    if (request == null || !_canManage(request) || _updating) {
      return;
    }

    setState(() {
      _updating = true;
      _actionError = null;
    });

    try {
      final updated = await _repository.updateRequest(
        requestId: request.id,
        changes: {'status': status},
      );

      if (!mounted) return;

      setState(() {
        _request = updated;
      });

      _logOwnership(updated);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'completed'
                ? strings.requestCompleted
                : strings.requestCanceled,
          ),
        ),
      );
    } on RequestApiException catch (error) {
      if (!mounted) return;

      setState(() {
        _actionError = error.message;
      });

      if (error.statusCode == 403 ||
          error.statusCode == 404 ||
          error.statusCode == 409) {
        await _loadLatestAfterActionError();
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _actionError = strings.updateRequestFailed;
      });

      if (kDebugMode) {
        debugPrint('Request status update failed: $error');
      }
    } finally {
      if (mounted) {
        setState(() {
          _updating = false;
        });
      }
    }
  }

  /// Refreshes state after an API conflict or rejection.
  Future<void> _loadLatestAfterActionError() async {
    try {
      final latest = await _repository.getRequestDetail(widget.requestId);

      if (!mounted) return;

      setState(() {
        _request = latest;
      });

      _logOwnership(latest);
    } catch (_) {
      // Preserve the original action error.
    }
  }

  @override
  void dispose() {
    if (_ownsProfileService) {
      _profileService.dispose();
    }

    if (_ownsRepository) {
      (_repository as RequestService).dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return PopScope(
      canPop: !_updating,
      child: Scaffold(
        appBar: AppBar(
          title: Text(strings.requestDetails),
          actions: [
            IconButton(
              tooltip: strings.refreshRequest,
              onPressed: _updating
                  ? null
                  : () async {
                      await Future.wait([_loadProfile(), _loadRequest()]);
                    },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _buildError()
            : _request == null
            ? Center(child: Text(strings.requestNotFound))
            : _buildDetails(_request!),
      ),
    );
  }

  Widget _buildError() {
    final strings = AppStrings.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 16),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () async {
                await Future.wait([_loadProfile(), _loadRequest()]);
              },
              icon: const Icon(Icons.refresh),
              label: Text(strings.retry),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetails(HelpRequest request) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);

    final isOwner = _isOwner(request);
    final canManage = _canManage(request);

    final distanceLabel = widget.distanceKm == null
        ? strings.distanceUnavailable
        : strings.milesAway((widget.distanceKm! * 0.621371).toStringAsFixed(1));

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_loadProfile(), _loadRequest()]);
      },
      child: ListView(
        key: ValueKey('request-details-${request.id}-${request.status}'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          // Request title.
          Text(request.title, style: theme.textTheme.headlineMedium),

          const SizedBox(height: 16),

          // Request category, urgency, and status.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(label: Text(request.categoryLabel)),
              Chip(label: Text(request.urgencyLabel)),
              Chip(label: Text(request.statusLabel)),
            ],
          ),

          const SizedBox(height: 24),

          // Description.
          Text(strings.descriptionLabel, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(request.description),

          const SizedBox(height: 24),

          // Location.
          Text(strings.locationLabel, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(request.area),
          Text(distanceLabel),

          const SizedBox(height: 24),

          // Status.
          Text(strings.statusLabel, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(request.statusLabel),

          if (request.isClosed) ...[
            const SizedBox(height: 16),
            Text(strings.requestClosed),
          ],

          // Existing offers and messaging functionality.
          if (_applicationUserId != null &&
              !_loadingProfile &&
              _profileError == null &&
              (widget.offerRepository != null ||
                  _repository is RequestService)) ...[
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),

            Text(strings.helperOffers, style: theme.textTheme.titleLarge),

            const SizedBox(height: 12),

            OutlinedButton.icon(
              key: const Key('open-offers'),
              onPressed: _updating ? null : _openOffers,
              icon: Icon(
                isOwner ? Icons.people_outline : Icons.volunteer_activism,
              ),
              label: Text(
                request.isClosed
                    ? (isOwner
                          ? strings.reviewOffersMessages
                          : strings.viewOfferMessages)
                    : (isOwner ? strings.reviewOffers : strings.offerToHelp),
              ),
            ),
          ],

          // CCVO-70: Safety reporting controls.
          if (_applicationUserId != null &&
              !_loadingProfile &&
              _profileError == null &&
              !isOwner &&
              (widget.reportRepository != null ||
                  _repository is RequestService)) ...[
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),

            Text(strings.communitySafety, style: theme.textTheme.titleLarge),

            const SizedBox(height: 8),

            Text(strings.reportSafetyHint),

            const SizedBox(height: 12),

            OutlinedButton.icon(
              key: const Key('report-request'),
              onPressed: _updating
                  ? null
                  : () => _openReport(ReportTargetType.request),
              icon: const Icon(Icons.flag_outlined),
              label: Text(strings.reportRequest),
            ),

            const SizedBox(height: 8),

            OutlinedButton.icon(
              key: const Key('report-user'),
              onPressed: _updating
                  ? null
                  : () => _openReport(ReportTargetType.user),
              icon: const Icon(Icons.person_off_outlined),
              label: Text(strings.reportUser),
            ),
          ],

          if (_applicationUserId != null && _repository is RequestService)
            AssistanceSchedulePanel(
              key: ValueKey('schedule-${request.id}-$_applicationUserId'),
              repository: ApiAssistanceScheduleRepository(_repository),
              requestId: request.id,
              userId: _applicationUserId!,
              active: request.isActive,
            ),

          if (request.status == 'completed' &&
              _applicationUserId != null &&
              _repository is RequestService)
            RequestRatingPanel(
              key: ValueKey('rating-${request.id}-$_applicationUserId'),
              requestId: request.id,
              repository: ApiRequestRatingRepository(_repository),
              completed: true,
            ),

          // Owner-only management controls.
          if (canManage) ...[
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 16),

            Text(strings.manageYourRequest, style: theme.textTheme.titleLarge),

            if (widget.photoRepository != null) ...[
              const SizedBox(height: 16),
              RequestPhotoPanel(
                key: ValueKey('request-photo-${request.id}'),
                requestId: request.id,
                repository: widget.photoRepository,
              ),
            ],

            const SizedBox(height: 16),

            OutlinedButton.icon(
              onPressed: _updating ? null : _editRequest,
              icon: const Icon(Icons.edit_outlined),
              label: Text(strings.editRequest),
            ),

            const SizedBox(height: 12),

            FilledButton.icon(
              onPressed: _updating
                  ? null
                  : () => _confirmStatusChange(
                      status: 'completed',
                      title: strings.markCompletedTitle,
                      message: strings.markCompletedMessage,
                      confirmLabel: strings.markCompleted,
                    ),
              icon: const Icon(Icons.check_circle_outline),
              label: Text(strings.markCompleted),
            ),

            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _updating
                  ? null
                  : () => _confirmStatusChange(
                      status: 'canceled',
                      title: strings.cancelRequestTitle,
                      message: strings.cancelRequestMessage,
                      confirmLabel: strings.cancelRequest,
                    ),
              icon: const Icon(Icons.cancel_outlined),
              label: Text(strings.cancelRequest),
            ),
          ],

          // Wait for GET /users/me.
          if (_loadingProfile) ...[
            const SizedBox(height: 24),
            Center(
              child: Column(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(strings.checkingOwnership),
                ],
              ),
            ),
          ],

          // Ownership verification failure.
          if (_profileError != null) ...[
            const SizedBox(height: 24),

            Text(
              strings.ownershipFailure(_profileError!),
              style: TextStyle(color: theme.colorScheme.error),
            ),

            const SizedBox(height: 8),

            OutlinedButton.icon(
              onPressed: _loadingProfile ? null : _loadProfile,
              icon: const Icon(Icons.refresh),
              label: Text(strings.retryOwnership),
            ),
          ],

          // Request update progress.
          if (_updating) ...[
            const SizedBox(height: 20),
            const Center(child: CircularProgressIndicator()),
          ],

          // Request update error.
          if (_actionError != null) ...[
            const SizedBox(height: 20),

            Text(
              _actionError!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],

          // Closed owner request notice.
          if (isOwner && request.isClosed) ...[
            const SizedBox(height: 24),

            Text(strings.closedOwnerNotice, style: theme.textTheme.bodyMedium),
          ],

          const SizedBox(height: 32),

          // Optional developer diagnostics.
          if (_showOwnershipDiagnostics) ...[
            _buildDebugPanel(request),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  Widget _buildDebugPanel(HelpRequest request) {
    final theme = Theme.of(context);

    final isOwner = _isOwner(request);
    final isActive = request.isActive;
    final canManage = _canManage(request);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bug_report_outlined),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  'Ownership Debug',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          SelectableText(
            _diagnostics(request),
            style: theme.textTheme.bodySmall,
          ),

          const SizedBox(height: 12),

          Text(
            canManage
                ? 'RESULT: Management controls should be visible.'
                : 'RESULT: Management controls are hidden.',
            style: TextStyle(
              color: canManage ? Colors.green : theme.colorScheme.error,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Owner match: $isOwner | Active: $isActive',
            style: theme.textTheme.bodySmall,
          ),

          const SizedBox(height: 12),

          OutlinedButton.icon(
            onPressed: () => _copyDiagnostics(request),
            icon: const Icon(Icons.copy_outlined),
            label: Text(AppStrings.of(context).copyDiagnostics),
          ),
        ],
      ),
    );
  }
}
