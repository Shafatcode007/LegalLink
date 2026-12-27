import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/admin_workspace.dart';
import '../providers/admin_verification_provider.dart';
import '../widgets/confirm_admin_action.dart';
import '../widgets/notice_composer.dart';
import 'advocate_profile_view_screen.dart';

class AdminDirectoryProfile extends ConsumerStatefulWidget {
  const AdminDirectoryProfile({
    required this.member,
    required this.name,
    required this.workspace,
    this.status,
    super.key,
  });

  final DirectoryMember member;
  final String name;
  final AdminWorkspace workspace;
  final String? status;

  @override
  ConsumerState<AdminDirectoryProfile> createState() =>
      _AdminDirectoryProfileState();
}

class _AdminDirectoryProfileState extends ConsumerState<AdminDirectoryProfile> {
  late Future<DirectoryProfile?> profile = widget.workspace.directoryProfile(
    widget.member.id,
  );
  bool openingReview = false;
  bool deactivating = false;

  Future<void> _openReview() async {
    setState(() => openingReview = true);
    final notifier = ref.read(adminVerificationProvider.notifier);
    await notifier.load();
    if (!mounted) return;
    setState(() => openingReview = false);
    if (notifier.getById(widget.member.id) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).adminProfileLoadError),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdvocateProfileViewScreen(
          advocateId: widget.member.id,
          adminReview: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final verification = _verificationLabel(l);
    return Scaffold(
      appBar: AppBar(title: Text(l.adminProfileDetails)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: _sections(l, verification),
          ),
        ),
      ),
    );
  }

  String? _verificationLabel(AppLocalizations l) =>
      widget.member.verification == null
      ? widget.status
      : switch (ref
            .watch(adminVerificationProvider)
            .items
            .where((item) => item.id == widget.member.id)
            .firstOrNull
            ?.status) {
          VerificationStatus.approved => l.registrationVerified,
          VerificationStatus.pending => l.registrationPending,
          VerificationStatus.rejected => l.registrationRejected,
          _ => widget.status,
        };

  List<Widget> _sections(AppLocalizations l, String? verification) => [
    Card(
      child: ListTile(
        title: Text(widget.name),
        subtitle: verification == null ? null : Text(verification),
        leading: const Icon(Icons.badge_outlined),
      ),
    ),
    const SizedBox(height: 12),
    FutureBuilder(future: profile, builder: _contactDetails),
    if (widget.member.verification != null) ...[
      const SizedBox(height: 12),
      AppButton.secondary(
        label: l.adminReviewDocuments,
        icon: const Icon(Icons.assignment_outlined),
        onPressed: openingReview ? null : _openReview,
      ),
    ],
    const SizedBox(height: 12),
    AppButton.secondary(
      label: l.adminNoticeSend,
      icon: const Icon(Icons.mail_outline),
      onPressed: () => showNoticeComposer(
        context,
        widget.workspace,
        NoticeAudience.individual,
        member: widget.member,
      ),
    ),
  ];

  Widget _contactDetails(
    BuildContext context,
    AsyncSnapshot<DirectoryProfile?> snapshot,
  ) {
    final l = AppLocalizations.of(context);
    if (snapshot.connectionState != ConnectionState.done) {
      return const LegalSkeletonLoader(
        width: double.infinity,
        height: 120,
        borderRadius: 12,
      );
    }
    final details = snapshot.data;
    if (details == null) {
      return Column(
        children: [
          Text(l.adminProfileLoadError),
          AppButton.secondary(label: l.retryAction, onPressed: _reloadProfile),
        ],
      );
    }
    return _profileCard(context, l, details);
  }

  Widget _profileCard(
    BuildContext context,
    AppLocalizations l,
    DirectoryProfile details,
  ) {
    return Card(
      child: Column(
        children: [
          _field(
            l.adminProfilePhone,
            details.phone ?? l.adminContactUnavailable,
          ),
          _field(
            l.adminProfileEmail,
            details.email ?? l.adminContactUnavailable,
          ),
          _field(
            l.adminProfileLanguage,
            details.language == 'bn' ? 'বাংলা' : 'English',
          ),
          _field(
            l.adminProfileJoined,
            MaterialLocalizations.of(context)
                .formatMediumDate(details.createdAt.toLocal()),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: details.deactivated
                ? Text(l.adminAccountDeactivated)
                : AppButton.secondary(
                    label: l.adminAccountDeactivate,
                    onPressed: deactivating ? null : _deactivate,
                  ),
          ),
        ],
      ),
    );
  }

  void _reloadProfile() => setState(() {
    profile = widget.workspace.directoryProfile(widget.member.id);
  });
  Future<void> _deactivate() async {
    final l = AppLocalizations.of(context);
    final confirmed = await confirmAdminAction(
      context,
      label: l.adminAccountDeactivate,
      prompt: l.adminAccountDeactivatePrompt,
    );
    if (!mounted || !confirmed || deactivating) return;
    setState(() => deactivating = true);
    try {
      await widget.workspace.deactivateAccount(widget.member.id);
      if (mounted) _reloadProfile();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.adminActionFailed)));
      }
    } finally {
      if (mounted) setState(() => deactivating = false);
    }
  }

  Widget _field(String label, String value) =>
      ListTile(title: Text(label), subtitle: SelectableText(value));
}
