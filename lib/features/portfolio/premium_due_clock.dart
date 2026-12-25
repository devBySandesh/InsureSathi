import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'policy_repository.dart';

const _istOffset = Duration(hours: 5, minutes: 30);
const _day = Duration(days: 1);

DateTime premiumDateInIndia(DateTime now) {
  final local = now.toUtc().add(_istOffset);
  return DateTime.utc(local.year, local.month, local.day);
}

mixin PremiumDueClock<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  late DateTime _now;
  Timer? _clock;

  DateTime readDueClock() => DateTime.now();

  void refreshDuesForCurrentDay();

  Duration timeLeftFor(PremiumDue due) =>
      due.dueOn.add(_day).subtract(_istOffset).difference(_now);

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    _now = readDueClock().toUtc();
    if (binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed) {
      _scheduleClock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _clock?.cancel();
    if (state == AppLifecycleState.resumed) {
      setState(() => _now = readDueClock().toUtc());
      _scheduleClock();
      refreshDuesForCurrentDay();
    }
  }

  void _scheduleClock() {
    const minuteMs = Duration.millisecondsPerMinute;
    final elapsed = _now.millisecondsSinceEpoch;
    // One millisecond past the boundary makes the rounded-down label change.
    final minuteStart = elapsed - elapsed % minuteMs;
    final nextMinute = DateTime.fromMillisecondsSinceEpoch(
      minuteStart + (elapsed == minuteStart ? 1 : minuteMs + 1),
      isUtc: true,
    );
    final midnight = premiumDateInIndia(_now).add(_day).subtract(_istOffset);
    final nextTick = midnight.isBefore(nextMinute) ? midnight : nextMinute;
    _clock = Timer(nextTick.difference(_now), () {
      final previousDate = premiumDateInIndia(_now);
      setState(() => _now = readDueClock().toUtc());
      _scheduleClock();
      if (premiumDateInIndia(_now) != previousDate) refreshDuesForCurrentDay();
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
