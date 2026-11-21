import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

class WatermarkService {
  /// Burns a persistent timestamp, GPS, and project tag directly into the image pixels.
  static Future<File> watermarkImage({
    required File imageFile,
    required String projectName,
    required String taskOrAreaTitle,
    required String stage, // 'before', 'during', 'after', 'blocker'
    double? latitude,
    double? longitude,
    bool isOffSite = false,
  }) async {
    final bytes = await imageFile.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return imageFile;

    // Normalize orientation if metadata has rotation
    final image = img.bakeOrientation(decoded);

    final width = image.width;
    final height = image.height;

    // Calculate watermark banner dimensions proportional to image size
    final bannerHeight = (height * 0.12).clamp(65.0, 140.0).toInt();
    final bannerY = height - bannerHeight;

    // Draw dark semi-transparent banner at the bottom for legibility
    img.fillRect(
      image,
      x1: 0,
      y1: bannerY,
      x2: width,
      y2: height,
      color: img.ColorRgba8(0, 0, 0, 190), // ~75% opacity dark bar
    );

    // Format metadata strings
    final dateStr = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final gpsStr = (latitude != null && longitude != null)
        ? 'GPS: ${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}'
        : 'GPS: Not Available';
    final siteTag = isOffSite ? ' • [OFF-SITE LOGGED]' : ' • [ON-SITE]';
    final stageTag = '[${stage.toUpperCase()}]';

    final line1 = '$stageTag $projectName • $taskOrAreaTitle';
    final line2 = '$dateStr • $gpsStr$siteTag';

    // Pick font based on image resolution
    final font = width > 1200 ? img.arial24 : img.arial14;
    final paddingX = 20;
    final textY1 = bannerY + (bannerHeight ~/ 5);
    final textY2 = textY1 + (font.lineHeight + 6);

    // Draw text lines
    img.drawString(
      image,
      line1,
      font: font,
      x: paddingX,
      y: textY1,
      color: img.ColorRgba8(255, 255, 255, 255),
    );

    img.drawString(
      image,
      line2,
      font: font,
      x: paddingX,
      y: textY2,
      color: isOffSite
          ? img.ColorRgba8(255, 193, 7, 255) // Amber warning for off-site
          : img.ColorRgba8(200, 230, 201, 255), // Soft green for on-site
    );

    // Re-encode to JPEG
    final watermarkedBytes = img.encodeJpg(image, quality: 82);

    // Write to a new file next to original
    final dir = imageFile.parent.path;
    final ext = pExtension(imageFile.path);
    final base = pBasenameWithoutExtension(imageFile.path);
    final targetPath = '$dir/${base}_wm$ext';

    final targetFile = File(targetPath);
    await targetFile.writeAsBytes(watermarkedBytes);
    return targetFile;
  }

  static String pBasenameWithoutExtension(String path) {
    final filename = path.split(Platform.pathSeparator).last;
    final dotIdx = filename.lastIndexOf('.');
    if (dotIdx <= 0) return filename;
    return filename.substring(0, dotIdx);
  }

  static String pExtension(String path) {
    final filename = path.split(Platform.pathSeparator).last;
    final dotIdx = filename.lastIndexOf('.');
    if (dotIdx < 0) return '.jpg';
    return filename.substring(dotIdx);
  }
}
