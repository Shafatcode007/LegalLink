import 'package:flutter/material.dart';

import '../../../../shared/shared.dart';

/// Confirmation dialog allowing an advocate to enter or pick a Bangla reason
/// when rejecting a suggested checklist item (`ui_ux.md` §3.7 & §4.4).
class ChecklistRejectDialog extends StatefulWidget {
  const ChecklistRejectDialog({super.key, required this.itemNameBn});

  final String itemNameBn;

  static Future<String?> show(
    BuildContext context, {
    required String itemNameBn,
  }) {
    return showDialog<String>(
      context: context,
      barrierColor: AppColors.oxford.withValues(alpha: 0.60),
      builder: (_) => ChecklistRejectDialog(itemNameBn: itemNameBn),
    );
  }

  @override
  State<ChecklistRejectDialog> createState() => _ChecklistRejectDialogState();
}

class _ChecklistRejectDialogState extends State<ChecklistRejectDialog> {
  final _controller = TextEditingController();
  String? _errorText;

  static const _quickReasons = [
    'এই মামলার জন্য প্রযোজ্য নয়',
    'অস্পষ্ট বা অসম্পূর্ণ নথি',
    'অতিরিক্ত স্পষ্টীকরণ প্রয়োজন',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorText = 'অনুগ্রহ করে প্রত্যাখ্যানের কারণ লিখুন।');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.parchment,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.stone, width: 1.5),
      ),
      title: Text(
        'নথি প্রত্যাখ্যান করুন',
        style: AppTypography.displayHeading(fontSize: 18),
      ),
      content: _buildContent(),
      actions: _buildActions(),
    );
  }

  Widget _buildContent() {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.itemNameBn,
            style: AppTypography.banglaBody(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          _buildQuickChips(),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            minLines: 2,
            maxLines: 3,
            style: AppTypography.banglaBody(fontSize: 16),
            decoration: InputDecoration(
              hintText: 'প্রত্যাখ্যানের কারণ লিখুন...',
              errorText: _errorText,
              filled: true,
              fillColor: AppColors.parchmentElevated,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildQuickChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final reason in _quickReasons)
          ActionChip(
            label: Text(reason, style: AppTypography.caption(fontSize: 12)),
            backgroundColor: AppColors.brassWash,
            side: const BorderSide(color: AppColors.stone),
            onPressed: () {
              setState(() {
                _controller.text = reason;
                _errorText = null;
              });
            },
          ),
      ],
    );
  }

  List<Widget> _buildActions() => [
    AppButton.secondary(
      label: 'বাতিল করুন',
      onPressed: () => Navigator.of(context).pop(),
    ),
    AppButton.primary(
      label: 'নিশ্চিত করুন',
      icon: const Icon(Icons.check_rounded),
      onPressed: _confirm,
    ),
  ];
}
