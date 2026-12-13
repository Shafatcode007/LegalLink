import 'package:riverpod/riverpod.dart';

/// Pure Dart abstraction for Bangla voice-to-text dictation (`bn-BD`, Sprint 4 S4-2).
abstract class BanglaDictationService {
  String get localeId => 'bn-BD';

  Future<bool> initialize();

  Future<void> startListening({required void Function(String text) onResult});

  Future<void> stopListening();
}

final banglaDictationServiceProvider = Provider<BanglaDictationService>((ref) {
  throw UnimplementedError(
    'banglaDictationServiceProvider must be overridden in lib/app/di.dart',
  );
});
