import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';

enum CameraPreviewDecision { confirm, retake, discard }

/// Opens a full-screen enlarged, pinch-to-zoom preview dialog showing the
/// geo-tagged image and its GPS metadata before attaching or submitting.
Future<CameraPreviewDecision?> showCameraGeoTagPreview(
  BuildContext context, {
  required File imageFile,
  PhotoGeoTag? geoTag,
  bool allowRetake = true,
}) {
  return showDialog<CameraPreviewDecision>(
    context: context,
    useSafeArea: false,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final cs = theme.colorScheme;
      final loc = AppLocalizations.of(ctx);
      return Dialog.fullscreen(
        backgroundColor: cs.surface,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final viewerHeight = (constraints.maxHeight * 0.58).clamp(240.0, 560.0);
              return SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: AppTokens.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s8, AppTokens.s8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              loc.translate('preview_geotagged_photo'),
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            tooltip: loc.translate('close'),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx, CameraPreviewDecision.discard),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppTokens.s12),
                      child: Container(
                        height: viewerHeight,
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest,
                          borderRadius: AppTokens.borderRadiusSm,
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InteractiveViewer(
                              minScale: 1.0,
                              maxScale: 4.0,
                              child: Image.file(
                                imageFile,
                                width: double.infinity,
                                height: double.infinity,
                                fit: BoxFit.contain,
                              ),
                            ),
                            if (geoTag != null)
                              Positioned(
                                top: AppTokens.s8,
                                left: AppTokens.s8,
                                right: AppTokens.s8,
                                child: Align(
                                  alignment: Alignment.topLeft,
                                  child: IgnorePointer(
                                    child: Chip(
                                      avatar: Icon(
                                        geoTag.isGpsVerified
                                            ? Icons.gps_fixed_rounded
                                            : Icons.location_searching_rounded,
                                        size: 16,
                                        color: cs.onPrimaryContainer,
                                      ),
                                      label: Text(
                                        geoTag.formattedCoordinates,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      backgroundColor: cs.primaryContainer,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (geoTag != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s12, AppTokens.s16, 0),
                        child: _GeoTagMetadataBox(geoTag: geoTag),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s16, AppTokens.s16, 0),
                      child: Wrap(
                        spacing: AppTokens.s8,
                        runSpacing: AppTokens.s8,
                        alignment: WrapAlignment.end,
                        children: [
                          if (allowRetake) ...[
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, CameraPreviewDecision.discard),
                              child: Text(loc.translate('discard')),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.pop(ctx, CameraPreviewDecision.retake),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: Text(loc.translate('retake')),
                            ),
                            FilledButton.icon(
                              onPressed: () => Navigator.pop(ctx, CameraPreviewDecision.confirm),
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: Text(loc.translate('use_photo')),
                            ),
                          ] else
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, CameraPreviewDecision.confirm),
                              child: Text(loc.translate('close')),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

class _GeoTagMetadataBox extends StatelessWidget {
  final PhotoGeoTag geoTag;

  const _GeoTagMetadataBox({required this.geoTag});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.resqColors;
    final loc = AppLocalizations.of(context);
    final fg = geoTag.isGpsVerified ? c.riskLowText : c.riskMediumText;
    final bg = geoTag.isGpsVerified ? c.riskLowBg : c.riskMediumBg;
    final border = geoTag.isGpsVerified ? c.riskLow : c.riskMedium;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTokens.s12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppTokens.borderRadiusSm,
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                geoTag.isGpsVerified
                    ? Icons.gps_fixed_rounded
                    : Icons.location_searching_rounded,
                size: 16,
                color: fg,
              ),
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: Wrap(
                  spacing: AppTokens.s8,
                  runSpacing: AppTokens.s4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      geoTag.isGpsVerified
                          ? loc.translate('gps_verified')
                          : loc.translate('location_fallback'),
                      style: theme.textTheme.labelMedium?.copyWith(color: fg),
                    ),
                    Text(
                      geoTag.formattedTimestamp,
                      style: theme.textTheme.labelSmall?.copyWith(color: fg),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.s4),
          Text(
            '${geoTag.locality} • ${geoTag.formattedCoordinates}',
            style: theme.textTheme.bodySmall?.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}

class PhotoUploadCard extends StatelessWidget {
  final File? imageFile;
  final PhotoGeoTag? photoGeoTag;
  final bool isProcessing;
  final ValueChanged<ImageSource> onPickImage;
  final VoidCallback onClearImage;

  const PhotoUploadCard({
    super.key,
    required this.imageFile,
    this.photoGeoTag,
    this.isProcessing = false,
    required this.onPickImage,
    required this.onClearImage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);

    return ResqCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(loc.translate('attach_photo'), style: theme.textTheme.titleSmall),
          const SizedBox(height: AppTokens.s12),
          if (isProcessing)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppTokens.s16),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary),
                  ),
                  const SizedBox(width: AppTokens.s12),
                  Expanded(
                    child: Text(
                      loc.translate('geotag_applying'),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            )
          else if (imageFile != null) ...[
            Stack(
              children: [
                Semantics(
                  image: true,
                  button: true,
                  label: photoGeoTag != null
                      ? '${loc.translate('geotagged_photo')}: ${photoGeoTag!.locality}, ${photoGeoTag!.formattedCoordinates}'
                      : 'Attached incident photo',
                  child: InkWell(
                    borderRadius: AppTokens.borderRadiusSm,
                    onTap: () => showCameraGeoTagPreview(
                      context,
                      imageFile: imageFile!,
                      geoTag: photoGeoTag,
                      allowRetake: false,
                    ),
                    child: Container(
                      width: double.infinity,
                      height: 220,
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: AppTokens.borderRadiusSm,
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.file(
                        imageFile!,
                        fit: BoxFit.contain,
                        width: double.infinity,
                        height: 220,
                        cacheWidth: 720,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: AppTokens.s8,
                  right: AppTokens.s8,
                  child: IconButton.filledTonal(
                    tooltip: 'Remove photo',
                    onPressed: onClearImage,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
                Positioned(
                  bottom: AppTokens.s8,
                  right: AppTokens.s8,
                  child: IconButton.filledTonal(
                    tooltip: loc.translate('preview_geotagged_photo'),
                    onPressed: () => showCameraGeoTagPreview(
                      context,
                      imageFile: imageFile!,
                      geoTag: photoGeoTag,
                      allowRetake: false,
                    ),
                    icon: const Icon(Icons.fullscreen_rounded),
                  ),
                ),
              ],
            ),
            if (photoGeoTag != null) ...[
              const SizedBox(height: AppTokens.s12),
              _GeoTagMetadataBox(geoTag: photoGeoTag!),
            ],
          ] else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppTokens.s16),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: AppTokens.borderRadiusSm,
                border: Border.all(color: cs.outline),
              ),
              child: Column(
                children: [
                  Icon(Icons.add_a_photo_outlined, size: 28, color: cs.primary),
                  const SizedBox(height: AppTokens.s8),
                  Text(
                    loc.translate('tap_upload_photo'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppTokens.s12),
                  Wrap(
                    spacing: AppTokens.s8,
                    runSpacing: AppTokens.s8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => onPickImage(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: Text(loc.translate('camera_geotag')),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => onPickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: Text(loc.translate('gallery')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
