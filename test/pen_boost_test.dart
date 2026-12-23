import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/tools/pen_boost.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('late reply from a short tap cannot cancel the next stroke', () async {
    const channel = MethodChannel('defter/boost');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final first = Completer<bool>();
    var starts = 0;
    var stops = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'start') {
        if (++starts == 1) return first.future;
        return true;
      }
      if (call.method == 'stop') stops++;
      return null;
    });
    try {
      final tap = PenBoost.start();
      await PenBoost.stop();
      await PenBoost.start();
      first.complete(false);
      await tap;
      expect(PenBoost.isOn, isTrue);
      await PenBoost.stop();
      expect(stops, 2);
      expect(PenBoost.isOn, isFalse);
    } finally {
      await PenBoost.stop();
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test(
    'without a system that answers, the boost stays off and harmless',
    () async {
      await PenBoost.start();
      expect(PenBoost.isOn, isFalse);
      await PenBoost.stop();
      expect(PenBoost.isOn, isFalse);
    },
  );
}
