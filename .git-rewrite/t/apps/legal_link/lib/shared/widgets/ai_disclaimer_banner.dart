import 'package:flutter/material.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_typography.dart';

/// Shared disclaimer banner for AI triage & document checklist surfaces (PRD §8.4, Sprint 3 B3).
///
/// Explains clearly that suggested items are preliminary until the assigned
/// lawyer reviews and confirms them, and displays the canonical legal disclaimer.
class AiDisclaimerBanner extends StatelessWidget {
  const AiDisclaimerBanner({
    super.key,
    this.title = 'আইনজীবীর অনুমোদন সাপেক্ষে প্রস্তাবিত তালিকা',
    this.body = 'আপনার নিযুক্ত আইনজীবী পর্যালোচনা করে অনুমোদন না করা পর্যন্ত এই নথিগুলো কেবল প্রাথমিক প্রস্তাবনা (Suggested until your lawyer confirms).',
    this.canonicalDisclaimer = 'এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।',
    this.showNoAdvocateWarning = false,
    this.noAdvocateMessage = 'এটি একটি সাধারণ তালিকা। অনুগ্রহ করে একজন যাচাইকৃত উকিলের সাথে যোগাযোগ করুন।',
  });

  final String title;
  final String body;
  final String canonicalDisclaimer;
  final bool showNoAdvocateWarning;
  final String noAdvocateMessage;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$title. $body. $canonicalDisclaimer',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInfoCard(),
          if (showNoAdvocateWarning) ...[
            const SizedBox(height: 12),
            _buildNoAdvocateWarning(),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.stone, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.info_outline_rounded,
              color: AppColors.brass,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: _buildTextColumn()),
        ],
      ),
    );
  }

  Widget _buildTextColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.banglaBody(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.oxford,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          body,
          style: AppTypography.banglaBody(
            fontSize: 16,
            color: AppColors.oxfordSoft,
          ),
        ),
        const SizedBox(height: 8),
        _buildCanonicalStrip(),
      ],
    );
  }

  Widget _buildCanonicalStrip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.parchmentSunken,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.gavel_rounded,
            size: 15,
            color: AppColors.oxfordSoft,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              canonicalDisclaimer,
              style: AppTypography.caption(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.oxfordSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoAdvocateWarning() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.burgundyWash,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.burgundy, width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.burgundy,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              noAdvocateMessage,
              style: AppTypography.banglaBody(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: AppColors.oxford,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
