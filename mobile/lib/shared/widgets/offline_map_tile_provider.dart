import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// Offline-first tile provider rendering real Web Mercator Kollam coastline, Ashtamudi backwaters,
/// Kallada river channels, and Kollam arterial roads continuously across tile boundaries.
class OfflineBackwaterTileProvider extends TileProvider {
  final Color landColor;
  final Color waterColor;
  final Color gridColor;
  final Color roadColor;
  final Color primaryRoadColor;

  OfflineBackwaterTileProvider({
    required this.landColor,
    required this.waterColor,
    required this.gridColor,
    required this.roadColor,
    required this.primaryRoadColor,
  });

  @override
  ImageProvider<Object> getImage(TileCoordinates coordinates, TileLayer options) {
    return _OfflineTileImageProvider(
      x: coordinates.x,
      y: coordinates.y,
      z: coordinates.z,
      landColor: landColor,
      waterColor: waterColor,
      gridColor: gridColor,
      roadColor: roadColor,
      primaryRoadColor: primaryRoadColor,
    );
  }
}

/// Shared offline [TileLayer] matching the active light or dark Kerala Backwaters theme.
TileLayer buildOfflineMapTileLayer(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  return TileLayer(
    tileDisplay: const TileDisplay.instantaneous(),
    tileProvider: OfflineBackwaterTileProvider(
      landColor: theme.scaffoldBackgroundColor,
      waterColor: cs.primaryContainer.withValues(alpha: 0.78),
      gridColor: cs.outlineVariant.withValues(alpha: 0.4),
      roadColor: cs.outline.withValues(alpha: 0.55),
      primaryRoadColor: cs.primary.withValues(alpha: 0.28),
    ),
  );
}

@immutable
class _OfflineTileImageProvider extends ImageProvider<_OfflineTileImageProvider> {
  final int x;
  final int y;
  final int z;
  final Color landColor;
  final Color waterColor;
  final Color gridColor;
  final Color roadColor;
  final Color primaryRoadColor;

  const _OfflineTileImageProvider({
    required this.x,
    required this.y,
    required this.z,
    required this.landColor,
    required this.waterColor,
    required this.gridColor,
    required this.roadColor,
    required this.primaryRoadColor,
  });

  // Real geographic polygons (Web Mercator lat/lng) for Kollam coastline & Ashtamudi Lake
  static const List<LatLng> _arabianSeaPolygon = [
    LatLng(8.98, 76.45),
    LatLng(8.98, 76.555),
    LatLng(8.93, 76.563),
    LatLng(8.898, 76.571),
    LatLng(8.882, 76.574), // Kollam Beach / Tangasseri coast
    LatLng(8.855, 76.588),
    LatLng(8.80, 76.610),
    LatLng(8.80, 76.45),
  ];

  static const List<LatLng> _ashtamudiBasinPolygon = [
    LatLng(8.952, 76.575),
    LatLng(8.958, 76.605),
    LatLng(8.942, 76.632),
    LatLng(8.918, 76.640),
    LatLng(8.904, 76.618),
    LatLng(8.898, 76.601), // Thevally backwater bend
    LatLng(8.906, 76.588),
    LatLng(8.928, 76.572),
  ];

  // Kollam arterial road network polylines (lat/lng continuous across zoom/pan tiles)
  static const List<List<LatLng>> _kollamRoads = [
    // NH-66 / Kollam North-South Highway Corridor
    [
      LatLng(8.96, 76.584),
      LatLng(8.925, 76.591),
      LatLng(8.900, 76.595),
      LatLng(8.888, 76.596), // Chinnakada Jn
      LatLng(8.874, 76.612),
      LatLng(8.852, 76.636),
    ],
    // Chinnakada - Thevally - High School Jn - Munroe link
    [
      LatLng(8.888, 76.596),
      LatLng(8.894, 76.598),
      LatLng(8.897, 76.602), // Thevally
      LatLng(8.905, 76.607),
      LatLng(8.922, 76.622),
    ],
    // Chinnakada - Residency Road - Kadappakada - Kottarakkara Road
    [
      LatLng(8.888, 76.596),
      LatLng(8.891, 76.608),
      LatLng(8.896, 76.625), // Kadappakada
      LatLng(8.904, 76.648),
      LatLng(8.935, 76.705),
    ],
    // Asramam & Lakefront Link
    [
      LatLng(8.897, 76.602),
      LatLng(8.891, 76.612),
      LatLng(8.883, 76.618),
      LatLng(8.874, 76.612),
    ],
  ];

  static const List<LatLng> _kalladaRiver = [
    LatLng(8.955, 76.650),
    LatLng(8.935, 76.635),
    LatLng(8.918, 76.624),
    LatLng(8.904, 76.614),
    LatLng(8.898, 76.601),
  ];

  static Offset _projectToTile(LatLng coord, int tileX, int tileY, int zoom, double tileSize) {
    final n = math.pow(2.0, zoom).toDouble();
    final globalX = (coord.longitude + 180.0) / 360.0 * n;
    final latRad = coord.latitude * math.pi / 180.0;
    final globalY = (1.0 - math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) / 2.0 * n;
    return Offset((globalX - tileX) * tileSize, (globalY - tileY) * tileSize);
  }

  @override
  Future<_OfflineTileImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_OfflineTileImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _OfflineTileImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(_renderTile(key));
  }

  Future<ImageInfo> _renderTile(_OfflineTileImageProvider key) async {
    const double tileSize = 256;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 1. Base land canvas
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, tileSize, tileSize),
      Paint()..color = key.landColor,
    );

    // 2. Real Slippy-Map geographic water bodies (Arabian Sea + Ashtamudi Lake)
    final waterPaint = Paint()
      ..color = key.waterColor
      ..style = PaintingStyle.fill;

    for (final poly in const [_arabianSeaPolygon, _ashtamudiBasinPolygon]) {
      final path = Path();
      for (var i = 0; i < poly.length; i++) {
        final pt = _projectToTile(poly[i], key.x, key.y, key.z, tileSize);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, waterPaint);
    }

    // 3. Kallada river channel
    final riverPath = Path();
    for (var i = 0; i < _kalladaRiver.length; i++) {
      final pt = _projectToTile(_kalladaRiver[i], key.x, key.y, key.z, tileSize);
      if (i == 0) {
        riverPath.moveTo(pt.dx, pt.dy);
      } else {
        riverPath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      riverPath,
      Paint()
        ..color = key.waterColor
        ..strokeWidth = (key.z >= 13 ? 10.0 : 5.0)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    // 4. Crisp background urban block grid
    final gridPaint = Paint()
      ..color = key.gridColor
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    for (var offset = 64.0; offset < tileSize; offset += 64.0) {
      canvas.drawLine(Offset(offset, 0), Offset(offset, tileSize), gridPaint);
      canvas.drawLine(Offset(0, offset), Offset(tileSize, offset), gridPaint);
    }

    // 5. Real projected Kollam arterial roads (NH-66, Thevally, Kadappakada, Asramam)
    final casingPaint = Paint()
      ..color = key.primaryRoadColor
      ..strokeWidth = (key.z >= 14 ? 7.0 : 4.5)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final corePaint = Paint()
      ..color = key.roadColor
      ..strokeWidth = (key.z >= 14 ? 3.2 : 2.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final road in _kollamRoads) {
      final roadPath = Path();
      for (var i = 0; i < road.length; i++) {
        final pt = _projectToTile(road[i], key.x, key.y, key.z, tileSize);
        if (i == 0) {
          roadPath.moveTo(pt.dx, pt.dy);
        } else {
          roadPath.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(roadPath, casingPaint);
      canvas.drawPath(roadPath, corePaint);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(tileSize.toInt(), tileSize.toInt());
    picture.dispose();
    return ImageInfo(image: image, scale: 1.0);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is _OfflineTileImageProvider &&
        other.x == x &&
        other.y == y &&
        other.z == z &&
        other.landColor == landColor &&
        other.waterColor == waterColor &&
        other.gridColor == gridColor &&
        other.roadColor == roadColor &&
        other.primaryRoadColor == primaryRoadColor;
  }

  @override
  int get hashCode =>
      Object.hash(x, y, z, landColor, waterColor, gridColor, roadColor, primaryRoadColor);
}
