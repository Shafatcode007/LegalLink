import 'package:flutter/material.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_typography.dart';
import 'min_tap_target.dart';

class ConflictSheet extends StatelessWidget {
  const ConflictSheet({
    super.key,
    required this.details,
    this.canKeep = true,
    this.canDiscard = true,
    this.conflict = true,
    this.consentRevoked = false,
  });
  final List<Widget> details;
  final bool canKeep, canDiscard, conflict, consentRevoked;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          consentRevoked
              ? 'সম্মতি প্রত্যাহার করা হয়েছে (Consent revoked)'
              : conflict
              ? 'পরিবর্তনের সংঘর্ষ (Conflict)'
              : 'সিঙ্ক বাকি',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (consentRevoked) ...[_consentNotice(), const SizedBox(height: 12)],
        ...details,
        const SizedBox(height: 16),
        ..._buildActions(context),
      ],
    ),
  );

  List<Widget> _buildActions(BuildContext context) => [
    if (canKeep && !consentRevoked) ...[
      MinTapTarget(
        minHeight: 48,
        minWidth: 48,
        child: FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(
            conflict ? 'আমার সংস্করণ রাখুন (Keep mine)' : 'আবার চেষ্টা করুন',
          ),
        ),
      ),
      const SizedBox(height: 10),
    ],
    if (canDiscard)
      MinTapTarget(
        minHeight: 48,
        minWidth: 48,
        child: OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(
            consentRevoked
                ? 'বাতিল পরিবর্তন মুছে ফেলুন (Discard)'
                : conflict
                ? 'তাদের সংস্করণ নিন (Use theirs)'
                : 'স্থানীয় এন্ট্রি বাদ দিন',
          ),
        ),
      ),
  ];

  Widget _consentNotice() => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.burgundyWash,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.burgundy),
      ),
      child: Text(
        'ক্লায়েন্ট মামলার সম্মতি প্রত্যাহার করেছেন। অপেক্ষমাণ পরিবর্তনটি বাতিল করতে হবে।',
        style: AppTypography.banglaBody(
          fontSize: 16,
          color: AppColors.burgundy,
        ),
      ),
    ),
  );
}
