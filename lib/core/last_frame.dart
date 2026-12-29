import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Safari can hold back the newest picture of a page until the next one is
/// drawn (https://bugs.webkit.org/show_bug.cgi?id=270955). A photo that arrives
/// last then stays invisible until something moves. So on the website, when the
/// page has been quiet for a moment, this draws the same picture once more.
void repeatLastFrame() {
  if (!kIsWeb) return;
  final scheduler = SchedulerBinding.instance;
  var isRepeat = false;
  Timer? timer;
  scheduler.addPersistentFrameCallback((_) {
    timer?.cancel();
    if (isRepeat) {
      isRepeat = false;
      return;
    }
    timer = Timer(const Duration(milliseconds: 100), () {
      if (scheduler.hasScheduledFrame) return;
      isRepeat = true;
      scheduler.scheduleFrame();
    });
  });
}
