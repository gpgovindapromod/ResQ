import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/shelter_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
import '../../shared/widgets/offline_map_tile_provider.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_badges.dart';
import '../../shared/widgets/universal_header.dart';
import '../shelters/shelter_details_screen.dart';
import '../shelters/widgets/shelter_card.dart';

class MapScreen extends StatefulWidget {
  final VoidCallback? onReportHere;

  const MapScreen({super.key, this.onReportHere});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const MethodChannel _navChannel = MethodChannel('resq/navigation');

  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  LatLng get _currentLocation => LocationService.instance.currentLatLng;
  bool get _locationPermissionGranted => LocationService.instance.permissionGranted;

  bool _showRiskZones = true;
  bool _showShelters = true;
  bool _showBlockedRoads = true;
  bool _showIncidents = true;
  String _searchQuery = '';
  int _activeStepIndex = 0;
  LatLng? _searchedLocation;
  String? _searchedPlaceLabel;
  bool _searchingRemotePlace = false;

  @override
  void initState() {
    super.initState();
    final supa = SupabaseAuthService.instance;
    if (supa.isConfigured && supa.hasSession) {
      ShelterSyncService.instance.acquireWatch();
      if (!AppStateService.instance.isOffline) {
        ShelterSyncService.instance.refreshShelters();
      }
    }
  }

  @override
  void dispose() {
    ShelterSyncService.instance.releaseWatch();
    _searchController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  double _metersBetween(LatLng a, LatLng b) {
    return const Distance().as(LengthUnit.Meter, a, b);
  }

  String _formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  int _etaMinutes(double meters, String mode) {
    final speedMPerMin = mode == 'Drive' ? 350.0 : 75.0; // ~21 km/h cautious drive vs ~4.5 km/h walk
    return (meters / speedMPerMin).ceil().clamp(1, 180);
  }

  String _formatEta(double meters, String mode) {
    return '${_etaMinutes(meters, mode)} min';
  }

  String _arrivalTimeText(int minutes) {
    final eta = DateTime.now().add(Duration(minutes: minutes));
    final h12 = eta.hour == 0 ? 12 : (eta.hour > 12 ? eta.hour - 12 : eta.hour);
    final mm = eta.minute.toString().padLeft(2, '0');
    final period = eta.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$mm $period';
  }

  ShelterInfo? _nearestOpenShelter(List<ShelterInfo> shelters) {
    final open = shelters
        .where((s) =>
            s.availability == ShelterAvailability.open ||
            s.availability == ShelterAvailability.fillingFast)
        .toList();
    if (open.isEmpty) return shelters.isEmpty ? null : shelters.first;
    open.sort(
      (a, b) => _metersBetween(_currentLocation, a.location)
          .compareTo(_metersBetween(_currentLocation, b.location)),
    );
    return open.first;
  }

  RoadRoute _resolveRoute(ShelterInfo shelter) {
    final preset = MockData.shelterRoutes[shelter.id];
    if (preset != null) {
      if (!LocationService.instance.hasLiveFix) return preset;
      final farFromDefault = _metersBetween(_currentLocation, preset.polyline.first) > 120;
      if (!farFromDefault) return preset;
      return RoadRoute(
        shelterId: shelter.id,
        avoidanceNote: preset.avoidanceNote,
        polyline: [_currentLocation, ...preset.polyline],
        steps: [
          RouteStep(
            instruction: 'Proceed toward Kollam relief corridor',
            roadName: 'Current road link',
            distanceMeters: _metersBetween(_currentLocation, preset.polyline.first).round(),
            icon: Icons.navigation_rounded,
            waypoint: _currentLocation,
          ),
          ...preset.steps,
        ],
      );
    }

    final midLat = (_currentLocation.latitude + shelter.location.latitude) / 2 + 0.0018;
    final midLng = (_currentLocation.longitude + shelter.location.longitude) / 2 + 0.0015;
    final mid = LatLng(midLat, midLng);
    return RoadRoute(
      shelterId: shelter.id,
      avoidanceNote: 'Safe route avoiding closed roads',
      polyline: [_currentLocation, mid, shelter.location],
      steps: [
        RouteStep(
          instruction: 'Head toward elevated corridor',
          roadName: 'Connecting road',
          distanceMeters: _metersBetween(_currentLocation, mid).round(),
          icon: Icons.straight_rounded,
          waypoint: mid,
        ),
        RouteStep(
          instruction: 'Arrive at ${shelter.name}',
          roadName: shelter.address,
          distanceMeters: _metersBetween(mid, shelter.location).round(),
          icon: Icons.flag_rounded,
          waypoint: shelter.location,
        ),
      ],
    );
  }

  double _totalPolylineMeters(List<LatLng> points) {
    if (points.length < 2) return 0;
    double sum = 0;
    for (var i = 0; i < points.length - 1; i++) {
      sum += _metersBetween(points[i], points[i + 1]);
    }
    return sum;
  }

  LatLng _zoneCenter(RiskZonePolygon zone) {
    if (zone.points.isEmpty) return _currentLocation;
    double lat = 0;
    double lng = 0;
    for (final p in zone.points) {
      lat += p.latitude;
      lng += p.longitude;
    }
    return LatLng(lat / zone.points.length, lng / zone.points.length);
  }

  /// Ray-casting point-in-polygon check for risk zone hit detection.
  bool _isPointInPolygon(LatLng point, List<LatLng> polygon) {
    if (polygon.length < 3) return false;
    var inside = false;
    final x = point.longitude;
    final y = point.latitude;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final xi = polygon[i].longitude;
      final yi = polygon[i].latitude;
      final xj = polygon[j].longitude;
      final yj = polygon[j].latitude;
      final intersects = ((yi > y) != (yj > y)) &&
          (x < (xj - xi) * (y - yi) / (yj - yi) + xi);
      if (intersects) inside = !inside;
    }
    return inside;
  }

  bool _matchesCategoryKeyword(String query, List<String> keywords) {
    if (query.length < 3) return false;
    return keywords.any((kw) => kw.startsWith(query));
  }

  List<_MapSearchResult> _buildSearchResults(
    String rawQuery,
    AppStateService state,
    AppLocalizations loc,
  ) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final c = context.resqColors;
    final hasFix = LocationService.instance.hasLiveFix;
    final results = <_MapSearchResult>[];

    final matchesShelterCategory =
        _matchesCategoryKeyword(q, const ['shelter', 'shelters', 'camp', 'camps']);
    for (final shelter in state.shelters) {
      if (shelter.name.toLowerCase().contains(q) ||
          shelter.address.toLowerCase().contains(q) ||
          matchesShelterCategory) {
        final distLabel = hasFix
            ? ' • ${_formatDistance(_metersBetween(_currentLocation, shelter.location))}'
            : '';
        results.add(
          _MapSearchResult(
            icon: Icons.night_shelter_rounded,
            color: c.riskLowText,
            title: shelter.name,
            subtitle: '${loc.tr('Shelter')} • ${shelter.address}$distLabel',
            point: shelter.location,
            onSelect: () {
              if (!_showShelters) setState(() => _showShelters = true);
              _mapController.move(shelter.location, 14.8);
              _openShelterSheet(shelter);
            },
          ),
        );
      }
    }

    final matchesZoneCategory = _matchesCategoryKeyword(
      q,
      const ['risk', 'zone', 'zones', 'flood', 'floods'],
    );
    for (final zone in MockData.riskZones) {
      final levelText = zone.level.name.toLowerCase();
      final matchesLevel = q.length >= 2 && levelText.startsWith(q);
      if (zone.name.toLowerCase().contains(q) ||
          zone.advisory.toLowerCase().contains(q) ||
          matchesLevel ||
          matchesZoneCategory) {
        final center = _zoneCenter(zone);
        final (fg, _, _, _, _) = RiskLevelBadge.resolve(context, zone.level);
        results.add(
          _MapSearchResult(
            icon: Icons.layers_rounded,
            color: fg,
            title: zone.name,
            subtitle: '${loc.tr('Risk Zone')} • ${zone.advisory}',
            point: center,
            onSelect: () {
              if (!_showRiskZones) setState(() => _showRiskZones = true);
              _mapController.move(center, 14.2);
              _openZoneSheet(zone);
            },
          ),
        );
      }
    }

    for (final inc in state.visiblePublicIncidents) {
      if (inc.title.toLowerCase().contains(q) ||
          inc.area.toLowerCase().contains(q) ||
          inc.type.label.toLowerCase().contains(q)) {
        final isRoadBlock = inc.type == IncidentType.roadBlock;
        results.add(
          _MapSearchResult(
            icon: inc.type.icon,
            color: inc.type == IncidentType.rescueNeed ? c.sos : c.riskMediumText,
            title: inc.title,
            subtitle: '${loc.tr(inc.type.label)} • ${inc.area}',
            point: inc.location,
            onSelect: () {
              if (isRoadBlock && !_showBlockedRoads) {
                setState(() => _showBlockedRoads = true);
              } else if (!isRoadBlock && !_showIncidents) {
                setState(() => _showIncidents = true);
              }
              _mapController.move(inc.location, 14.8);
              _openIncidentSheet(inc);
            },
          ),
        );
      }
    }

    return results;
  }

  Future<void> _submitSearch(String raw, List<_MapSearchResult> localMatches) async {
    FocusScope.of(context).unfocus();
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;

    if (localMatches.isNotEmpty) {
      localMatches.first.onSelect();
      return;
    }

    if (const bool.fromEnvironment('FLUTTER_TEST') ||
        AppStateService.instance.isOffline) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).tr('No offline map match found for that search'),
          ),
        ),
      );
      return;
    }

    setState(() => _searchingRemotePlace = true);
    final resolved = await LocationService.searchAddress('$trimmed, Kerala, India');
    if (!mounted) return;
    setState(() => _searchingRemotePlace = false);

    if (resolved != null) {
      setState(() {
        _searchedLocation = resolved;
        _searchedPlaceLabel = trimmed;
      });
      _mapController.move(resolved, 14.5);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).tr('Place not found offline or on map'),
          ),
        ),
      );
    }
  }

  void _startRouteTo(ShelterInfo shelter) {
    setState(() => _activeStepIndex = 0);
    AppStateService.instance.startNavigationTo(shelter);
    final route = _resolveRoute(shelter);
    final focus = route.steps.isNotEmpty ? route.steps.first.waypoint : shelter.location;
    _mapController.move(focus, 15.2);
  }

  void _stepRoute(RoadRoute route, int delta) {
    if (route.steps.isEmpty) return;
    final next = (_activeStepIndex + delta).clamp(0, route.steps.length - 1);
    setState(() => _activeStepIndex = next);
    _mapController.move(route.steps[next].waypoint, 15.6);
  }

  Future<void> _launchGoogleMaps(ShelterInfo shelter, String mode) async {
    try {
      final launched = await _navChannel.invokeMethod<bool>('openGoogleMaps', {
        'lat': shelter.location.latitude,
        'lng': shelter.location.longitude,
        'mode': mode == 'Drive' ? 'd' : 'w',
      });
      if (launched == true || !mounted) return;
    } catch (_) {}

    final travelMode = mode == 'Drive' ? 'driving' : 'walking';
    final webUri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination':
          '${shelter.location.latitude},${shelter.location.longitude}',
      'travelmode': travelMode,
    });
    try {
      if (await launchUrl(webUri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Google Maps target: ${shelter.name} (${shelter.location.latitude.toStringAsFixed(4)}, ${shelter.location.longitude.toStringAsFixed(4)})',
        ),
      ),
    );
  }

  Future<void> _centerMap() async {
    final locSvc = LocationService.instance;
    if (locSvc.hasLiveFix) {
      _mapController.move(_currentLocation, 14.5);
    }
    if (!locSvc.hasLiveFix || !_locationPermissionGranted || !locSvc.serviceEnabled) {
      await locSvc.initOnAppStart(
        promptSettingsIfDisabled: true,
        forcePrompt: true,
      );
      if (mounted && locSvc.hasLiveFix) {
        _mapController.move(_currentLocation, 14.5);
      }
    }
  }

  void _showRouteStepsSheet(ShelterInfo shelter, RoadRoute route, double totalMeters, String mode) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Turn-by-Turn Directions', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppTokens.s4),
              Text(
                '${_formatDistance(totalMeters)} road • ${_formatEta(totalMeters, mode)} ($mode)',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppTokens.s12),
              ResqCard(
                backgroundColor: c.riskLowBg,
                child: Row(
                  children: [
                    Icon(Icons.verified_user_outlined, color: c.riskLowText),
                    const SizedBox(width: AppTokens.s8),
                    Expanded(
                      child: Text(
                        route.avoidanceNote,
                        style: theme.textTheme.labelMedium?.copyWith(color: c.riskLowText),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTokens.s12),
              ...route.steps.asMap().entries.map((entry) {
                final idx = entry.key;
                final step = entry.value;
                final isActive = idx == _activeStepIndex;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.s8),
                  child: ResqCard(
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _activeStepIndex = idx);
                      _mapController.move(step.waypoint, 15.8);
                    },
                    backgroundColor: isActive ? cs.primaryContainer : cs.surfaceContainerLow,
                    child: Row(
                      children: [
                        ResqSquircleIcon(
                          icon: step.icon,
                          size: 38,
                          iconSize: 18,
                          backgroundColor: isActive ? cs.primary : cs.surfaceContainerHigh,
                          foregroundColor: isActive ? cs.onPrimary : cs.primary,
                        ),
                        const SizedBox(width: AppTokens.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(step.instruction, style: theme.textTheme.titleSmall),
                              Text('${step.roadName} • ${step.distanceMeters} m', style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: AppTokens.s8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _launchGoogleMaps(shelter, mode);
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open in Google Maps'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLayerSheet() {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, AppTokens.s24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Map Layers', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppTokens.s8),
                SwitchListTile(
                  secondary: const Icon(Icons.layers_rounded),
                  title: const Text('Flood Risk Zones'),
                  value: _showRiskZones,
                  onChanged: (v) {
                    setState(() => _showRiskZones = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.night_shelter_rounded),
                  title: const Text('Relief Shelters'),
                  value: _showShelters,
                  onChanged: (v) {
                    setState(() => _showShelters = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.block_rounded),
                  title: const Text('Blocked Roads'),
                  value: _showBlockedRoads,
                  onChanged: (v) {
                    setState(() => _showBlockedRoads = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.report_problem_rounded),
                  title: const Text('Active Incidents'),
                  value: _showIncidents,
                  onChanged: (v) {
                    setState(() => _showIncidents = v);
                    setSheetState(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openIncidentSheet(IncidentItem inc) {
    final theme = Theme.of(context);
    final dist = _formatDistance(_metersBetween(_currentLocation, inc.location));
    final nearest = _nearestOpenShelter(AppStateService.instance.shelters);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppTokens.s8,
                runSpacing: AppTokens.s8,
                children: [
                  RiskLevelBadge(
                    level: inc.type == IncidentType.rescueNeed ? RiskLevel.high : RiskLevel.medium,
                    labelOverride: inc.type.label.toUpperCase(),
                    compact: true,
                  ),
                  VerifiedBadge(status: inc.verification),
                  if (inc.savedOffline) const OfflineSavedBadge(),
                ],
              ),
              const SizedBox(height: AppTokens.s12),
              Text(inc.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: AppTokens.s4),
              Text('${inc.area} • $dist away • ${inc.timestamp}', style: theme.textTheme.bodySmall),
              const SizedBox(height: AppTokens.s8),
              Text(inc.description, style: theme.textTheme.bodyMedium),
              const SizedBox(height: AppTokens.s16),
              Wrap(
                spacing: AppTokens.s8,
                runSpacing: AppTokens.s8,
                children: [
                  if (nearest != null)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _startRouteTo(nearest);
                      },
                      icon: const Icon(Icons.directions_rounded, size: 18),
                      label: const Text('Navigate to Safe Shelter'),
                    ),
                  if (widget.onReportHere != null)
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        widget.onReportHere!();
                      },
                      icon: const Icon(Icons.add_alert_rounded, size: 18),
                      label: const Text('Report Update Nearby'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openShelterSheet(ShelterInfo shelter) {
    final theme = Theme.of(context);
    final (risk, label) = ShelterCard.statusInfo(shelter.availability);
    final (color, _, _, _, _) = RiskLevelBadge.resolve(context, risk);
    final route = _resolveRoute(shelter);
    final roadMeters = _totalPolylineMeters(route.polyline);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppTokens.s8,
                runSpacing: AppTokens.s8,
                children: [
                  RiskLevelBadge(level: risk, labelOverride: label, compact: true),
                  VerifiedBadge(status: shelter.verification),
                ],
              ),
              const SizedBox(height: AppTokens.s12),
              Text(shelter.name, style: theme.textTheme.titleLarge),
              Text(
                '${shelter.address} • ${_formatDistance(roadMeters)} by road',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppTokens.s12),
              CapacityBar(
                ratio: shelter.ratio,
                color: color,
                leftLabel: 'Occupancy',
                rightLabel: '${shelter.currentOccupancy} / ${shelter.maxCapacity}',
              ),
              const SizedBox(height: AppTokens.s16),
              Wrap(
                spacing: AppTokens.s8,
                runSpacing: AppTokens.s8,
                children: [
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _startRouteTo(shelter);
                    },
                    icon: const Icon(Icons.navigation_rounded, size: 18),
                    label: const Text('Start Navigation'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _launchGoogleMaps(shelter, AppStateService.instance.navTravelMode);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Google Maps'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ShelterDetailsScreen(
                            shelter: shelter,
                            onOpenMap: () => _startRouteTo(shelter),
                          ),
                        ),
                      );
                    },
                    child: const Text('Details'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openZoneSheet(RiskZonePolygon zone) {
    final theme = Theme.of(context);
    final nearest = _nearestOpenShelter(AppStateService.instance.shelters);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppTokens.s16, 0, AppTokens.s16, AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RiskLevelBadge(level: zone.level),
              const SizedBox(height: AppTokens.s12),
              Text(zone.name, style: theme.textTheme.titleLarge),
              const SizedBox(height: AppTokens.s8),
              Text(zone.advisory, style: theme.textTheme.bodyMedium),
              const SizedBox(height: AppTokens.s8),
              Text(
                'AI-assisted classification, not an exact prediction',
                style: theme.textTheme.bodySmall,
              ),
              if (nearest != null) ...[
                const SizedBox(height: AppTokens.s16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _startRouteTo(nearest);
                    },
                    icon: const Icon(Icons.directions_rounded, size: 18),
                    label: Text('Navigate to ${nearest.name}'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;
    final location = LocationService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([state, location]),
      builder: (context, _) {
        final q = _searchQuery.trim().toLowerCase();
        final visibleShelters = state.shelters
            .where((s) => q.isEmpty || s.name.toLowerCase().contains(q) || s.address.toLowerCase().contains(q))
            .toList();
        final visibleIncidents = state.visiblePublicIncidents
            .where(
              (i) =>
                  q.isEmpty ||
                  i.title.toLowerCase().contains(q) ||
                  i.area.toLowerCase().contains(q) ||
                  i.type.label.toLowerCase().contains(q),
            )
            .toList();
        final searchResults = _buildSearchResults(_searchQuery, state, loc);

        final activeShelter = state.activeNavShelter;
        final nearestShelter =
            location.hasLiveFix ? _nearestOpenShelter(state.shelters) : null;
        final activeRoute = activeShelter != null ? _resolveRoute(activeShelter) : null;
        final routePoints = activeRoute?.polyline ?? const <LatLng>[];
        final activeRoadMeters = activeRoute != null ? _totalPolylineMeters(routePoints) : 0.0;

        final safeStepIndex = activeRoute != null && activeRoute.steps.isNotEmpty
            ? _activeStepIndex.clamp(0, activeRoute.steps.length - 1)
            : 0;
        final currentStep = activeRoute != null && activeRoute.steps.isNotEmpty
            ? activeRoute.steps[safeStepIndex]
            : null;
        final nextStep = activeRoute != null && safeStepIndex + 1 < activeRoute.steps.length
            ? activeRoute.steps[safeStepIndex + 1]
            : null;

        final etaMins = _etaMinutes(activeRoadMeters, state.navTravelMode);

        return Scaffold(
          appBar: UniversalHeader(title: loc.translate('map'), showBackButton: false),
          body: MockStateSwitcher(
            viewState: state.viewState,
            onResetState: () => state.setViewState(MockViewState.normal),
            emptyTitle: 'Map layer data empty',
            emptyMessage: 'No zones or markers available for this preview.',
            emptyIcon: Icons.map_outlined,
            child: Stack(
              children: [
                Semantics(
                  label: 'Interactive Kerala flood risk and response map',
                  child: RepaintBoundary(
                    child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _currentLocation,
                      initialZoom: 13.8,
                      onTap: (_, point) {
                        if (!_showRiskZones) return;
                        for (final z in MockData.riskZones) {
                          if (_isPointInPolygon(point, z.points)) {
                            _openZoneSheet(z);
                            return;
                          }
                        }
                      },
                    ),
                    children: [
                      buildOfflineMapTileLayer(context),
                      if (_showRiskZones)
                        PolygonLayer(
                          polygons: MockData.riskZones.map((zone) {
                            final (fg, _, _, _, _) = RiskLevelBadge.resolve(context, zone.level);
                            return Polygon(
                              points: zone.points,
                              color: fg.withValues(alpha: 0.25),
                              borderColor: fg,
                              borderStrokeWidth: 2,
                            );
                          }).toList(),
                        ),
                      if (routePoints.isNotEmpty)
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: routePoints,
                              strokeWidth: 9,
                              color: cs.onPrimaryContainer,
                            ),
                            Polyline(
                              points: routePoints,
                              strokeWidth: 5,
                              color: cs.primary,
                            ),
                          ],
                        ),
                      if (activeRoute != null)
                        CircleLayer(
                          circles: activeRoute.steps.map((step) {
                            final active = currentStep == step;
                            return CircleMarker(
                              point: step.waypoint,
                              radius: active ? 7 : 4,
                              color: active ? cs.onPrimary : cs.surface,
                              borderColor: cs.primary,
                              borderStrokeWidth: 2.5,
                            );
                          }).toList(),
                        ),
                      MarkerLayer(
                        markers: [
                          if (_showShelters)
                            ...visibleShelters.map((s) {
                              final (risk, _) = ShelterCard.statusInfo(s.availability);
                              final (fg, _, _, _, _) = RiskLevelBadge.resolve(context, risk);
                              final isTarget = activeShelter?.id == s.id;
                              return Marker(
                                point: s.location,
                                width: 48,
                                height: 48,
                                child: IconButton(
                                  tooltip: 'Shelter ${s.name}',
                                  style: IconButton.styleFrom(
                                    backgroundColor: isTarget ? cs.primary : fg,
                                  ),
                                  icon: Icon(
                                    isTarget ? Icons.flag_rounded : Icons.night_shelter_rounded,
                                    color: cs.onPrimary,
                                    size: 20,
                                  ),
                                  onPressed: () => _openShelterSheet(s),
                                ),
                              );
                            }),
                          ...visibleIncidents.where((inc) {
                            if (inc.type == IncidentType.roadBlock) return _showBlockedRoads;
                            return _showIncidents;
                          }).map((inc) {
                            final bg = inc.type == IncidentType.rescueNeed ? c.sos : c.riskMedium;
                            return Marker(
                              point: inc.location,
                              width: 48,
                              height: 48,
                              child: IconButton(
                                tooltip: '${inc.type.label}: ${inc.title}',
                                style: IconButton.styleFrom(backgroundColor: bg),
                                icon: Icon(inc.type.icon, color: c.onSos, size: 20),
                                onPressed: () => _openIncidentSheet(inc),
                              ),
                            );
                          }),
                          if (_searchedLocation != null)
                            Marker(
                              point: _searchedLocation!,
                              width: 48,
                              height: 48,
                              child: Semantics(
                                label: _searchedPlaceLabel ?? 'Searched location',
                                child: Icon(
                                  Icons.place_rounded,
                                  color: cs.secondary,
                                  size: 34,
                                ),
                              ),
                            ),
                          if (location.hasLiveFix || activeShelter != null)
                            Marker(
                              point: currentStep?.waypoint ?? _currentLocation,
                              width: 48,
                              height: 48,
                              child: Semantics(
                                label: activeShelter != null
                                    ? 'Active navigation position'
                                    : 'Your current location',
                                child: Icon(
                                  activeShelter != null
                                      ? Icons.navigation_rounded
                                      : Icons.my_location_rounded,
                                  color: cs.primary,
                                  size: 30,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    ),
                  ),
                ),
                // Top area: Google-Maps-style live Turn-by-Turn banner when navigating, else Search + Results / Layer Chips
                Positioned(
                  top: AppTokens.s12,
                  left: AppTokens.s16,
                  right: AppTokens.s16,
                  child: ResponsiveContent(
                    child: activeRoute != null && currentStep != null
                        ? ResqCard(
                            backgroundColor: cs.primary,
                            padding: const EdgeInsets.all(AppTokens.s12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    ResqSquircleIcon(
                                      icon: currentStep.icon,
                                      size: 44,
                                      iconSize: 24,
                                    ),
                                    const SizedBox(width: AppTokens.s12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${currentStep.distanceMeters} m • ${currentStep.roadName}',
                                            style: theme.textTheme.labelMedium?.copyWith(color: cs.onPrimary),
                                          ),
                                          Text(
                                            currentStep.instruction,
                                            style: theme.textTheme.titleMedium?.copyWith(color: cs.onPrimary),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppTokens.s8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        nextStep != null
                                            ? 'Then: ${nextStep.instruction}'
                                            : activeRoute.avoidanceNote,
                                        style: theme.textTheme.bodySmall?.copyWith(color: cs.onPrimary),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Previous turn',
                                      color: cs.onPrimary,
                                      icon: const Icon(Icons.chevron_left_rounded),
                                      onPressed: safeStepIndex > 0
                                          ? () => _stepRoute(activeRoute, -1)
                                          : null,
                                    ),
                                    IconButton(
                                      tooltip: 'Next turn',
                                      color: cs.onPrimary,
                                      icon: const Icon(Icons.chevron_right_rounded),
                                      onPressed: safeStepIndex < activeRoute.steps.length - 1
                                          ? () => _stepRoute(activeRoute, 1)
                                          : null,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ResqSearchField(
                                controller: _searchController,
                                hintText: loc.tr('Search shelters, zones, or roads...'),
                                onChanged: (v) => setState(() => _searchQuery = v),
                                onSubmitted: (v) => _submitSearch(v, searchResults),
                                onClear: () => setState(() {
                                  _searchQuery = '';
                                  _searchedLocation = null;
                                  _searchedPlaceLabel = null;
                                }),
                              ),
                              if (_searchingRemotePlace) ...[
                                const SizedBox(height: AppTokens.s4),
                                const LinearProgressIndicator(),
                              ],
                              const SizedBox(height: AppTokens.s8),
                              if (q.isNotEmpty)
                                ResqCard(
                                  padding: const EdgeInsets.symmetric(vertical: AppTokens.s4),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxHeight: 220),
                                    child: searchResults.isEmpty
                                        ? ListTile(
                                            dense: true,
                                            leading: const Icon(Icons.travel_explore_rounded),
                                            title: Text(
                                              loc.tr('No local shelters, zones, or incidents match'),
                                            ),
                                            subtitle: Text(
                                              loc.tr('Tap to search Kollam place name on map'),
                                            ),
                                            onTap: () => _submitSearch(
                                              _searchController.text,
                                              searchResults,
                                            ),
                                          )
                                        : ListView.separated(
                                            shrinkWrap: true,
                                            itemCount: searchResults.length,
                                            separatorBuilder: (_, index) =>
                                                const Divider(height: 1),
                                            itemBuilder: (_, index) {
                                              final item = searchResults[index];
                                              return ListTile(
                                                dense: true,
                                                leading: Icon(item.icon, color: item.color),
                                                title: Text(
                                                  item.title,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                subtitle: Text(
                                                  item.subtitle,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                trailing: const Icon(
                                                  Icons.arrow_forward_ios_rounded,
                                                  size: 14,
                                                ),
                                                onTap: () {
                                                  FocusScope.of(context).unfocus();
                                                  _searchController.clear();
                                                  setState(() => _searchQuery = '');
                                                  item.onSelect();
                                                },
                                              );
                                            },
                                          ),
                                  ),
                                )
                              else
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      FilterChip(
                                        visualDensity: VisualDensity.compact,
                                        avatar: const Icon(Icons.layers_rounded, size: 16),
                                        label: Text(loc.tr('Risk Zones')),
                                        selected: _showRiskZones,
                                        onSelected: (v) => setState(() => _showRiskZones = v),
                                      ),
                                      const SizedBox(width: AppTokens.s8),
                                      FilterChip(
                                        visualDensity: VisualDensity.compact,
                                        avatar: const Icon(Icons.night_shelter_rounded, size: 16),
                                        label: Text(loc.translate('shelters')),
                                        selected: _showShelters,
                                        onSelected: (v) => setState(() => _showShelters = v),
                                      ),
                                      const SizedBox(width: AppTokens.s8),
                                      FilterChip(
                                        visualDensity: VisualDensity.compact,
                                        avatar: const Icon(Icons.block_rounded, size: 16),
                                        label: Text(loc.tr('Roads')),
                                        selected: _showBlockedRoads,
                                        onSelected: (v) => setState(() => _showBlockedRoads = v),
                                      ),
                                      const SizedBox(width: AppTokens.s8),
                                      FilterChip(
                                        visualDensity: VisualDensity.compact,
                                        avatar: const Icon(Icons.report_problem_rounded, size: 16),
                                        label: Text(loc.tr('Incidents')),
                                        selected: _showIncidents,
                                        onSelected: (v) => setState(() => _showIncidents = v),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
                // Bottom area: stack right-aligned map controls directly above bottom card so they never overlap
                Positioned(
                  left: AppTokens.s16,
                  right: AppTokens.s16,
                  bottom: AppTokens.s12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'Center on my location',
                              icon: const Icon(Icons.my_location_rounded),
                              onPressed: _centerMap,
                            ),
                            const SizedBox(height: AppTokens.s8),
                            IconButton.filledTonal(
                              tooltip: 'Toggle map layers',
                              icon: const Icon(Icons.tune_rounded),
                              onPressed: _showLayerSheet,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTokens.s8),
                      ResponsiveContent(
                        child: activeShelter != null && activeRoute != null
                            ? ResqCard(
                                padding: const EdgeInsets.all(AppTokens.s12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${_formatEta(activeRoadMeters, state.navTravelMode)} (${_formatDistance(activeRoadMeters)} road)',
                                                style: theme.textTheme.titleMedium?.copyWith(color: cs.primary),
                                              ),
                                              Text(
                                                'Arrives ${_arrivalTimeText(etaMins)} • ${activeShelter.name}',
                                                style: theme.textTheme.bodySmall,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'End navigation',
                                          icon: const Icon(Icons.close_rounded),
                                          onPressed: state.stopNavigation,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppTokens.s8),
                                    Wrap(
                                      spacing: AppTokens.s8,
                                      runSpacing: AppTokens.s8,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        SegmentedButton<String>(
                                          segments: [
                                            ButtonSegment(
                                              value: 'Walk',
                                              label: Text(loc.tr('Walk')),
                                              icon: const Icon(Icons.directions_walk_rounded, size: 16),
                                            ),
                                            ButtonSegment(
                                              value: 'Drive',
                                              label: Text(loc.tr('Drive')),
                                              icon: const Icon(Icons.directions_car_outlined, size: 16),
                                            ),
                                          ],
                                          selected: {state.navTravelMode},
                                          onSelectionChanged: (v) => state.setNavTravelMode(v.first),
                                        ),
                                        FilledButton.tonalIcon(
                                          onPressed: () => _showRouteStepsSheet(
                                            activeShelter,
                                            activeRoute,
                                            activeRoadMeters,
                                            state.navTravelMode,
                                          ),
                                          icon: const Icon(Icons.list_alt_rounded, size: 18),
                                          label: Text(loc.tr('Steps')),
                                        ),
                                        FilledButton.icon(
                                          onPressed: () => _launchGoogleMaps(activeShelter, state.navTravelMode),
                                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                                          label: Text(loc.tr('Google Maps')),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              )
                            : location.hasLiveFix && nearestShelter != null
                                ? ResqCard(
                                    padding: const EdgeInsets.all(AppTokens.s12),
                                    child: Wrap(
                                      spacing: AppTokens.s8,
                                      runSpacing: AppTokens.s8,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      alignment: WrapAlignment.spaceBetween,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              loc.tr('Nearest open camp'),
                                              style: theme.textTheme.labelSmall,
                                            ),
                                            Text(
                                              '${nearestShelter.name} (${_formatDistance(_totalPolylineMeters(_resolveRoute(nearestShelter).polyline))} road)',
                                              style: theme.textTheme.titleSmall,
                                            ),
                                          ],
                                        ),
                                        FilledButton.icon(
                                          onPressed: () => _startRouteTo(nearestShelter),
                                          icon: const Icon(Icons.directions_rounded, size: 18),
                                          label: Text(loc.tr('Navigate')),
                                        ),
                                      ],
                                    ),
                                  )
                                : ResqCard(
                                    padding: const EdgeInsets.all(AppTokens.s12),
                                    child: Wrap(
                                      spacing: AppTokens.s12,
                                      runSpacing: AppTokens.s8,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      alignment: WrapAlignment.spaceBetween,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              loc.tr('GPS location off'),
                                              style: theme.textTheme.labelSmall,
                                            ),
                                            Text(
                                              loc.tr('Enable GPS for camp distance or tap any pin'),
                                              style: theme.textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                        FilledButton.tonalIcon(
                                          onPressed: _centerMap,
                                          icon: const Icon(Icons.my_location_rounded, size: 18),
                                          label: Text(loc.tr('Enable GPS')),
                                        ),
                                      ],
                                    ),
                                  ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MapSearchResult {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final LatLng point;
  final VoidCallback onSelect;

  const _MapSearchResult({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.point,
    required this.onSelect,
  });
}
