import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:path_provider/path_provider.dart';
import '../../core/config/app_config.dart';
import '../../core/services/app_state_service.dart';

/// Hybrid offline-first OpenStreetMap + topographic fallback [TileProvider]:
/// 1. Bundled real OSM street tiles (`assets/map_tiles/{z}_{x}_{y}.png`, z11-z15)
/// 2. Persistent on-device cached OSM tiles (`resq_osm_cache`)
/// 3. Live OpenStreetMap fetch (when online) saved to disk for future offline use
/// 4. Seamless topographic/coastline/road vector fallback outside cached coverage
class OfflineBackwaterTileProvider extends TileProvider {
  final Color landColor;
  final Color waterColor;
  final Color roadColor;
  final Color primaryRoadColor;
  final bool allowNetworkFetch;

  OfflineBackwaterTileProvider({
    required this.landColor,
    required this.waterColor,
    required this.roadColor,
    required this.primaryRoadColor,
    this.allowNetworkFetch = true,
  });

  @override
  ImageProvider<Object> getImage(TileCoordinates coordinates, TileLayer options) {
    return _HybridOfflineTileImageProvider(
      x: coordinates.x,
      y: coordinates.y,
      z: coordinates.z,
      landColor: landColor,
      waterColor: waterColor,
      roadColor: roadColor,
      primaryRoadColor: primaryRoadColor,
      allowNetworkFetch: allowNetworkFetch,
    );
  }
}

/// Shared offline-capable [TileLayer] serving real bundled OpenStreetMap tiles
/// for Kollam/Karicode offline, plus disk-cached live tiles & vector fallback.
TileLayer buildOfflineMapTileLayer(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isOffline = AppStateService.instance.isOffline;
  final inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  return TileLayer(
    maxNativeZoom: 15,
    maxZoom: 18,
    minZoom: 10,
    tileDisplay: const TileDisplay.instantaneous(),
    tileProvider: OfflineBackwaterTileProvider(
      landColor: theme.scaffoldBackgroundColor,
      waterColor: cs.primaryContainer.withValues(alpha: 0.78),
      roadColor: cs.outline.withValues(alpha: 0.65),
      primaryRoadColor: cs.primary.withValues(alpha: 0.35),
      allowNetworkFetch: !isOffline && !kIsWeb && !inTest,
    ),
  );
}

@immutable
class _HybridOfflineTileImageProvider extends ImageProvider<_HybridOfflineTileImageProvider> {
  final int x;
  final int y;
  final int z;
  final Color landColor;
  final Color waterColor;
  final Color roadColor;
  final Color primaryRoadColor;
  final bool allowNetworkFetch;

  static final HttpClient _httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4);
  static Future<Directory?>? _tileCacheDirFuture;

  static Future<Directory?> _resolveCacheDir() {
    return _tileCacheDirFuture ??= () async {
      if (kIsWeb) return null;
      final inTest = Platform.environment.containsKey('FLUTTER_TEST');
      Directory baseDir;
      if (inTest) {
        baseDir = Directory.systemTemp;
      } else {
        try {
          baseDir = await getApplicationSupportDirectory();
        } catch (_) {
          baseDir = Directory.systemTemp;
        }
      }
      final tileDir = Directory(
        '${baseDir.path}${Platform.pathSeparator}resq_osm_cache',
      );
      if (!await tileDir.exists()) {
        await tileDir.create(recursive: true);
      }
      return tileDir;
    }();
  }

  static bool _isValidPng(Uint8List bytes) {
    return bytes.length > 8 &&
        bytes[0] == 137 &&
        bytes[1] == 80 &&
        bytes[2] == 78 &&
        bytes[3] == 71;
  }

  const _HybridOfflineTileImageProvider({
    required this.x,
    required this.y,
    required this.z,
    required this.landColor,
    required this.waterColor,
    required this.roadColor,
    required this.primaryRoadColor,
    required this.allowNetworkFetch,
  });

  static const List<LatLng> _arabianSeaPolygon = [
    LatLng(8.98, 76.45),
    LatLng(8.98, 76.555),
    LatLng(8.93, 76.563),
    LatLng(8.898, 76.571),
    LatLng(8.882, 76.574),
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
    LatLng(8.898, 76.601),
    LatLng(8.906, 76.588),
    LatLng(8.928, 76.572),
  ];

  static const List<List<LatLng>> _kollamRoads = [
    [
      LatLng(8.96, 76.584),
      LatLng(8.925, 76.591),
      LatLng(8.900, 76.595),
      LatLng(8.888, 76.596),
      LatLng(8.874, 76.612),
      LatLng(8.852, 76.636),
    ],
    [
      LatLng(8.888, 76.596),
      LatLng(8.894, 76.598),
      LatLng(8.897, 76.602),
      LatLng(8.905, 76.607),
      LatLng(8.922, 76.622),
    ],
    [
      LatLng(8.888, 76.596),
      LatLng(8.891, 76.608),
      LatLng(8.896, 76.625),
      LatLng(8.904, 76.648),
      LatLng(8.935, 76.705),
    ],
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
  Future<_HybridOfflineTileImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_HybridOfflineTileImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _HybridOfflineTileImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(_loadTile(key, decode));
  }

  Future<ImageInfo> _loadTile(
    _HybridOfflineTileImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    // Tier 1: Pre-bundled offline OpenStreetMap tiles inside app assets
    final assetKey = 'assets/map_tiles/${key.z}_${key.x}_${key.y}.png';
    try {
      final data = await rootBundle.load(assetKey);
      if (data.lengthInBytes > 0) {
        return await _decodeBytes(data.buffer.asUint8List(), decode);
      }
    } catch (_) {
      // Asset tile not bundled for this coordinate/zoom; check disk cache next.
    }

    // Tier 2: Persistent on-device cached OSM tiles from prior sessions
    File? cacheFile;
    if (!kIsWeb && AppConfig.current.features.liveMapTileCaching) {
      try {
        final cacheDir = await _resolveCacheDir();
        if (cacheDir != null) {
          cacheFile = File(
            '${cacheDir.path}${Platform.pathSeparator}${key.z}_${key.x}_${key.y}.png',
          );
          if (await cacheFile.exists()) {
            final bytes = await cacheFile.readAsBytes();
            if (_isValidPng(bytes)) {
              return await _decodeBytes(bytes, decode);
            }
            await cacheFile.delete();
          }
        }
      } catch (_) {
        // Corrupt cache file; ignore and fall through.
      }
    }

    // Tier 3: Live OpenStreetMap tile fetch when online, saved offline for reuse
    if (key.allowNetworkFetch &&
        AppConfig.current.features.liveMapTileCaching &&
        key.z >= 10 &&
        key.z <= 17) {
      try {
        final uri = Uri.https('tile.openstreetmap.org', '/${key.z}/${key.x}/${key.y}.png');
        final req = await _httpClient.getUrl(uri).timeout(const Duration(seconds: 4));
        req.headers.set(HttpHeaders.userAgentHeader, 'ResQ-Disaster-App/1.0');
        final resp = await req.close().timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) {
          final bytes = await consolidateHttpClientResponseBytes(resp);
          if (_isValidPng(bytes)) {
            if (cacheFile != null) {
              cacheFile.parent.create(recursive: true).then((_) {
                cacheFile?.writeAsBytes(bytes, flush: false);
              }).catchError((_) {});
            }
            return await _decodeBytes(bytes, decode);
          }
        }
      } catch (_) {
        // Offline or network timeout; fall back cleanly to vector terrain tile.
      }
    }

    // Tier 4: Offline topographic/water/road vector fallback
    return _renderFallbackTile(key);
  }

  Future<ImageInfo> _decodeBytes(Uint8List bytes, ImageDecoderCallback decode) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.Codec? codec;
    try {
      codec = await decode(buffer);
      final frame = await codec.getNextFrame();
      return ImageInfo(image: frame.image, scale: 1.0);
    } finally {
      codec?.dispose();
      buffer.dispose();
    }
  }

  Future<ImageInfo> _renderFallbackTile(_HybridOfflineTileImageProvider key) async {
    const double tileSize = 256;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    canvas.drawRect(
      const Rect.fromLTWH(0, 0, tileSize, tileSize),
      Paint()..color = key.landColor,
    );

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
    return other is _HybridOfflineTileImageProvider &&
        other.x == x &&
        other.y == y &&
        other.z == z &&
        other.landColor == landColor &&
        other.waterColor == waterColor &&
        other.roadColor == roadColor &&
        other.primaryRoadColor == primaryRoadColor &&
        other.allowNetworkFetch == allowNetworkFetch;
  }

  @override
  int get hashCode => Object.hash(
        x,
        y,
        z,
        landColor,
        waterColor,
        roadColor,
        primaryRoadColor,
        allowNetworkFetch,
      );
}
