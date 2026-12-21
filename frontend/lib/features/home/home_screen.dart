import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'zip_code_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization/app_language.dart';
import '../../core/network/retained_results_notice.dart';
import '../../core/theme/app_colors.dart';
import '../notifications/screens/notification_screen.dart';
import '../profile/profile_screen.dart';
import '../requests/models/help_request.dart';
import '../requests/screens/request_detail_screen.dart';
import '../requests/screens/request_form_screen.dart';
import '../requests/services/request_service.dart';
import '../requests/widgets/request_card.dart';
import '../resources/screens/resource_screen.dart';
import '../resources/services/location_service.dart';

typedef _FeedQuery = ({
  double latitude,
  double longitude,
  double radiusKm,
  String? category,
  String? urgency,
});

class HomeScreen extends StatefulWidget {
  final RequestRepository? requestRepository;
  final ResourceLocationRepository? locationRepository;
  final ZipCodeRepository? zipRepository;

  const HomeScreen({
    super.key,
    this.requestRepository,
    this.locationRepository,
    this.zipRepository,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const int _pageSize = 20;
  final _nearbySection = GlobalKey();

  RequestArea? _searchArea;
  final _zipController = TextEditingController();
  String? _zipError;
  bool _zipSearching = false;
  String? _category;
  String? _urgency;
  double _radiusKm = 10;
  int _nextOffset = 0;
  bool _locating = false;
  bool _usingCurrentLocation = false;
  bool _locationUnavailable = false;
  int _feedGeneration = 0;
  _FeedQuery? _loadedQuery;
  _FeedQuery? _pendingQuery;

  void _clearFeed() {
    _requests.clear();
    _loadedQuery = null;
    _nextOffset = 0;
    _hasMore = false;
  }

  bool get _hasActiveFilters =>
      _category != null || _urgency != null || _radiusKm != 10;

  void _resetFilters() {
    if (!_hasActiveFilters) return;
    setState(() {
      _category = null;
      _urgency = null;
      _radiusKm = 10;
    });
    _loadRequests();
  }

  void _changeCategory(String? category) {
    if (category == _category) return;
    setState(() => _category = category);
    _loadRequests();
  }

  void _changeUrgency(String? urgency) {
    if (urgency == _urgency) return;
    setState(() => _urgency = urgency);
    _loadRequests();
  }

  void _changeRadius(double? radius) {
    if (radius == null || radius == _radiusKm) return;
    setState(() => _radiusKm = radius);
    _loadRequests();
  }

  Future<void> _searchZip() async {
    if (_locating || _zipSearching) return;
    final zip = _zipController.text.trim();
    if (!ZipCodeService.isValid(zip)) {
      setState(() => _zipError = 'invalid');
      return;
    }
    setState(() {
      _zipSearching = true;
      _zipError = null;
    });
    try {
      final area = await (widget.zipRepository ?? ZipCodeService()).lookup(zip);
      if (!mounted) return;
      setState(() {
        _usingCurrentLocation = false;
        _locationUnavailable = false;
      });
      await _loadRequests(area: area);
    } catch (_) {
      if (mounted) setState(() => _zipError = 'lookup');
    } finally {
      if (mounted) setState(() => _zipSearching = false);
    }
  }

  late final RequestRepository _requestService;
  late final bool _ownsService;

  final List<HelpRequest> _requests = [];

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;

  ApiFailure? _error;
  ApiFailure? _loadMoreError;

  @override
  void initState() {
    super.initState();

    _ownsService = widget.requestRepository == null;
    _requestService = widget.requestRepository ?? RequestService();

    _useCurrentLocation();
  }

  Future<void> _useCurrentLocation() async {
    if (_locating || _zipSearching) return;
    setState(() {
      _locating = true;
      _locationUnavailable = false;
      _zipError = null;
    });
    final location = await (widget.locationRepository ?? LocationService())
        .getCurrentLocation();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _locationUnavailable = !location.isAvailable;
      if (location.isAvailable) {
        _usingCurrentLocation = true;
      }
    });
    await _loadRequests(
      area: location.isAvailable
          ? RequestArea(
              'Current location',
              location.latitude!,
              location.longitude!,
            )
          : null,
    );
  }

  /// Loads the first page of nearby requests.
  ///
  /// Also used for pull-to-refresh and after request creation.
  Future<void> _loadRequests({RequestArea? area}) async {
    final searchArea = area ?? _searchArea;
    if (searchArea == null) {
      setState(() {
        _loading = false;
        _clearFeed();
      });
      return;
    }
    final query = (
      latitude: searchArea.latitude,
      longitude: searchArea.longitude,
      radiusKm: _radiusKm,
      category: _category,
      urgency: _urgency,
    );
    if (_loading && query == _pendingQuery) return;
    final generation = ++_feedGeneration;
    setState(() {
      _searchArea = searchArea;
      _pendingQuery = query;
      _loading = true;
      _loadingMore = false;
      _error = null;
      _loadMoreError = null;
      if (_loadedQuery != query) _clearFeed();
    });

    try {
      final results = await _requestService.getNearbyRequests(
        latitude: query.latitude,
        longitude: query.longitude,
        radiusKm: query.radiusKm,
        category: query.category,
        urgency: query.urgency,
        limit: _pageSize,
        offset: 0,
      );

      if (!mounted || generation != _feedGeneration) return;

      setState(() {
        final ids = <String>{};
        _requests
          ..clear()
          ..addAll(results.where((item) => ids.add(item.id)));

        _loadedQuery = query;
        _pendingQuery = null;
        _nextOffset = results.length;
        _hasMore = results.length == _pageSize;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _feedGeneration) return;

      setState(() {
        _loading = false;
        _pendingQuery = null;
        final failure = ApiFailure.fromError(error);
        if (!failure.canRetainLoadedData) _clearFeed();
        _error = failure;
      });
    }
  }

  /// Loads additional nearby requests.
  Future<void> _loadMore() async {
    if (_searchArea == null ||
        _loading ||
        _loadingMore ||
        !_hasMore ||
        _error != null) {
      return;
    }
    final generation = _feedGeneration;

    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });

    try {
      final results = await _requestService.getNearbyRequests(
        latitude: _searchArea!.latitude,
        longitude: _searchArea!.longitude,
        radiusKm: _radiusKm,
        category: _category,
        urgency: _urgency,
        limit: _pageSize,
        offset: _nextOffset,
      );

      if (!mounted || generation != _feedGeneration) return;

      setState(() {
        final existingIds = _requests.map((r) => r.id).toSet();

        _requests.addAll(results.where((r) => existingIds.add(r.id)));
        _nextOffset += results.length;

        _hasMore = results.length == _pageSize;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || generation != _feedGeneration) return;

      setState(() {
        _loadingMore = false;
        final failure = ApiFailure.fromError(error);
        if (failure.canRetainLoadedData) {
          _loadMoreError = failure;
        } else {
          _clearFeed();
          _error = failure;
        }
      });
    }
  }

  /// CCVO-66: Opens the request creation form.
  ///
  /// Refreshes the nearby feed after a successful submission.
  Future<void> _openCreateRequest() async {
    if (_searchArea == null) {
      _showNearbyRequests();
      return;
    }
    final created = await Navigator.of(context).push<HelpRequest>(
      MaterialPageRoute<HelpRequest>(
        builder: (_) => RequestFormScreen(
          requestRepository: _requestService,
          nearbyArea: RequestArea(
            _usingCurrentLocation ? 'Nearby' : _searchArea!.name,
            (_searchArea!.latitude * 100).round() / 100,
            (_searchArea!.longitude * 100).round() / 100,
          ),
        ),
      ),
    );

    if (!mounted) return;

    if (created != null) {
      await _loadRequests();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).requestSubmitted)),
      );
    }
  }

  /// Opens request details and refreshes the feed on return.
  Future<void> _openRequest(HelpRequest request) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RequestDetailScreen(
          requestId: request.id,
          distanceKm: request.distanceKm,
        ),
      ),
    );

    if (mounted) {
      await _loadRequests();
    }
  }

  void _showNearbyRequests() {
    final section = _nearbySection.currentContext;
    if (section != null) {
      Scrollable.ensureVisible(
        section,
        duration: const Duration(milliseconds: 250),
      );
    }
  }

  Future<void> _openHelp() async {
    final strings = AppStrings.of(context);
    final requestHelp = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.volunteer_activism_outlined),
              title: Text(strings.requestHelp),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.handshake_outlined),
              title: Text(strings.offerHelp),
              subtitle: Text(strings.browseNearbyRequests),
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
    if (!mounted || requestHelp == null) return;
    if (requestHelp) {
      await _openCreateRequest();
    } else {
      _showNearbyRequests();
    }
  }

  /// Signs out the authenticated user.
  Future<void> _signOut(BuildContext context) async {
    try {
      await Supabase.instance.client.auth.signOut();

      // AuthGate redirects to the sign-in screen.
    } on AuthException {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).profileSignOutFailed)),
      );
    } catch (_) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).signOutUnexpected)),
      );
    }
  }

  @override
  void dispose() {
    _zipController.dispose();
    if (_ownsService) {
      (_requestService as RequestService).dispose();
    }

    super.dispose();
  }

  /// Builds the nearby request feed.
  Widget _buildRequestFeed() {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_searchArea == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(AppStrings.of(context).chooseLocation),
      );
    }

    if (_error != null && _requests.isEmpty) {
      return Column(
        children: [
          const Icon(Icons.error_outline, size: 48),
          const SizedBox(height: 12),
          Text(
            AppStrings.of(context).apiFailureMessage(_error!),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _loadRequests,
            icon: const Icon(Icons.refresh),
            label: Text(AppStrings.of(context).retry),
          ),
        ],
      );
    }

    if (_requests.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: Column(
            children: [
              Text(
                _hasActiveFilters
                    ? AppStrings.of(context).noFilteredRequests
                    : AppStrings.of(context).noNearbyRequests,
                textAlign: TextAlign.center,
              ),
              if (_hasActiveFilters) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('empty-clear-filters'),
                  onPressed: _resetFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: Text(AppStrings.of(context).clearAllFilters),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_error != null)
          RetainedResultsNotice(
            message: AppStrings.of(context).apiFailureMessage(_error!),
            onRetry: _loadRequests,
          ),
        for (final request in _requests) ...[
          RequestCard(request: request, onTap: () => _openRequest(request)),
          const SizedBox(height: 12),
        ],

        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          ),

        if (_loadMoreError != null) ...[
          RetainedResultsNotice(
            message: AppStrings.of(context).apiFailureMessage(_loadMoreError!),
            onRetry: _loadMore,
            retryLabel: AppStrings.of(context).retryLoadingMore,
          ),
        ],

        if (_hasMore &&
            !_loadingMore &&
            _error == null &&
            _loadMoreError == null)
          OutlinedButton.icon(
            onPressed: _loadMore,
            icon: const Icon(Icons.expand_more),
            label: Text(AppStrings.of(context).loadMore),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final strings = AppStrings.of(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Image.asset(
              'assets/brand/logo.png',
              width: 40,
              height: 40,
              fit: BoxFit.contain,
              semanticLabel: strings.brandLogoLabel,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Village Outreach',
                style: textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('open-notifications'),
            tooltip: strings.notifications,
            onPressed: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationScreen(),
                ),
              );
            },
            icon: const Icon(Icons.notifications_outlined),
          ),

          IconButton(
            tooltip: strings.signOut,
            icon: const Icon(Icons.logout_outlined),
            onPressed: () => _signOut(context),
          ),
        ],
      ),

      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadRequests,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                strings.neighborsHelpingNeighbors,
                style: textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(strings.homeIntro, style: textTheme.bodyLarge),
              const SizedBox(height: 24),

              // CCVO-66: Request Help is now interactive.
              Row(
                children: [
                  Expanded(
                    child: _ActionCard(
                      label: strings.requestHelp,
                      icon: Icons.volunteer_activism_outlined,
                      background: AppColors.forestGreen,
                      foreground: AppColors.white,
                      onTap: _openCreateRequest,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ActionCard(
                      label: strings.offerHelp,
                      icon: Icons.handshake_outlined,
                      background: AppColors.sandBeige,
                      foreground: AppColors.charcoal,
                      onTap: _showNearbyRequests,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 28),

              Row(
                key: _nearbySection,
                children: [
                  Expanded(
                    child: Text(
                      strings.nearbyRequests,
                      style: textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: strings.refreshNearbyRequests,
                    onPressed: _loading ? null : _loadRequests,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Text(strings.liveCommunityRequests, style: textTheme.bodyMedium),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _locating || _zipSearching
                    ? null
                    : _useCurrentLocation,
                icon: const Icon(Icons.my_location),
                label: Text(
                  _locating
                      ? strings.publicFindingLocation
                      : strings.publicUseLocation,
                ),
              ),
              if (_locationUnavailable)
                Text(
                  _searchArea != null
                      ? strings.lastLocationFallback
                      : strings.chooseLocation,
                ),
              if (_searchArea != null)
                Text(
                  _usingCurrentLocation
                      ? strings.currentLocation
                      : _searchArea!.name,
                ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('home-zip'),
                controller: _zipController,
                enabled: !_locating && !_zipSearching,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: InputDecoration(
                  labelText: strings.zipLabel,
                  border: const OutlineInputBorder(),
                  errorText: _zipError == null
                      ? null
                      : strings.zipError(_zipError!),
                ),
                onSubmitted: (_) => _searchZip(),
              ),
              OutlinedButton.icon(
                key: const Key('home-zip-search'),
                onPressed: _locating || _zipSearching ? null : _searchZip,
                icon: const Icon(Icons.search),
                label: Text(
                  _zipSearching
                      ? strings.publicFindingLocation
                      : strings.zipSearch,
                ),
              ),
              const SizedBox(height: 16),

              // CCVO-76: Combined server-side request filters.
              DropdownButtonFormField<String?>(
                key: ValueKey('request-category-filter-$_category'),
                initialValue: _category,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: strings.categoryFilter,
                  border: OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(strings.allCategories),
                  ),
                  for (final category in requestCategories.keys)
                    DropdownMenuItem<String?>(
                      value: category,
                      child: Text(strings.requestCategory(category)),
                    ),
                ],
                onChanged: _changeCategory,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                key: ValueKey('request-urgency-filter-$_urgency'),
                initialValue: _urgency,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: strings.urgencyFilter,
                  border: OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(strings.allUrgencyLevels),
                  ),
                  DropdownMenuItem<String?>(
                    value: 'standard',
                    child: Text(strings.standard),
                  ),
                  DropdownMenuItem<String?>(
                    value: 'time_sensitive',
                    child: Text(strings.timeSensitive),
                  ),
                ],
                onChanged: _changeUrgency,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<double>(
                key: ValueKey(
                  'request-distance-filter-$_radiusKm-${strings.distanceUnit.name}',
                ),
                initialValue: _radiusKm,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: strings.distanceFilter,
                  border: OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                    value: 5.0,
                    child: Text(strings.withinKm(5)),
                  ),
                  DropdownMenuItem(
                    value: 10.0,
                    child: Text(strings.withinKm(10)),
                  ),
                  DropdownMenuItem(
                    value: 25.0,
                    child: Text(strings.withinKm(25)),
                  ),
                  DropdownMenuItem(
                    value: 50.0,
                    child: Text(strings.withinKm(50)),
                  ),
                  DropdownMenuItem(
                    value: 100.0,
                    child: Text(strings.withinKm(100)),
                  ),
                ],
                onChanged: _changeRadius,
              ),
              if (_hasActiveFilters) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: const Key('clear-request-filters'),
                    onPressed: _resetFilters,
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    label: Text(strings.clearAll),
                  ),
                ),
              ],

              const SizedBox(height: 16),

              _buildRequestFeed(),
            ],
          ),
        ),
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        onDestinationSelected: (index) {
          if (index == 1) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ResourceScreen()),
            );
          }

          if (index == 2) _openHelp();

          if (index == 3) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(strings.eventsComingSoon)));
          }

          if (index == 4) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
            );
          }
        },
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: strings.home,
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: strings.resources,
          ),
          NavigationDestination(
            icon: Icon(Icons.handshake_outlined),
            label: strings.help,
          ),
          NavigationDestination(
            icon: Icon(Icons.event_outlined),
            label: strings.events,
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: strings.profile,
          ),
        ],
      ),
    );
  }
}

extension _HomeStrings on AppStrings {
  String get currentLocation =>
      spanish ? 'Ubicación actual' : 'Current location';

  String get lastLocationFallback => spanish
      ? 'No se pudo obtener tu ubicación. Se muestran resultados cerca de tu última ubicación.'
      : 'Location unavailable. Showing results near your last location.';

  String get chooseLocation => spanish
      ? 'Usa tu ubicación actual o ingresa un código postal.'
      : 'Use your current location or enter a ZIP code.';
  String get zipLabel => spanish ? 'Código postal' : 'ZIP code';
  String get zipSearch => spanish ? 'Buscar código postal' : 'Search ZIP code';
  String zipError(String error) => error == 'invalid'
      ? (spanish ? 'Ingresa cinco dígitos.' : 'Enter a five-digit ZIP code.')
      : (spanish
            ? 'No se pudo encontrar el código postal.'
            : 'Unable to find ZIP code. Try again.');

  String get browseNearbyRequests =>
      spanish ? 'Ver solicitudes cercanas' : 'Browse nearby requests';

  String get eventsComingSoon => spanish
      ? 'Los eventos estarán disponibles en una próxima actualización.'
      : 'Events are coming in a future update.';
}

/// Reusable Home screen action card.
class _ActionCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;

  const _ActionCard({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 104),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: foreground, size: 28),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}
