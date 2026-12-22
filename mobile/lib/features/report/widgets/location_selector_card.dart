import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/offline_map_tile_provider.dart';
import '../../../shared/widgets/resq_card.dart';
import '../../../shared/widgets/state_views.dart';

class LocationSelectorCard extends StatefulWidget {
  final LatLng? currentPosition;
  final String locationName;
  final bool isLoadingLocation;
  final VoidCallback onUpdateLocation;

  const LocationSelectorCard({
    super.key,
    required this.currentPosition,
    required this.locationName,
    required this.isLoadingLocation,
    required this.onUpdateLocation,
  });

  @override
  State<LocationSelectorCard> createState() => _LocationSelectorCardState();
}

class _LocationSelectorCardState extends State<LocationSelectorCard> {
  final MapController _mapController = MapController();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LocationSelectorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextPos = widget.currentPosition;
    if (nextPos != null &&
        !widget.isLoadingLocation &&
        oldWidget.currentPosition != null &&
        nextPos != oldWidget.currentPosition) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapController.move(nextPos, 15.0);
        } catch (_) {
          // Ignore if FlutterMap has not attached its controller yet.
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    final pos = widget.currentPosition;

    return ResqCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(loc.translate('current_location'), style: theme.textTheme.titleSmall),
              ),
              TextButton.icon(
                onPressed: widget.onUpdateLocation,
                icon: const Icon(Icons.my_location_rounded, size: 18),
                label: Text(loc.translate('update')),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          ClipRRect(
            borderRadius: AppTokens.borderRadiusSm,
            child: Container(
              height: 160,
              width: double.infinity,
              color: cs.surfaceContainerHigh,
              child: widget.isLoadingLocation
                  ? const Center(child: SkeletonBox(height: 160))
                  : pos == null
                      ? Center(
                          child: TextButton.icon(
                            onPressed: widget.onUpdateLocation,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(loc.translate('could_not_load_map')),
                          ),
                        )
                      : RepaintBoundary(
                          child: FlutterMap(
                            mapController: _mapController,
                            options: MapOptions(
                              initialCenter: pos,
                              initialZoom: 15.0,
                            ),
                            children: [
                              buildOfflineMapTileLayer(context),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: pos,
                                    width: 40,
                                    height: 40,
                                    child: Icon(Icons.location_on_rounded, color: cs.error, size: 36),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
            ),
          ),
          const SizedBox(height: AppTokens.s12),
          Row(
            children: [
              Icon(Icons.pin_drop_outlined, size: 18, color: cs.primary),
              const SizedBox(width: AppTokens.s8),
              Expanded(child: Text(widget.locationName, style: theme.textTheme.bodyMedium)),
            ],
          ),
        ],
      ),
    );
  }
}
