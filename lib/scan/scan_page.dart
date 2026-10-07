// The camera scanner uses dart:io, the camera plugin, ML Kit and device
// sensors; the web build gets a short explanation instead.
export 'scan_page_stub.dart' if (dart.library.io) 'scan_page_io.dart';
