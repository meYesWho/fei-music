import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android media service stays externally bindable', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final serviceStart = manifest.indexOf(
      'android:name="com.ryanheise.audioservice.AudioService"',
    );
    expect(serviceStart, greaterThanOrEqualTo(0));
    final serviceEnd = manifest.indexOf('</service>', serviceStart);
    final service = manifest.substring(serviceStart, serviceEnd);
    expect(service, isNot(contains('BIND_MEDIA_BROWSER_SERVICE')));
    expect(service, contains('android:foregroundServiceType="mediaPlayback"'));
  });
}
