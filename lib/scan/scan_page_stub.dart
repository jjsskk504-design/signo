import 'package:flutter/material.dart';
import '../l10n/strings.dart';

/// The web build can't read photos (no ML Kit in the browser), so home shows
/// the bundled real photos instead of camera and gallery buttons.
const cameraReadingAvailable = false;

/// Not available on the web; kept so callers compile on every platform.
Future<void> readPhotoFromGallery(BuildContext context) async {}

/// Web build: the camera scanner needs the phone app (ML Kit and device
/// sensors are not available in the browser build).
class ScanPage extends StatelessWidget {
  const ScanPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Read a sign'))),
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            context.t('Scanning signs with the camera works in the Android and iOS app.'),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
