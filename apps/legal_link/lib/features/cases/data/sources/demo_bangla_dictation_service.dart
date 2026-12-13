import 'dart:async';

import '../../domain/repositories/bangla_dictation_service.dart';

/// Platform-safe Bangla (`bn-BD`) voice dictation adapter (Sprint 4 S4-2).
///
/// Works deterministically across Web, Android, and widget tests; ready to be
/// backed by native `speech_to_text` when the plugin is enabled.
class DemoBanglaDictationService extends BanglaDictationService {
  DemoBanglaDictationService({
    this.sampleUtterance = 'জামিন আবেদন দাখিল করা হয়েছে; বিপক্ষ সময় চেয়েছে, পরবর্তী শুনানি 14 দিন পর।',
    this.simulatedDelay = const Duration(milliseconds: 350),
  });

  final String sampleUtterance;
  final Duration simulatedDelay;
  Timer? _timer;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<void> startListening({
    required void Function(String text) onResult,
  }) async {
    _timer?.cancel();
    _timer = Timer(simulatedDelay, () => onResult(sampleUtterance));
  }

  @override
  Future<void> stopListening() async {
    _timer?.cancel();
    _timer = null;
  }
}
