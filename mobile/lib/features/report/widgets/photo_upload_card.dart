import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';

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
    final c = context.resqColors;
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
                  label: photoGeoTag != null
                      ? '${loc.translate('geotagged_photo')}: ${photoGeoTag!.locality}, ${photoGeoTag!.formattedCoordinates}'
                      : 'Attached incident photo',
                  child: ClipRRect(
                    borderRadius: AppTokens.borderRadiusSm,
                    child: Image.file(
                      imageFile!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: 180,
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
              ],
            ),
            if (photoGeoTag != null) ...[
              const SizedBox(height: AppTokens.s12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppTokens.s12),
                decoration: BoxDecoration(
                  color: photoGeoTag!.isGpsVerified ? c.riskLowBg : c.riskMediumBg,
                  borderRadius: AppTokens.borderRadiusSm,
                  border: Border.all(
                    color: photoGeoTag!.isGpsVerified ? c.riskLow : c.riskMedium,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          photoGeoTag!.isGpsVerified
                              ? Icons.gps_fixed_rounded
                              : Icons.location_searching_rounded,
                          size: 16,
                          color: photoGeoTag!.isGpsVerified ? c.riskLowText : c.riskMediumText,
                        ),
                        const SizedBox(width: AppTokens.s8),
                        Expanded(
                          child: Text(
                            photoGeoTag!.isGpsVerified
                                ? loc.translate('gps_verified')
                                : loc.translate('location_fallback'),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: photoGeoTag!.isGpsVerified ? c.riskLowText : c.riskMediumText,
                            ),
                          ),
                        ),
                        Text(
                          photoGeoTag!.formattedTimestamp,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: photoGeoTag!.isGpsVerified ? c.riskLowText : c.riskMediumText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.s4),
                    Text(
                      '${photoGeoTag!.locality} • ${photoGeoTag!.formattedCoordinates}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: photoGeoTag!.isGpsVerified ? c.riskLowText : c.riskMediumText,
                      ),
                    ),
                  ],
                ),
              ),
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
