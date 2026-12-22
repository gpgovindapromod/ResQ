import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/shelter_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/offline_map_tile_provider.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';
import 'shelter_details_screen.dart';
import 'widgets/shelter_card.dart';

class ShelterScreen extends StatefulWidget {
  final VoidCallback? onOpenMainMap;

  const ShelterScreen({super.key, this.onOpenMainMap});

  @override
  State<ShelterScreen> createState() => _ShelterScreenState();
}

class _ShelterScreenState extends State<ShelterScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _filter = 'Nearest';
  bool _showMapView = false;

  @override
  void initState() {
    super.initState();
    final supa = SupabaseAuthService.instance;
    if (supa.isConfigured && supa.hasSession) {
      ShelterSyncService.instance.acquireWatch();
      ShelterSyncService.instance.refreshShelters(useNearbyRpc: true);
    }
  }

  @override
  void dispose() {
    ShelterSyncService.instance.releaseWatch();
    _searchController.dispose();
    super.dispose();
  }

  void _openDetails(BuildContext context, ShelterInfo shelter) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ShelterDetailsScreen(
          shelter: shelter,
          onOpenMap: widget.onOpenMainMap,
        ),
      ),
    );
  }

  void _navigateToShelter(BuildContext context, ShelterInfo shelter) {
    AppStateService.instance.startNavigationTo(shelter);
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    widget.onOpenMainMap?.call();
  }

  void _selectFilter(String nextFilter) {
    setState(() => _filter = nextFilter);
    final supa = SupabaseAuthService.instance;
    if (supa.isConfigured &&
        supa.hasSession &&
        !AppStateService.instance.isOffline) {
      ShelterSyncService.instance.refreshShelters(
        useNearbyRpc: nextFilter == 'Nearest',
      );
    }
  }

  List<ShelterInfo> _applyFilters(List<ShelterInfo> all) {
    final q = _query.trim().toLowerCase();
    final filtered = all.where((s) {
      final matchesQuery = q.isEmpty ||
          s.name.toLowerCase().contains(q) ||
          s.address.toLowerCase().contains(q) ||
          s.district.toLowerCase().contains(q) ||
          s.amenities.any((a) => a.toLowerCase().contains(q)) ||
          s.resources.any((r) => r.toLowerCase().contains(q));
      if (!matchesQuery) return false;
      return switch (_filter) {
        'Available' => s.availability == ShelterAvailability.open ||
            s.availability == ShelterAvailability.fillingFast,
        'Medical' => s.hasMedical,
        'Pets' => s.petsAllowed,
        _ => true,
      };
    }).toList();
    if (_filter == 'Nearest') {
      filtered.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    }
    return filtered;
  }

  String _formatUpdatedTimestamp(DateTime? utc) {
    if (utc == null) return 'previously saved';
    final local = utc.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $hh:$mm';
  }

  Widget? _buildLocationNotice(
    BuildContext context,
    LocationService loc,
    AppLocalizations appLoc,
  ) {
    final c = context.resqColors;
    if (!loc.serviceEnabled) {
      return ResqCard(
        backgroundColor: c.infoBg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.location_off_outlined, color: c.infoText),
                const SizedBox(width: AppTokens.s12),
                Expanded(
                  child: Text(
                    appLoc.tr('Location unavailable — showing district shelter directory.'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.infoText),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => LocationService.instance.initOnAppStart(
                  promptSettingsIfDisabled: true,
                  forcePrompt: true,
                ),
                child: Text(appLoc.tr('Enable')),
              ),
            ),
          ],
        ),
      );
    }
    if (!loc.permissionGranted &&
        SupabaseAuthService.instance.hasSession) {
      return ResqCard(
        backgroundColor: c.infoBg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.my_location_outlined, color: c.infoText),
                const SizedBox(width: AppTokens.s12),
                Expanded(
                  child: Text(
                    appLoc.tr('Location permission denied — showing district shelters without live distance.'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.infoText),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => LocationService.instance.initOnAppStart(
                  promptSettingsIfDisabled: false,
                  forcePrompt: true,
                ),
                child: Text(appLoc.tr('Allow')),
              ),
            ),
          ],
        ),
      );
    }
    return null;
  }

  Widget? _buildSyncBanner(
    BuildContext context,
    AppStateService state,
    ShelterSyncService sync,
    AppLocalizations loc,
  ) {
    final c = context.resqColors;
    if (sync.loadStatus == ShelterLoadStatus.serverError && state.shelters.isNotEmpty) {
      return ResqCard(
        backgroundColor: c.riskMediumBg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: c.riskMediumText),
                const SizedBox(width: AppTokens.s12),
                Expanded(
                  child: Text(
                    '${sync.errorMessage ?? 'Server error'} • Cached ${_formatUpdatedTimestamp(sync.lastUpdatedAt)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.riskMediumText),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => sync.refreshShelters(useNearbyRpc: _filter == 'Nearest'),
                child: Text(loc.tr('Retry')),
              ),
            ),
          ],
        ),
      );
    }
    if ((state.isOffline || sync.loadStatus == ShelterLoadStatus.networkUnavailable) &&
        state.sheltersUsingCachedData &&
        state.shelters.isNotEmpty) {
      return ResqCard(
        backgroundColor: c.riskMediumBg,
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, color: c.riskMediumText),
            const SizedBox(width: AppTokens.s12),
            Expanded(
              child: Text(
                loc.tr('Showing cached offline shelters (may be outdated) • Updated ${_formatUpdatedTimestamp(sync.lastUpdatedAt)}'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.riskMediumText),
              ),
            ),
          ],
        ),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;
    final sync = ShelterSyncService.instance;
    final location = LocationService.instance;
    final isWide = MediaQuery.sizeOf(context).width >= AppTokens.tabletBreakpoint;

    return AnimatedBuilder(
      animation: Listenable.merge([state, sync, location]),
      builder: (context, _) {
        final shelters = _applyFilters(state.shelters);
        final isLoadingInitial =
            sync.loadStatus == ShelterLoadStatus.loading && shelters.isEmpty;
        final isFatalError =
            sync.loadStatus == ShelterLoadStatus.serverError && shelters.isEmpty;
        final isNetworkEmpty =
            sync.loadStatus == ShelterLoadStatus.networkUnavailable && shelters.isEmpty;
        final hasActiveFilter = _query.trim().isNotEmpty || _filter != 'Nearest';
        final locationBanner = _buildLocationNotice(context, location, loc);
        final syncBanner = _buildSyncBanner(context, state, sync, loc);
        final activeBanners = <Widget>[?syncBanner, ?locationBanner];

        return Scaffold(
          appBar: UniversalHeader(
            title: loc.translate('shelter_locator'),
            showBackButton: true,
          ),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No shelters loaded',
              emptyMessage: 'Refresh to view the relief camp directory.',
              emptyIcon: Icons.night_shelter_outlined,
              child: Column(
                children: [
                  if (sync.loadStatus == ShelterLoadStatus.loading && shelters.isNotEmpty)
                    const LinearProgressIndicator(),
                  ResponsiveContent(
                    maxWidth: isWide ? 1040 : AppTokens.maxContentWidth,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s12, AppTokens.s16, AppTokens.s8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isWide) ...[
                            SegmentedButton<bool>(
                              segments: [
                                ButtonSegment(value: false, label: Text(loc.tr('List')), icon: const Icon(Icons.list_rounded)),
                                ButtonSegment(value: true, label: Text(loc.tr('Map')), icon: const Icon(Icons.map_outlined)),
                              ],
                              selected: {_showMapView},
                              onSelectionChanged: (v) => setState(() => _showMapView = v.first),
                            ),
                            const SizedBox(height: AppTokens.s12),
                          ],
                          ResqSearchField(
                            controller: _searchController,
                            hintText: loc.translate('search_shelters'),
                            onChanged: (v) => setState(() => _query = v),
                            onClear: () => setState(() => _query = ''),
                          ),
                          const SizedBox(height: AppTokens.s12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilterChip(
                                  label: Text(loc.translate('nearest')),
                                  selected: _filter == 'Nearest',
                                  onSelected: (_) => _selectFilter('Nearest'),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  label: Text(loc.translate('available')),
                                  selected: _filter == 'Available',
                                  onSelected: (_) => _selectFilter('Available'),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.medical_services_outlined, size: 16),
                                  label: Text(loc.translate('medical')),
                                  selected: _filter == 'Medical',
                                  onSelected: (_) => _selectFilter('Medical'),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.pets_outlined, size: 16),
                                  label: Text(loc.translate('pets')),
                                  selected: _filter == 'Pets',
                                  onSelected: (_) => _selectFilter('Pets'),
                                ),
                                const SizedBox(width: AppTokens.s4),
                                IconButton(
                                  tooltip: 'Refresh shelters',
                                  icon: const Icon(Icons.refresh_rounded),
                                  onPressed: () => sync.refreshShelters(
                                    useNearbyRpc: _filter == 'Nearest',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: isLoadingInitial
                        ? ListView.separated(
                            padding: const EdgeInsets.all(AppTokens.s16),
                            itemCount: 4,
                            separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
                            itemBuilder: (_, _) => const SkeletonCard(),
                          )
                        : isFatalError
                            ? _buildScrollableStatus(
                                banners: activeBanners,
                                child: ErrorStateView(
                                  title: 'Unable to load shelters',
                                  message: sync.errorMessage ??
                                      'Please check your connection and try again.',
                                  onRetry: () => sync.refreshShelters(
                                    useNearbyRpc: _filter == 'Nearest',
                                  ),
                                ),
                              )
                            : isNetworkEmpty
                                ? _buildScrollableStatus(
                                    banners: activeBanners,
                                    child: ErrorStateView(
                                      title: 'Network unavailable',
                                      message: sync.errorMessage ??
                                          'Reconnect to load live relief shelters.',
                                      onRetry: () => sync.refreshShelters(
                                        useNearbyRpc: _filter == 'Nearest',
                                      ),
                                    ),
                                  )
                                : shelters.isEmpty
                                    ? _buildScrollableStatus(
                                        banners: activeBanners,
                                        child: EmptyStateView(
                                          icon: Icons.night_shelter_outlined,
                                          title: hasActiveFilter
                                              ? 'No matching relief camps'
                                              : 'No shelters found',
                                          message: hasActiveFilter
                                              ? 'Try clearing filters or searching another area.'
                                              : 'No active verified shelters are currently listed for this search radius.',
                                          actionLabel: hasActiveFilter
                                              ? 'Reset Filters'
                                              : 'Refresh',
                                          onAction: () {
                                            if (hasActiveFilter) {
                                              _searchController.clear();
                                              _selectFilter('Nearest');
                                              setState(() => _query = '');
                                            } else {
                                              sync.refreshShelters(
                                                useNearbyRpc: _filter == 'Nearest',
                                              );
                                            }
                                          },
                                        ),
                                      )
                                    : isWide
                                        ? Row(
                                            children: [
                                              Expanded(
                                                flex: 5,
                                                child: _buildList(
                                                  context,
                                                  shelters,
                                                  banners: activeBanners,
                                                ),
                                              ),
                                              Expanded(
                                                flex: 5,
                                                child: Padding(
                                                  padding: const EdgeInsets.all(AppTokens.s16),
                                                  child: _buildMap(context, shelters, cs),
                                                ),
                                              ),
                                            ],
                                          )
                                        : (_showMapView
                                            ? Padding(
                                                padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s16, 96),
                                                child: _buildMap(context, shelters, cs),
                                              )
                                            : ResponsiveContent(
                                                child: _buildList(
                                                  context,
                                                  shelters,
                                                  banners: activeBanners,
                                                ),
                                              )),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildScrollableStatus({
    required List<Widget> banners,
    required Widget child,
  }) {
    if (banners.isEmpty) return child;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s16, 96),
      children: [
        for (final banner in banners) ...[
          banner,
          const SizedBox(height: AppTokens.s8),
        ],
        child,
      ],
    );
  }

  Widget _buildList(
    BuildContext context,
    List<ShelterInfo> shelters, {
    List<Widget> banners = const [],
  }) {
    final total = banners.length + shelters.length;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s16, 96),
      itemCount: total,
      separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
      itemBuilder: (context, index) {
        if (index < banners.length) {
          return banners[index];
        }
        final s = shelters[index - banners.length];
        return ShelterCard(
          shelter: s,
          onViewDetails: () => _openDetails(context, s),
          onDirections: () => _navigateToShelter(context, s),
        );
      },
    );
  }

  Widget _buildMap(BuildContext context, List<ShelterInfo> shelters, ColorScheme cs) {
    return ClipRRect(
      borderRadius: AppTokens.borderRadiusMd,
      child: Semantics(
        label: 'Kerala relief shelters map',
        child: RepaintBoundary(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: shelters.first.location,
              initialZoom: 13.5,
            ),
            children: [
              buildOfflineMapTileLayer(context),
              MarkerLayer(
                markers: shelters.map((s) {
                  final (risk, _) = ShelterCard.statusInfo(s.availability);
                  final (color, _, _, _, _) = RiskLevelBadge.resolve(context, risk);
                  return Marker(
                    point: s.location,
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: '${s.name}, ${s.distanceText}',
                      style: IconButton.styleFrom(backgroundColor: color),
                      icon: Icon(Icons.night_shelter_rounded, color: cs.onPrimary, size: 22),
                      onPressed: () => _openDetails(context, s),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
