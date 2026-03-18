import 'dart:ui';
import 'dart:isolate';
import 'package:flutter/foundation.dart'; // Import for debugPrint

@pragma('vm:entry-point')
void downloadCallback(String id, int statusInt, int progress) async {
  debugPrint(
      'downloadCallback: Received update for id=$id, status=$statusInt, progress=$progress'); // NEW LOG

  final SendPort? send = IsolateNameServer.lookupPortByName(
    'downloader_send_port',
  );
  if (send != null) {
    debugPrint(
        'downloadCallback: Sending to main isolate for id=$id'); // NEW LOG
    send.send({
      'id': id,
      'status': statusInt,
      'progress': progress,
    });
  } else {
    debugPrint('downloadCallback: SendPort not found for id=$id'); // NEW LOG
  }
}
