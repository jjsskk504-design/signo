import 'package:flutter/material.dart';
import '../l10n/strings.dart';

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
