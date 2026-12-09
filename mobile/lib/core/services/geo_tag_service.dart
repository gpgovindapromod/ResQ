import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import 'location_service.dart';

/// Captures GPS coordinates offline, renders a visual geo-tag stamp onto
/// camera photos, and embeds standard PNG tEXt coordinate metadata chunks.
class GeoTagService {
  GeoTagService._();

  static const int _maxOutputDimension = 1440;
  static const List<int> _pngSignature = <int>[137, 80, 78, 71, 13, 10, 26, 10];
  static final Uint32List _crcTable = _buildCrc32Table();

  /// Resolves the best available dynamic [PhotoGeoTag] without blocking on
  /// modal system prompts.
  static Future<PhotoGeoTag> captureCurrentGeoTag({
    LocationService? locationService,
    PlacemarkLookup? lookup,
    DateTime? capturedAt,
    bool refreshGps = true,
  }) async {
    final location = locationService ?? LocationService.instance;
    if (refreshGps) {
      await location.refreshSilently();
    }

    LatLng pos = location.currentLatLng;
    var gpsVerified = location.serviceEnabled && location.permissionGranted;

    // Try a non-blocking last-known GPS fix when fresh refresh was unavailable.
    if (!gpsVerified && refreshGps) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          pos = LatLng(last.latitude, last.longitude);
        }
      } catch (_) {
        // Keep current coordinates when Geolocator fails.
      }
    }

    final resolvedLocality = await LocationService.resolveLocalityName(pos, lookup: lookup);
    return PhotoGeoTag(
      latitude: pos.latitude,
      longitude: pos.longitude,
      locality: resolvedLocality,
      capturedAt: capturedAt ?? DateTime.now(),
      isGpsVerified: gpsVerified,
    );
  }

  /// Applies a visible geo-tag HUD stamp and PNG metadata chunks to a camera
  /// photo file, returning the tagged output file alongside the [PhotoGeoTag].
  static Future<({File file, PhotoGeoTag tag})> tagCameraPhoto(
    File sourceFile, {
    LocationService? locationService,
    PlacemarkLookup? lookup,
    DateTime? capturedAt,
    bool refreshGps = true,
  }) async {
    final tag = await captureCurrentGeoTag(
      locationService: locationService,
      lookup: lookup,
      capturedAt: capturedAt,
      refreshGps: refreshGps,
    );

    try {
      final rawBytes = await sourceFile.readAsBytes();
      final stampedBytes = await stampImageBytes(rawBytes, tag);
      if (stampedBytes != null) {
        final outputFile = await _writeTaggedFile(sourceFile, stampedBytes, tag.capturedAt);
        return (file: outputFile, tag: tag);
      }
    } catch (_) {
      // Fall back to keeping the original captured file with attached metadata.
    }
    return (file: sourceFile, tag: tag);
  }

  /// Renders a bottom geo-tag stamp onto [sourceBytes] and injects PNG `tEXt`
  /// coordinate chunks. Returns `null` if [sourceBytes] cannot be decoded.
  static Future<Uint8List?> stampImageBytes(Uint8List sourceBytes, PhotoGeoTag tag) async {
    if (sourceBytes.isEmpty) return null;
    ui.ImmutableBuffer? rawBuffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? decoded;
    ui.Image? stamped;
    try {
      rawBuffer = await ui.ImmutableBuffer.fromUint8List(sourceBytes);
      descriptor = await ui.ImageDescriptor.encoded(rawBuffer);
      final rawW = descriptor.width;
      final rawH = descriptor.height;
      if (rawW <= 0 || rawH <= 0) return null;

      // Downscale during native image decode so 12-50MP camera photos never allocate giant bitmaps.
      final longestRaw = math.max(rawW, rawH);
      final scale = longestRaw > _maxOutputDimension ? _maxOutputDimension / longestRaw : 1.0;
      final outW = math.max(1, (rawW * scale).round());
      final outH = math.max(1, (rawH * scale).round());

      codec = await descriptor.instantiateCodec(
        targetWidth: scale < 1.0 ? outW : null,
        targetHeight: scale < 1.0 ? outH : null,
      );
      final frame = await codec.getNextFrame();
      decoded = frame.image;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      canvas.drawImageRect(
        decoded,
        Rect.fromLTWH(0, 0, decoded.width.toDouble(), decoded.height.toDouble()),
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
        Paint()..filterQuality = FilterQuality.medium,
      );

      _drawGeoTagOverlay(canvas, outW.toDouble(), outH.toDouble(), tag);

      final picture = recorder.endRecording();
      stamped = await picture.toImage(outW, outH);
      picture.dispose();

      final byteData = await stamped.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      final pngBytes = byteData.buffer.asUint8List();

      final metadata = <String, String>{
        'Software': 'ResQ Offline GeoTag',
        'ResQ-Latitude': tag.latitude.toStringAsFixed(6),
        'ResQ-Longitude': tag.longitude.toStringAsFixed(6),
        'ResQ-Locality': tag.locality,
        'ResQ-Timestamp': tag.capturedAt.toIso8601String(),
        'ResQ-GPS-Verified': tag.isGpsVerified ? 'true' : 'false',
      };

      // Offload CRC32 + chunk rewrite to a background isolate for large photos.
      if (pngBytes.length > 100 * 1024) {
        return await compute(
          _injectMetadataInIsolate,
          (pngBytes: pngBytes, metadata: metadata),
        );
      }
      return injectPngTextMetadata(pngBytes, metadata);
    } catch (_) {
      return null;
    } finally {
      stamped?.dispose();
      decoded?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      rawBuffer?.dispose();
    }
  }

  static Uint8List _injectMetadataInIsolate(
    ({Uint8List pngBytes, Map<String, String> metadata}) args,
  ) {
    return injectPngTextMetadata(args.pngBytes, args.metadata);
  }

  static void _drawGeoTagOverlay(Canvas canvas, double width, double height, PhotoGeoTag tag) {
    final style = GeoTagStampStyle.defaults(gpsVerified: tag.isGpsVerified);
    final referenceScale = (math.min(width, height) / 340.0).clamp(0.55, 3.0);

    canvas.save();
    final logicalW = width / referenceScale;
    final logicalH = height / referenceScale;
    canvas.scale(referenceScale, referenceScale);

    const margin = AppTokens.s12;
    const innerPad = AppTokens.s12;
    final maxCardW = math.max(120.0, logicalW - margin * 2);
    final textMaxW = math.max(80.0, maxCardW - innerPad * 2);

    final badgePainter = TextPainter(
      text: TextSpan(
        text: tag.isGpsVerified ? 'RESQ GPS VERIFIED' : 'RESQ GEO-TAG (FALLBACK)',
        style: style.badgeStyle,
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: math.max(40.0, textMaxW - AppTokens.s12));

    final titlePainter = TextPainter(
      text: TextSpan(text: tag.locality, style: style.titleStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: textMaxW);

    final detailPainter = TextPainter(
      text: TextSpan(
        text: '${tag.formattedCoordinates}  •  ${tag.formattedTimestamp}',
        style: style.detailStyle,
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '...',
    )..layout(maxWidth: textMaxW);

    final badgeW = badgePainter.width + AppTokens.s12;
    final badgeH = badgePainter.height + AppTokens.s4;
    final cardH = innerPad * 2 + badgeH + AppTokens.s4 + titlePainter.height + AppTokens.s4 + detailPainter.height;
    final cardW = math.min(
      maxCardW,
      math.max(badgeW, math.max(titlePainter.width, detailPainter.width)) + innerPad * 2,
    );

    final cardRect = Rect.fromLTWH(
      margin,
      math.max(margin, logicalH - cardH - margin),
      cardW,
      math.min(cardH, math.max(40.0, logicalH - margin * 2)),
    );
    final cardRRect = RRect.fromRectAndRadius(cardRect, const Radius.circular(AppTokens.radiusSm));

    canvas.drawRRect(cardRRect, Paint()..color = style.panelColor);
    canvas.drawRRect(
      cardRRect,
      Paint()
        ..color = style.borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );

    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cardRect.left + innerPad, cardRect.top + innerPad, badgeW, badgeH),
      const Radius.circular(AppTokens.radiusPill),
    );
    canvas.drawRRect(badgeRect, Paint()..color = style.badgeColor);
    badgePainter.paint(canvas, Offset(badgeRect.left + AppTokens.s4 + 2, badgeRect.top + 2));

    final titleTop = badgeRect.bottom + AppTokens.s4;
    titlePainter.paint(canvas, Offset(cardRect.left + innerPad, titleTop));

    final detailTop = titleTop + titlePainter.height + AppTokens.s4;
    detailPainter.paint(canvas, Offset(cardRect.left + innerPad, detailTop));

    canvas.restore();
  }

  static Future<File> _writeTaggedFile(File sourceFile, Uint8List bytes, DateTime capturedAt) async {
    final fileName = 'resq_geotag_${capturedAt.millisecondsSinceEpoch}.png';
    try {
      final candidate = File('${sourceFile.parent.path}${Platform.pathSeparator}$fileName');
      await candidate.writeAsBytes(bytes, flush: true);
      return candidate;
    } catch (_) {
      final fallback = File('${Directory.systemTemp.path}${Platform.pathSeparator}$fileName');
      await fallback.writeAsBytes(bytes, flush: true);
      return fallback;
    }
  }

  /// Injects standard PNG `tEXt` metadata chunks right after the `IHDR` header.
  @visibleForTesting
  static Uint8List injectPngTextMetadata(Uint8List pngBytes, Map<String, String> entries) {
    if (!_hasValidPngHeader(pngBytes) || entries.isEmpty) return pngBytes;
    final ihdrLength = _readUint32(pngBytes, 8);
    final insertOffset = 8 + 4 + 4 + ihdrLength + 4;
    if (insertOffset > pngBytes.length) return pngBytes;

    final out = BytesBuilder(copy: false);
    out.add(pngBytes.sublist(0, insertOffset));
    for (final entry in entries.entries) {
      out.add(_buildTextChunk(entry.key, entry.value));
    }
    out.add(pngBytes.sublist(insertOffset));
    return out.toBytes();
  }

  /// Reads embedded PNG `tEXt` metadata key/value pairs from [pngBytes].
  @visibleForTesting
  static Map<String, String> readPngTextMetadata(Uint8List pngBytes) {
    final result = <String, String>{};
    if (!_hasValidPngHeader(pngBytes)) return result;

    var offset = 8;
    while (offset + 12 <= pngBytes.length) {
      final length = _readUint32(pngBytes, offset);
      final typeBytes = pngBytes.sublist(offset + 4, offset + 8);
      final type = latin1.decode(typeBytes);
      final dataStart = offset + 8;
      final dataEnd = dataStart + length;
      if (dataEnd + 4 > pngBytes.length) break;

      if (type == 'tEXt') {
        final data = pngBytes.sublist(dataStart, dataEnd);
        final nulIdx = data.indexOf(0);
        if (nulIdx > 0) {
          final key = latin1.decode(data.sublist(0, nulIdx));
          final value = latin1.decode(data.sublist(nulIdx + 1));
          result[key] = value;
        }
      } else if (type == 'IEND') {
        break;
      }
      offset = dataEnd + 4;
    }
    return result;
  }

  static bool _hasValidPngHeader(Uint8List bytes) {
    if (bytes.length < 33) return false;
    for (var i = 0; i < _pngSignature.length; i++) {
      if (bytes[i] != _pngSignature[i]) return false;
    }
    return latin1.decode(bytes.sublist(12, 16)) == 'IHDR';
  }

  static Uint8List _buildTextChunk(String key, String value) {
    final safeKey = _toLatin1Safe(key);
    final safeVal = _toLatin1Safe(value);
    final payload = Uint8List.fromList(<int>[...safeKey, 0, ...safeVal]);
    final typeAndData = Uint8List.fromList(<int>[...latin1.encode('tEXt'), ...payload]);
    final crc = _crc32(typeAndData);

    final chunk = BytesBuilder(copy: false);
    chunk.add(_writeUint32(payload.length));
    chunk.add(typeAndData);
    chunk.add(_writeUint32(crc));
    return chunk.toBytes();
  }

  static List<int> _toLatin1Safe(String input) {
    return input.runes
        .map((r) => (r >= 0x20 && r <= 0xFF) ? r : 0x3F)
        .toList(growable: false);
  }

  static int _readUint32(Uint8List bytes, int offset) {
    return ((bytes[offset] & 0xFF) << 24) |
        ((bytes[offset + 1] & 0xFF) << 16) |
        ((bytes[offset + 2] & 0xFF) << 8) |
        (bytes[offset + 3] & 0xFF);
  }

  static Uint8List _writeUint32(int value) {
    return Uint8List.fromList(<int>[
      (value >> 24) & 0xFF,
      (value >> 16) & 0xFF,
      (value >> 8) & 0xFF,
      value & 0xFF,
    ]);
  }

  static Uint32List _buildCrc32Table() {
    final table = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[n] = c;
    }
    return table;
  }

  static int _crc32(Uint8List bytes) {
    var c = 0xFFFFFFFF;
    for (final b in bytes) {
      c = _crcTable[(c ^ b) & 0xFF] ^ (c >>> 8);
    }
    return c ^ 0xFFFFFFFF;
  }
}
