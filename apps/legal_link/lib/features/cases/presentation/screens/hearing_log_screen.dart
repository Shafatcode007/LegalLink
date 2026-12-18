import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../shared/shared.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/repositories/bangla_dictation_service.dart';
import '../notifiers/case_detail_notifier.dart';

/// Advocate Hearing-Log Form with Bangla Voice-to-Text Dictation (`bn-BD`, S4-2).
class HearingLogScreen extends ConsumerStatefulWidget {
  const HearingLogScreen({super.key, required this.caseId});

  final String caseId;

  @override
  ConsumerState<HearingLogScreen> createState() => _HearingLogScreenState();
}

class _HearingLogScreenState extends ConsumerState<HearingLogScreen> {
  final _formKey = GlobalKey<FormState>();
  final _courtController = TextEditingController(text: 'Dhaka CMM Court 1');
  final _notesController = TextEditingController();

  DateTime _hearingDate = DateTime.now();
  DateTime? _nextHearingDate;
  bool _publishImmediately = true;
  bool _isListening = false;
  String? _dictationStatus;
  BanglaDictationService? _activeSpeech;

  @override
  void dispose() {
    _activeSpeech?.stopListening();
    _courtController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _toggleDictation() async {
    final dictation = ref.read(banglaDictationServiceProvider);
    if (_isListening) {
      await dictation.stopListening();
      if (mounted) {
        setState(() {
          _isListening = false;
          _dictationStatus = null;
        });
      }
      return;
    }
    final ready = await dictation.initialize();
    if (!mounted) return;
    if (!ready) {
      setState(() => _dictationStatus = 'ভয়েস ডিকটেশন চালু করা যায়নি।');
      return;
    }
    setState(() {
      _isListening = true;
      _dictationStatus = 'বাংলায় বলুন (${dictation.localeId})…';
    });
    _activeSpeech = dictation;
    await dictation.startListening(onResult: _appendDictatedText);
  }

  void _appendDictatedText(String text) {
    if (!mounted) return;
    if (text.isEmpty) {
      setState(() {
        _isListening = false;
        _dictationStatus = 'বাংলা শনাক্ত করা যায়নি। আবার বলুন বা লিখুন।';
      });
      return;
    }
    final current = _notesController.text.trim();
    _notesController.text = current.isEmpty ? text : '$current $text';
    setState(() {
      _isListening = false;
      _dictationStatus = 'ভয়েস থেকে বাংলা লেখা যুক্ত হয়েছে।';
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final advocateId = ref.read(authControllerProvider).user?.id ?? 'adv-demo';
    final ok = await ref
        .read(caseDetailProvider.notifier)
        .logHearing(
          caseId: widget.caseId,
          hearingDate: _hearingDate,
          court: _courtController.text.trim(),
          outcomeNotes: _notesController.text.trim(),
          nextHearingDate: _nextHearingDate,
          publishImmediately: _publishImmediately,
          advocateId: advocateId,
        );
    if (!mounted) return;
    if (!ok) {
      final message = ref.read(caseDetailProvider).errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message?.contains('সারি পূর্ণ') == true
                ? 'সারি পূর্ণ। সিঙ্ক করে আবার চেষ্টা করুন।'
                : 'শুনানি সংরক্ষণ করা যায়নি।',
          ),
        ),
      );
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    }
  }

  Future<void> _pickDate({required bool isNext}) async {
    final initial = isNext
        ? (_nextHearingDate ?? DateTime.now().add(const Duration(days: 14)))
        : _hearingDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2032),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isNext) {
        _nextHearingDate = picked;
      } else {
        _hearingDate = picked;
      }
    });
  }

  String _isoDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final saving = ref.watch(caseDetailProvider).isSavingHearing;
    return Scaffold(
      backgroundColor: AppColors.parchment,
      appBar: _buildAppBar(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _buildFormCard(saving),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.parchment,
      surfaceTintColor: Colors.transparent,
      title: Text(
        'নতুন শুনানি নথিভুক্ত করুন',
        style: AppTypography.displayHeading(fontSize: 20),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: AppColors.stone, height: 1),
      ),
    );
  }

  Widget _buildFormCard(bool saving) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stone, width: 1.2),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDateRow(),
            const SizedBox(height: 16),
            _buildCourtField(),
            const SizedBox(height: 16),
            _buildNotesWithVoice(),
            const SizedBox(height: 16),
            _buildPublishToggle(),
            const SizedBox(height: 20),
            AppButton.primary(
              label: 'শুনানি সংরক্ষণ করুন (Save Hearing)',
              icon: const Icon(Icons.save_outlined),
              isLoading: saving,
              isFullWidth: true,
              onPressed: saving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateRow() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        AppButton.secondary(
          label: 'শুনানির তারিখ: ${_isoDate(_hearingDate)}',
          icon: const Icon(Icons.event_outlined),
          onPressed: () => _pickDate(isNext: false),
        ),
        AppButton.secondary(
          label: _nextHearingDate == null
              ? 'পরবর্তী তারিখ (ঐচ্ছিক)'
              : 'পরবর্তী: ${_isoDate(_nextHearingDate!)}',
          icon: const Icon(Icons.event_repeat_outlined),
          onPressed: () => _pickDate(isNext: true),
        ),
      ],
    );
  }

  Widget _buildCourtField() {
    return TextFormField(
      controller: _courtController,
      style: AppTypography.banglaBody(fontSize: 16),
      decoration: const InputDecoration(
        labelText: 'আদালতের নাম (Court)',
        filled: true,
        fillColor: AppColors.parchment,
        border: OutlineInputBorder(),
      ),
      validator: (v) =>
          (v == null || v.trim().isEmpty) ? 'আদালতের নাম লিখুন।' : null,
    );
  }

  Widget _buildNotesWithVoice() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildVoiceHeader(),
        const SizedBox(height: 8),
        TextFormField(
          controller: _notesController,
          minLines: 4,
          maxLines: 7,
          style: AppTypography.banglaBody(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'শুনানির ফলাফল বাংলায় লিখুন বা মুখে বলুন...',
            filled: true,
            fillColor: AppColors.parchment,
            border: OutlineInputBorder(),
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'শুনানির বিবরণ লিখুন।' : null,
        ),
        if (_dictationStatus != null) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              _dictationStatus!,
              style: AppTypography.caption(color: AppColors.brass),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildVoiceHeader() {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Text(
          'শুনানির নোট (Outcome Notes)',
          style: AppTypography.banglaBody(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        AppButton.secondary(
          label: _isListening ? 'শোনা বন্ধ করুন (Stop)' : 'বাংলা ভয়েস (bn-BD)',
          icon: Icon(_isListening ? Icons.mic_off_rounded : Icons.mic_rounded),
          onPressed: _toggleDictation,
        ),
      ],
    );
  }

  Widget _buildPublishToggle() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.parchmentSunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.stone),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'ক্লায়েন্টের সময়রেখায় প্রকাশ করুন (Publish to client)',
              style: AppTypography.banglaBody(fontSize: 16),
            ),
          ),
          Switch.adaptive(
            value: _publishImmediately,
            activeTrackColor: AppColors.brass,
            onChanged: (v) => setState(() => _publishImmediately = v),
          ),
        ],
      ),
    );
  }
}
