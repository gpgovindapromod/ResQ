import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/app_models.dart';
import '../../core/services/app_state_service.dart';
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
  String _query = '';
  String _filter = 'Nearest';
  bool _showMapView = false;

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

  List<ShelterInfo> _applyFilters(List<ShelterInfo> all) {
    final q = _query.trim().toLowerCase();
    final filtered = all.where((s) {
      final matchesQuery = q.isEmpty ||
          s.name.toLowerCase().contains(q) ||
          s.address.toLowerCase().contains(q) ||
          s.amenities.any((a) => a.toLowerCase().contains(q));
      if (!matchesQuery) return false;
      return switch (_filter) {
        'Available' => s.availability != ShelterAvailability.full,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    final state = AppStateService.instance;
    final isWide = MediaQuery.sizeOf(context).width >= AppTokens.tabletBreakpoint;

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final shelters = _applyFilters(state.shelters);

        return Scaffold(
          appBar: UniversalHeader(title: loc.translate('shelter_locator'), showBackButton: true),
          body: SafeArea(
            child: MockStateSwitcher(
              viewState: state.viewState,
              onResetState: () => state.setViewState(MockViewState.normal),
              emptyTitle: 'No shelters loaded',
              emptyMessage: 'Refresh or restore mock relief camp directory.',
              emptyIcon: Icons.night_shelter_outlined,
              child: Column(
                children: [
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
                            hintText: loc.translate('search_shelters'),
                            onChanged: (v) => setState(() => _query = v),
                          ),
                          const SizedBox(height: AppTokens.s12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilterChip(
                                  label: Text(loc.translate('nearest')),
                                  selected: _filter == 'Nearest',
                                  onSelected: (_) => setState(() => _filter = 'Nearest'),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  label: Text(loc.translate('available')),
                                  selected: _filter == 'Available',
                                  onSelected: (_) => setState(() => _filter = 'Available'),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.medical_services_outlined, size: 16),
                                  label: Text(loc.translate('medical')),
                                  selected: _filter == 'Medical',
                                  onSelected: (_) => setState(() => _filter = 'Medical'),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                FilterChip(
                                  avatar: const Icon(Icons.pets_outlined, size: 16),
                                  label: Text(loc.translate('pets')),
                                  selected: _filter == 'Pets',
                                  onSelected: (_) => setState(() => _filter = 'Pets'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: shelters.isEmpty
                        ? EmptyStateView(
                            icon: Icons.night_shelter_outlined,
                            title: 'No matching relief camps',
                            message: 'Try clearing filters or searching another area in Kollam.',
                            actionLabel: 'Reset Filters',
                            onAction: () => setState(() {
                              _query = '';
                              _filter = 'Nearest';
                            }),
                          )
                        : isWide
                            ? Row(
                                children: [
                                  Expanded(flex: 5, child: _buildList(context, shelters)),
                                  Expanded(flex: 5, child: Padding(padding: const EdgeInsets.all(AppTokens.s16), child: _buildMap(context, shelters, cs))),
                                ],
                              )
                            : (_showMapView
                                ? Padding(
                                    padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s16, 96),
                                    child: _buildMap(context, shelters, cs),
                                  )
                                : ResponsiveContent(child: _buildList(context, shelters))),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(BuildContext context, List<ShelterInfo> shelters) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s16, 96),
      itemCount: shelters.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s12),
      itemBuilder: (context, index) {
        final s = shelters[index];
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
