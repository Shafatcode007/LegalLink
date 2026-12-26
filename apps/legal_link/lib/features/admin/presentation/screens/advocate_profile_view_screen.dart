import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/admin_workspace.dart';
import '../providers/admin_verification_provider.dart';
import '../widgets/advocate_rejection.dart';
import '../widgets/document_preview_dialog.dart';
import '../widgets/verification_status_chip.dart';

final _advocateContactProvider = FutureProvider.autoDispose
    .family<AdvocateContact?, String>(
      (ref, id) async => ref.watch(adminWorkspaceProvider)?.advocateContact(id),
      retry: (_, _) => null,
    );

/// Screen displaying full advocate profile and credentials for administrative review.
class AdvocateProfileViewScreen extends ConsumerWidget {
  const AdvocateProfileViewScreen({
    super.key,
    required this.advocateId,
    this.adminReview = false,
  });

  final String advocateId;
  final bool adminReview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminVerificationProvider);
    final advocate = ref
        .read(adminVerificationProvider.notifier)
        .getById(advocateId);
    if (advocate == null) return _buildMissingProfile(context);
    if (state.isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.parchment,
        body: Center(
          child: GavelBreathingRingLoader(
            message: 'যাচাইকরণ স্থিতি আপডেট করা হচ্ছে...',
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.parchment,
      appBar: _buildAppBar(context),
      body: _buildProfile(context, ref, advocate),
    );
  }

  Widget _buildProfile(
    BuildContext context,
    WidgetRef ref,
    AdvocateVerificationItem advocate,
  ) {
    final workspace = adminReview ? ref.watch(adminWorkspaceProvider) : null;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(advocate),
          const SizedBox(height: 24),
          ..._buildCredentials(context, ref, advocate, workspace != null),
          if (workspace != null) ...[
            _buildNoticeButton(context, workspace, advocate),
            const SizedBox(height: 24),
          ],
          _buildDocumentHeading(advocate),
          const SizedBox(height: 12),
          _buildDocumentCard(
            advocate,
            () => _openPreview(context, ref, advocate),
          ),
          const SizedBox(height: 32),
          if (adminReview && advocate.status.isPending)
            _buildReviewButtons(context, ref, advocate)
          else if (!advocate.status.isPending)
            _buildDecisionBanner(context, advocate),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  void _openPreview(
    BuildContext context,
    WidgetRef ref,
    AdvocateVerificationItem advocate,
  ) {
    final notifier = ref.read(adminVerificationProvider.notifier);
    DocumentPreviewDialog.show(
      context,
      advocate: advocate,
      onApprove: adminReview ? () => notifier.approve(advocate.id) : null,
      onReject: adminReview
          ? () => rejectAdvocate(context, ref, advocate)
          : null,
      onRefreshSignedUrl: () => notifier.getSignedUrlFor(advocate.id),
    );
  }

  AppBar _buildAppBar(BuildContext context) => AppBar(
    backgroundColor: AppColors.parchment,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1.0),
      child: Container(color: AppColors.stone, height: 1.0),
    ),
    leading: MinTapTarget(
      child: IconButton(
        icon: const Icon(Icons.arrow_back, color: AppColors.oxford),
        onPressed: () => Navigator.of(context).pop(),
      ),
    ),
    title: Text(
      'আইনজীবী প্রোফাইল (Profile)',
      style: AppTypography.displayHeading(fontSize: 20),
    ),
  );

  Widget _buildMissingProfile(BuildContext context) => Scaffold(
    backgroundColor: AppColors.parchment,
    appBar: AppBar(
      backgroundColor: AppColors.parchment,
      elevation: 0,
      leading: MinTapTarget(
        child: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.oxford),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      title: Text(
        'প্রোফাইল পাওয়া যায়নি',
        style: AppTypography.displayHeading(fontSize: 20),
      ),
    ),
    body: Center(
      child: Text(
        'আইনজীবীর তথ্য লোড করা যায়নি।',
        style: AppTypography.banglaBody(color: AppColors.oxfordMuted),
      ),
    ),
  );

  Widget _buildHeader(AdvocateVerificationItem advocate) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: AppColors.parchmentElevated,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.stone),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0D000000),
          offset: Offset(0, 2),
          blurRadius: 8,
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildIdentity(advocate),
        const SizedBox(height: 18),
        Text(
          advocate.fullName,
          style: AppTypography.displayHeading(fontSize: 22),
        ),
        const SizedBox(height: 8),
        _buildBarNumber(advocate),
        const SizedBox(height: 6),
        _buildCourt(advocate),
      ],
    ),
  );

  Widget _buildIdentity(AdvocateVerificationItem advocate) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      // Avatar
      Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: AppColors.brassWash,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.brass, width: 1.5),
        ),
        child: const Icon(
          Icons.person_rounded,
          size: 36,
          color: AppColors.brass,
        ),
      ),
      // Status or Verified Badge
      if (advocate.status.isApproved)
        const VerifiedBadge()
      else
        VerificationStatusChip(status: advocate.status),
    ],
  );

  Widget _buildBarNumber(AdvocateVerificationItem advocate) => Row(
    children: [
      const Icon(Icons.badge_outlined, size: 16, color: AppColors.brass),
      const SizedBox(width: 6),
      Text(
        'বার কাউন্সিল নম্বর: ${advocate.barCouncilNo}',
        style: AppTypography.uiBody(
          fontWeight: FontWeight.w600,
          color: AppColors.oxfordSoft,
        ),
      ),
    ],
  );

  Widget _buildCourt(AdvocateVerificationItem advocate) => Row(
    children: [
      const Icon(
        Icons.account_balance_outlined,
        size: 16,
        color: AppColors.stoneText,
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          advocate.courts.isNotEmpty ? advocate.courts.first : '—',
          style: AppTypography.banglaBody(
            fontSize: 16,
            color: AppColors.oxfordSoft,
          ),
        ),
      ),
    ],
  );

  List<Widget> _buildCredentials(
    BuildContext context,
    WidgetRef ref,
    AdvocateVerificationItem advocate,
    bool showContact,
  ) => [
    Text(
      'পেশাগত বিবরণ (Credentials)',
      style: AppTypography.displayHeading(fontSize: 18),
    ),
    const SizedBox(height: 12),
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.stone),
      ),
      child: Column(
        children: [
          _buildDetailRow(
            label: AppLocalizations.of(context).adminExperienceYears,
            value:
                advocate.yearsOfExperience?.toString() ??
                AppLocalizations.of(context).adminContactUnavailable,
            icon: Icons.history_edu_rounded,
          ),
          const Divider(color: AppColors.stone, height: 24),
          _buildDetailRow(
            label: AppLocalizations.of(context).specializationsLabel,
            value: advocate.specializations.isNotEmpty
                ? advocate.specializations.join(', ')
                : '—',
            icon: Icons.gavel_rounded,
          ),
          if (showContact) ...[
            const Divider(color: AppColors.stone, height: 24),
            ..._buildContactRows(context, ref),
            ..._buildProfessionalRows(context, advocate),
          ],
        ],
      ),
    ),
    const SizedBox(height: 24),
  ];

  List<Widget> _buildProfessionalRows(
    BuildContext context,
    AdvocateVerificationItem advocate,
  ) {
    final l = AppLocalizations.of(context);
    final fields = [
      (
        l.courtsLabel,
        advocate.courts.join(', '),
        Icons.account_balance_outlined,
      ),
      (
        l.filterDistrict,
        advocate.districts.join(', '),
        Icons.location_on_outlined,
      ),
      (
        l.spokenLanguages,
        advocate.languages
            .map(
              (language) => switch (language) {
                'bn' => 'বাংলা',
                'en' => 'English',
                _ => language,
              },
            )
            .join(', '),
        Icons.language,
      ),
      (
        l.adminMinimumFee,
        advocate.feeMinBdt?.toStringAsFixed(2),
        Icons.payments_outlined,
      ),
      (
        l.adminMaximumFee,
        advocate.feeMaxBdt?.toStringAsFixed(2),
        Icons.payments_outlined,
      ),
      (l.adminNidNumber, advocate.nidNumber, Icons.badge_outlined),
    ];
    return [
      for (final (label, value, icon) in fields)
        if (value != null && value.trim().isNotEmpty) ...[
          const Divider(color: AppColors.stone, height: 24),
          _buildDetailRow(label: label, value: value, icon: icon),
        ],
    ];
  }

  Widget _buildNoticeButton(
    BuildContext context,
    AdminWorkspace workspace,
    AdvocateVerificationItem advocate,
  ) => AppButton.secondary(
    label: AppLocalizations.of(context).adminNoticeSend,
    onPressed: () => sendAdvocateNotice(
      context,
      workspace,
      advocate,
      rejectionReason: advocate.status == VerificationStatus.rejected
          ? advocate.rejectionReason ?? ''
          : null,
    ),
  );

  Widget _buildDocumentHeading(AdvocateVerificationItem advocate) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Expanded(
        child: Text(
          'বার সনদপত্র যাচাই (Sanad Document)',
          style: AppTypography.displayHeading(fontSize: 18),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(width: 8),
      _buildSignedUrlBadge(advocate.isSignedUrlValid),
    ],
  );

  Widget _buildSignedUrlBadge(bool signedUrlValid) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: signedUrlValid ? AppColors.brassWash : AppColors.parchmentElevated,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: AppColors.stone),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 13,
          color: signedUrlValid ? AppColors.brass : AppColors.stoneText,
        ),
        const SizedBox(width: 4),
        Text(
          '১৫মি. সাইনড ইউআরএল',
          style: AppTypography.caption(
            fontSize: 11,
            color: signedUrlValid ? AppColors.brass : AppColors.stoneText,
          ),
        ),
      ],
    ),
  );

  Widget _buildDocumentCard(
    AdvocateVerificationItem advocate,
    VoidCallback openPreview,
  ) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.parchmentSunken,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.stone),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDocumentSummary(advocate, openPreview),
        const SizedBox(height: 16),
        // Document Preview Frame with Signed URL
        _buildDocumentFrame(advocate, openPreview),
      ],
    ),
  );

  Widget _buildDocumentSummary(
    AdvocateVerificationItem advocate,
    VoidCallback openPreview,
  ) => Row(
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.parchmentElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.stone),
        ),
        child: const Icon(
          Icons.picture_as_pdf_rounded,
          color: AppColors.burgundy,
          size: 28,
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'বাংলাদেশ বার কাউন্সিল সনদপত্র',
              style: AppTypography.banglaBody(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              advocate.sanadUrl?.split('/').last ?? 'sanad.pdf',
              style: AppTypography.uiBody(
                fontSize: 13,
                color: AppColors.oxfordMuted,
              ),
            ),
          ],
        ),
      ),
      _buildPreviewButton(openPreview),
    ],
  );

  Widget _buildPreviewButton(VoidCallback openPreview) => MinTapTarget(
    minHeight: 48,
    minWidth: 48,
    child: OutlinedButton.icon(
      icon: const Icon(
        Icons.visibility_outlined,
        size: 16,
        color: AppColors.brass,
      ),
      label: Text(
        'প্রিভিউ দেখুন',
        style: AppTypography.uiBody(
          fontSize: 13,
          color: AppColors.oxford,
          fontWeight: FontWeight.w600,
        ),
      ),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.stone),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      onPressed: openPreview,
    ),
  );

  Widget _buildDocumentFrame(
    AdvocateVerificationItem advocate,
    VoidCallback openPreview,
  ) => InkWell(
    onTap: openPreview,
    borderRadius: BorderRadius.circular(8),
    child: Container(
      height: 160,
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.stone),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.verified_user_outlined,
            size: 40,
            color: AppColors.brass,
          ),
          const SizedBox(height: 8),
          Text(
            'সনদপত্র স্ক্যান প্রিভিউ (${advocate.barCouncilNo})',
            style: AppTypography.banglaBody(
              fontSize: 16,
              color: AppColors.oxfordSoft,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'ট্যাপ করে পূর্ণাঙ্গ প্রিভিউ ও সাইনড লিংক দেখুন →',
            style: AppTypography.uiBody(
              fontSize: 12,
              color: AppColors.brass,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildReviewButtons(
    BuildContext context,
    WidgetRef ref,
    AdvocateVerificationItem advocate,
  ) => Row(
    children: [
      Expanded(
        child: AppButton.secondary(
          label: AppLocalizations.of(context).rejectRequestAction,
          isFullWidth: true,
          onPressed: () => rejectAdvocate(context, ref, advocate),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: AppButton.primary(
          label: 'অনুমোদন (Approve)',
          isFullWidth: true,
          onPressed: () async {
            await ref
                .read(adminVerificationProvider.notifier)
                .approve(advocate.id);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('আইনজীবী সফলভাবে অনুমোদিত হয়েছেন!'),
                ),
              );
            }
          },
        ),
      ),
    ],
  );

  Widget _buildDecisionBanner(
    BuildContext context,
    AdvocateVerificationItem advocate,
  ) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: advocate.status.isApproved
          ? AppColors.brassWash
          : AppColors.burgundyWash,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          advocate.status.isApproved
              ? Icons.check_circle_rounded
              : Icons.cancel_rounded,
          color: advocate.status.isApproved
              ? AppColors.verifiedForest
              : AppColors.burgundy,
          size: 20,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            advocate.status.isApproved
                ? 'এই আইনজীবী ইতোমধ্যে অনুমোদিত ও যাচাইকৃত।'
                : AppLocalizations.of(context).adminRejectionNoticeTitle,
            style: AppTypography.banglaBody(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.oxford,
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _buildContactRows(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final contact = ref.watch(_advocateContactProvider(advocateId));
    return contact.when(
      loading: () => [Text(l.adminContactLoading)],
      error: (_, _) => [
        Text(l.adminContactLoadError),
        AppButton.secondary(
          label: l.retryAction,
          onPressed: () => ref.invalidate(_advocateContactProvider(advocateId)),
        ),
      ],
      data: (details) => [
        _buildDetailRow(
          label: l.phone,
          value: details?.phone ?? l.adminContactUnavailable,
          icon: Icons.phone_outlined,
        ),
        const Divider(color: AppColors.stone, height: 24),
        _buildDetailRow(
          label: l.email,
          value: details?.email ?? l.adminContactUnavailable,
          icon: Icons.email_outlined,
        ),
      ],
    );
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.brass),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTypography.uiBody(
                  fontSize: 13,
                  color: AppColors.oxfordMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: AppTypography.banglaBody(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.oxford,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
