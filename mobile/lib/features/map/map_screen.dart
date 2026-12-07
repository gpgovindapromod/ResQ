import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/data/mock_data.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/resq_card.dart';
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

  LatLng get _currentLocation => LocationService.instance.currentLatLng;
  bool get _locationPermissionGranted => LocationService.instance.permissionGranted;

  bool _showRiskZones = true;
  bool _showShelters = true;
  bool _showBlockedRoads = true;
  bool _showIncidents = true;
  String _searchQuery = '';
  int _activeStepIndex = 0;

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
    final open = shelters.where((s) => s.availability != ShelterAvailability.full).toList();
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
    _mapController.move(_currentLocation, 14.5);
    if (!_locationPermissionGranted) {
      await LocationService.instance.initOnAppStart(
        promptSettingsIfDisabled: true,
        forcePrompt: true,
      );
      if (mounted) {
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
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: isActive ? cs.primary : cs.surfaceContainerHigh,
                          child: Icon(
                            step.icon,
                            size: 18,
                            color: isActive ? cs.onPrimary : cs.primary,
                          ),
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
        final visibleIncidents = state.incidents
            .where((i) => q.isEmpty || i.title.toLowerCase().contains(q) || i.area.toLowerCase().contains(q))
            .toList();

        final activeShelter = state.activeNavShelter;
        final nearestShelter = _nearestOpenShelter(state.shelters);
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
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _currentLocation,
                      initialZoom: 13.8,
                      onTap: (_, point) {
                        for (final z in MockData.riskZones) {
                          if (_showRiskZones && z.points.isNotEmpty) {
                            final dist = _metersBetween(point, z.points.first);
                            if (dist < 650) {
                              _openZoneSheet(z);
                              return;
                            }
                          }
                        }
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.resq',
                      ),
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
                // Top area: Google-Maps-style live Turn-by-Turn banner when navigating, else Search + Layer Chips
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
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor: cs.primaryContainer,
                                      child: Icon(
                                        currentStep.icon,
                                        color: cs.onPrimaryContainer,
                                        size: 26,
                                      ),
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
                                hintText: loc.translate('search_areas'),
                                onChanged: (v) {
                                  setState(() => _searchQuery = v);
                                  if (v.trim().isNotEmpty && visibleShelters.isNotEmpty) {
                                    _mapController.move(visibleShelters.first.location, 14.0);
                                  }
                                },
                              ),
                              const SizedBox(height: AppTokens.s8),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    FilterChip(
                                      avatar: const Icon(Icons.layers_rounded, size: 16),
                                      label: const Text('Risk Zones'),
                                      selected: _showRiskZones,
                                      onSelected: (v) => setState(() => _showRiskZones = v),
                                    ),
                                    const SizedBox(width: AppTokens.s8),
                                    FilterChip(
                                      avatar: const Icon(Icons.night_shelter_rounded, size: 16),
                                      label: Text(loc.translate('shelters')),
                                      selected: _showShelters,
                                      onSelected: (v) => setState(() => _showShelters = v),
                                    ),
                                    const SizedBox(width: AppTokens.s8),
                                    FilterChip(
                                      avatar: const Icon(Icons.block_rounded, size: 16),
                                      label: const Text('Blocked Roads'),
                                      selected: _showBlockedRoads,
                                      onSelected: (v) => setState(() => _showBlockedRoads = v),
                                    ),
                                    const SizedBox(width: AppTokens.s8),
                                    FilterChip(
                                      avatar: const Icon(Icons.report_problem_rounded, size: 16),
                                      label: const Text('Incidents'),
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
                Positioned(
                  right: AppTokens.s16,
                  bottom: activeShelter != null ? 210 : 148,
                  child: Column(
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
                Positioned(
                  left: AppTokens.s16,
                  right: AppTokens.s16,
                  bottom: AppTokens.s16,
                  child: ResponsiveContent(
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
                                      segments: const [
                                        ButtonSegment(
                                          value: 'Walk',
                                          label: Text('Walk'),
                                          icon: Icon(Icons.directions_walk_rounded, size: 16),
                                        ),
                                        ButtonSegment(
                                          value: 'Drive',
                                          label: Text('Drive'),
                                          icon: Icon(Icons.directions_car_outlined, size: 16),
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
                                      label: const Text('Steps'),
                                    ),
                                    FilledButton.icon(
                                      onPressed: () => _launchGoogleMaps(activeShelter, state.navTravelMode),
                                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                                      label: const Text('Google Maps'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          )
                        : ResqCard(
                            padding: const EdgeInsets.all(AppTokens.s12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (nearestShelter != null)
                                  Wrap(
                                    spacing: AppTokens.s8,
                                    runSpacing: AppTokens.s8,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    alignment: WrapAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text('Nearest open camp', style: theme.textTheme.labelSmall),
                                          Text(
                                            '${nearestShelter.name} (${_formatDistance(_totalPolylineMeters(_resolveRoute(nearestShelter).polyline))} road)',
                                            style: theme.textTheme.titleSmall,
                                          ),
                                        ],
                                      ),
                                      FilledButton.icon(
                                        onPressed: () => _startRouteTo(nearestShelter),
                                        icon: const Icon(Icons.directions_rounded, size: 18),
                                        label: const Text('Navigate'),
                                      ),
                                    ],
                                  ),
                                const SizedBox(height: AppTokens.s8),
                                Wrap(
                                  spacing: AppTokens.s12,
                                  runSpacing: AppTokens.s4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _LegendChip(
                                      icon: Icons.warning_amber_rounded,
                                      color: c.riskMediumText,
                                      label: 'Risk',
                                    ),
                                    _LegendChip(
                                      icon: Icons.night_shelter_rounded,
                                      color: c.riskLowText,
                                      label: 'Shelters',
                                    ),
                                    _LegendChip(
                                      icon: Icons.block_rounded,
                                      color: c.riskHighText,
                                      label: 'Blocked',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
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

class _LegendChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _LegendChip({required this.icon, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: AppTokens.s4),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
      ],
    );
  }
}
