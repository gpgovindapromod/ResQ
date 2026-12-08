import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Offline-first raster tile provider rendering Backwaters-themed map tiles in memory with zero network calls.
class OfflineBackwaterTileProvider extends TileProvider {
  final Color landColor;
  final Color waterColor;
  final Color gridColor;
  final Color roadColor;

  OfflineBackwaterTileProvider({
    required this.landColor,
    required this.waterColor,
    required this.gridColor,
    required this.roadColor,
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
      waterColor: cs.primaryContainer.withValues(alpha: 0.72),
      gridColor: cs.outlineVariant.withValues(alpha: 0.5),
      roadColor: cs.outline.withValues(alpha: 0.55),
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

  const _OfflineTileImageProvider({
    required this.x,
    required this.y,
    required this.z,
    required this.landColor,
    required this.waterColor,
    required this.gridColor,
    required this.roadColor,
  });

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

    // Base land surface
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, tileSize, tileSize),
      Paint()..color = key.landColor,
    );

    // Deterministic backwater channel ribbons across adjacent tiles
    final seed = (key.x * 31 + key.y * 17 + key.z) & 0x7fffffff;
    if (seed % 3 == 0) {
      final waterPath = Path()
        ..moveTo(0, tileSize * 0.28)
        ..quadraticBezierTo(tileSize * 0.5, tileSize * 0.14, tileSize, tileSize * 0.36)
        ..lineTo(tileSize, tileSize * 0.54)
        ..quadraticBezierTo(tileSize * 0.48, tileSize * 0.34, 0, tileSize * 0.48)
        ..close();
      canvas.drawPath(waterPath, Paint()..color = key.waterColor);
    } else if (seed % 5 == 0) {
      final inletPath = Path()
        ..moveTo(tileSize * 0.22, 0)
        ..quadraticBezierTo(tileSize * 0.42, tileSize * 0.5, tileSize * 0.26, tileSize)
        ..lineTo(tileSize * 0.44, tileSize)
        ..quadraticBezierTo(tileSize * 0.62, tileSize * 0.5, tileSize * 0.40, 0)
        ..close();
      canvas.drawPath(inletPath, Paint()..color = key.waterColor);
    }

    // Fine urban block grid
    final gridPaint = Paint()
      ..color = key.gridColor
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    for (var offset = 64.0; offset < tileSize; offset += 64.0) {
      canvas.drawLine(Offset(offset, 0), Offset(offset, tileSize), gridPaint);
      canvas.drawLine(Offset(0, offset), Offset(tileSize, offset), gridPaint);
    }

    // Secondary & collector corridor lines aligned cleanly at tile borders
    final roadPaint = Paint()
      ..color = key.roadColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    if (seed.isEven) {
      canvas.drawLine(const Offset(0, 128), const Offset(tileSize, 128), roadPaint);
    } else {
      canvas.drawLine(const Offset(128, 0), const Offset(128, tileSize), roadPaint);
    }
    if (seed % 4 == 1) {
      canvas.drawLine(const Offset(0, 256), const Offset(256, 0), roadPaint);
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
        other.roadColor == roadColor;
  }

  @override
  int get hashCode => Object.hash(x, y, z, landColor, waterColor, gridColor, roadColor);
}
