import 'package:speech_to_text/speech_to_text.dart';

import '../../domain/repositories/bangla_dictation_service.dart';

class SpeechDictation extends BanglaDictationService {
  final _speech = SpeechToText();
  void Function(String)? _finish;

  @override
  Future<bool> initialize() async {
    try {
      return await _speech.initialize(
        onError: (_) => _complete(''),
        onStatus: (status) {
          if (status == SpeechToText.doneStatus) _complete('');
        },
      );
    } catch (_) {
      return false;
    }
  }

  void _complete(String text) {
    final callback = _finish;
    _finish = null;
    callback?.call(text);
  }

  @override
  Future<void> startListening({
    required void Function(String text) onResult,
  }) async {
    _finish = onResult;
    try {
      await _speech.listen(
        listenOptions: SpeechListenOptions(localeId: localeId),
        onResult: (result) {
          if (result.finalResult) _complete(result.recognizedWords.trim());
        },
      );
    } catch (_) {
      _complete('');
    }
  }

  @override
  Future<void> stopListening() => _speech.stop();
}
