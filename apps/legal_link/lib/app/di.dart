/// Composition root for LegalLink (TRD §8.1, ADR-016).
///
/// Per TRD ADR-016, this is the single layer-rule exemption: it is the only
/// file permitted to bridge presentation/ and data/.
library;

import '../features/home/data/advocate_work_repository.dart';
import '../features/home/domain/advocate_work.dart';
import '../features/admin/data/repositories/supabase_admin_workspace.dart';
import '../features/admin/domain/admin_workspace.dart';
import 'notice_alerts.dart';
import '../features/cases/domain/notice_alerts.dart';

import 'dart:async';

import '../features/cases/domain/case_services.dart';
import '../features/cases/domain/hearing_outbox.dart';
import '../features/cases/data/repositories/case_services.dart';
import '../features/cases/data/sources/outbox_store.dart';
import '../features/auth/domain/user_role.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/admin/data/repositories/supabase_admin_verification_repository.dart';
import '../features/admin/data/repositories/verification_repository_impl.dart';
import '../features/admin/domain/repositories/admin_repository.dart';
import '../features/admin/domain/repositories/admin_verification_repository.dart';
import '../features/admin/presentation/notifiers/admin_verification_notifier.dart';
import '../features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import '../features/advocate_discovery/data/repositories/supabase_advocate_discovery_repository.dart';
import '../features/advocate_discovery/domain/repositories/advocate_discovery_repository.dart';
import '../features/advocate_requests/data/repositories/mock_advocate_requests_repository.dart';
import '../features/advocate_requests/data/repositories/supabase_advocate_requests_repository.dart';
import '../features/advocate_requests/domain/repositories/advocate_requests_repository.dart';
import '../features/auth/data/mock_auth_repository.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/presentation/providers/auth_controller.dart';
import '../features/cases/data/data.dart';
import '../features/cases/data/repositories/supabase_case_messages_repository.dart';
import '../features/cases/data/sources/case_file_delivery.dart';
import '../features/cases/data/sources/speech_dictation.dart';
import '../features/cases/domain/case_file_delivery.dart';
import '../features/cases/domain/case_messages.dart';
import '../features/cases/domain/domain.dart';
import '../features/cases/presentation/providers/case_management_providers.dart';
import '../features/checklist/data/repositories/stub_checklist_repository.dart';
import '../features/checklist/data/repositories/supabase_checklist_repository.dart';
import '../features/checklist/domain/repositories/checklist_repository.dart';
import '../features/documents/data/platform_case_file_device.dart';
import '../features/documents/data/supabase_case_files.dart';
import '../features/documents/data/supabase_document_url_service.dart';
import '../features/documents/domain/case_files.dart';
import '../features/documents/data/unavailable_document_url_service.dart';
import '../features/documents/domain/document_url_service.dart';
import '../features/sos/data/repositories/noop_sos_realtime_repository.dart';
import '../features/sos/data/repositories/shared_sos_realtime_repository.dart';
import '../features/sos/data/repositories/supabase_sos_repository.dart';
import '../features/sos/data/sos_channel_hub.dart';
import '../features/sos/data/supabase_sos_channel_opener.dart';
import '../features/sos/domain/repositories/sos_realtime_repository.dart';
import '../features/sos/domain/repositories/sos_repository.dart';
import '../features/triage/data/template_ai_service.dart';
import '../features/triage/data/worker_ai_service.dart';
import '../features/triage/domain/ai_service.dart';
import '../features/triage/presentation/providers/ai_service_provider.dart';
import '../core/app_mode.dart';
import '../features/onboarding/data/local_onboarding_repositories.dart';
import '../features/onboarding/data/supabase_advocate_registration_repository.dart';
import '../features/onboarding/data/supabase_credential_upload_repository.dart';
import '../features/sos/data/supabase_client_sos_repository.dart';
import '../features/onboarding/domain/onboarding_providers.dart';
import '../features/sos/data/local_sos_repository.dart';
import '../features/sos/domain/sos_providers.dart' as client_sos;
import 'config.dart';

export '../features/admin/domain/repositories/admin_repository.dart';
export '../features/admin/presentation/providers/admin_verification_provider.dart';

/// Composition Root overrides factory.
List<Override> createDiOverrides({
  AdminRepository? adminRepository,
  AdminVerificationRepository? adminVerificationRepository,
  SosRepository? sosRepository,
  ChecklistRepository? checklistRepository,
  CaseRepository? caseRepository,
  AIService? aiService,
  BanglaDictationService? dictationService,
  AdvocateDiscoveryRepository? advocateDiscoveryRepository,
  AdvocateRequestsRepository? advocateRequestsRepository,
  CaseFileDelivery? caseFileDelivery,
}) {
  final (concreteAdminRepo, concreteVerificationRepo) = _resolveAdminRepos(
    adminRepository: adminRepository,
    adminVerificationRepository: adminVerificationRepository,
  );
  return [
    ..._adminWorkspaceOverrides(),
    advocateWorkProvider.overrideWith((ref) => _workRepository()),
    adminRepositoryProvider.overrideWith((ref) => concreteAdminRepo),
    adminVerificationRepositoryProvider.overrideWith(
      (ref) => concreteVerificationRepo,
    ),
    sosRepositoryProvider.overrideWith(
      (ref) => sosRepository ?? SupabaseSosRepository(),
    ),
    verificationRepositoryProvider.overrideWith(
      (ref) => VerificationRepositoryImpl(),
    ),
    if (AppConfig.useSupabaseAuth)
      saveTriageProvider.overrideWithValue(_saveTriage),
    aiServiceProvider.overrideWith((ref) => aiService ?? _defaultAIService()),
    _sosRealtimeOverride(),
    advocateSosDistrictsProvider.overrideWith(_advocateDistricts),
    _advocateDiscoveryOverride(advocateDiscoveryRepository),
    _advocateRequestsOverride(advocateRequestsRepository),
    _caseFileDeliveryOverride(caseFileDelivery),
    _documentUrlOverride(),
    ..._sprint3And4Overrides(
      checklistRepository: checklistRepository,
      caseRepository: caseRepository,
      dictationService: dictationService,
    ),
  ];
}

AIService _defaultAIService() {
  if (AppConfig.workerBaseUrl.isEmpty) return TemplateAIService();
  return WorkerAIService(
    baseUrl: AppConfig.workerBaseUrl,
    getAccessToken: () async => AppConfig.useSupabaseAuth
        ? Supabase.instance.client.auth.currentSession?.accessToken
        : null,
  );
}

List<Override> _sprint3And4Overrides({
  ChecklistRepository? checklistRepository,
  CaseRepository? caseRepository,
  BanglaDictationService? dictationService,
}) => [
  servicesProvider.overrideWith(
    (ref) => AppConfig.useSupabaseAuth
        ? LiveServices(
            Supabase.instance.client,
            queue: ref.watch(outboxProvider),
          )
        : DemoServices(),
  ),
  outboxProvider.overrideWith(_createQueue),
  checklistRepositoryProvider.overrideWith(
    (ref) =>
        checklistRepository ??
        (AppConfig.useSupabaseAuth
            ? SupabaseChecklistRepository(
                Supabase.instance.client,
                queue: ref.watch(outboxProvider),
              )
            : StubChecklistRepository()),
  ),
  caseFilesProvider.overrideWith(
    (_) => AppConfig.useSupabaseAuth
        ? SupabaseCaseFiles(Supabase.instance.client)
        : null,
  ),
  caseFileDeviceProvider.overrideWithValue(const PlatformCaseFileDevice()),
  caseMessagesRepositoryProvider.overrideWith(
    (_) => AppConfig.useSupabaseAuth
        ? SupabaseCaseMessagesRepository(Supabase.instance.client)
        : null,
  ),
  caseRepositoryProvider.overrideWith(
    (ref) =>
        caseRepository ??
        (AppConfig.useSupabaseAuth
            ? SupabaseCaseRepository(Supabase.instance.client)
            : StubCaseRepository()),
  ),
  banglaDictationServiceProvider.overrideWith(
    (ref) => dictationService ?? SpeechDictation(),
  ),
];

(AdminRepository, AdminVerificationRepository) _resolveAdminRepos({
  AdminRepository? adminRepository,
  AdminVerificationRepository? adminVerificationRepository,
}) {
  final AdminRepository concreteAdminRepo;
  if (adminRepository != null) {
    concreteAdminRepo = adminRepository;
  } else if (adminVerificationRepository is AdminRepository) {
    concreteAdminRepo = adminVerificationRepository as AdminRepository;
  } else {
    concreteAdminRepo = SupabaseAdminRepository();
  }

  final AdminVerificationRepository concreteVerificationRepo;
  if (adminVerificationRepository != null) {
    concreteVerificationRepo = adminVerificationRepository;
  } else if (concreteAdminRepo is AdminVerificationRepository) {
    concreteVerificationRepo = concreteAdminRepo as AdminVerificationRepository;
  } else {
    concreteVerificationRepo = SupabaseAdminVerificationRepository();
  }
  return (concreteAdminRepo, concreteVerificationRepo);
}

/// The one owner of `sos:{district}` channels in live mode (TRD §6.5, §8.3):
/// shared by the advocate feed and the client SOS status watch.
final _sosChannelHubProvider = Provider<SosChannelHub>((ref) {
  final client = Supabase.instance.client;
  final hub = SosChannelHub(SupabaseSosChannelOpener(client));
  final lifecycle = AppLifecycleListener(onResume: hub.onResumed);
  final auth = client.auth.onAuthStateChange.listen((state) {
    if (state.event == AuthChangeEvent.signedOut) hub.closeAll();
  });
  ref.onDispose(() {
    lifecycle.dispose();
    auth.cancel();
    hub.dispose();
  });
  return hub;
});

/// The signed-in advocate's own `advocates.districts` (readable under
/// `advocates_self_rw`). Re-read when the signed-in user changes.
Future<List<String>> _advocateDistricts(Ref ref) async {
  if (!AppConfig.useSupabaseAuth) return const [];
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id;
  final auth = client.auth.onAuthStateChange.listen((state) {
    if (state.session?.user.id != uid) ref.invalidateSelf();
  });
  ref.onDispose(auth.cancel);
  if (uid == null) return const [];
  final application = await ref
      .watch(advocateRegistrationRepositoryProvider)
      .getApplication(uid);
  return application?.registration.districts ?? const [];
}

/// Shared owner of live `sos:{district}` channels (extracted from
/// createDiOverrides; behavior unchanged — TRD §6.5, §8.3).
Override _sosRealtimeOverride() => sosRealtimeRepositoryProvider.overrideWith(
  (ref) => AppConfig.useSupabaseAuth
      ? SharedSosRealtimeRepository(ref.watch(_sosChannelHubProvider))
      : const NoopSosRealtimeRepository(),
);

/// Client Find Advocate directory binding (live RPC repo vs demo mock).
Override _advocateDiscoveryOverride([AdvocateDiscoveryRepository? override]) =>
    advocateDiscoveryRepositoryProvider.overrideWith(
      (ref) =>
          override ??
          (AppConfig.useSupabaseAuth
              ? SupabaseAdvocateDiscoveryRepository(Supabase.instance.client)
              : MockAdvocateDiscoveryRepository()),
    );

/// Advocate Incoming Requests inbox binding (live preview-RPC repo vs demo
/// mock). Mutations stay live-only — no outbox wiring exists here.
Override _advocateRequestsOverride([AdvocateRequestsRepository? override]) =>
    advocateRequestsRepositoryProvider.overrideWith(
      (ref) =>
          override ??
          (AppConfig.useSupabaseAuth
              ? SupabaseAdvocateRequestsRepository(Supabase.instance.client)
              : MockAdvocateRequestsRepository()),
    );

/// Binds the platform export-delivery implementation (io vs web resolved
/// by the conditional export in data/sources) to the domain interface.
/// Tests pass a fake via [delivery] to avoid platform channels.
Override _caseFileDeliveryOverride([CaseFileDelivery? delivery]) =>
    caseFileDeliveryProvider.overrideWith(
      (ref) => delivery ?? createCaseFileDelivery(),
    );

Override _documentUrlOverride() => documentUrlServiceProvider.overrideWith(
  (ref) => AppConfig.useSupabaseAuth
      ? SupabaseDocumentUrlService.fromClient(Supabase.instance.client)
      : const UnavailableDocumentUrlService(),
);

/// Bindings shared by the app and the admin smoke surface.
List<Override> get appOverrides => createDiOverrides();

/// Helper wrapper to wrap the application or test root with composition-bound [ProviderScope].
Widget withDependencyInjection({
  required Widget child,
  AdminRepository? adminRepository,
  AdminVerificationRepository? adminVerificationRepository,
  SosRepository? sosRepository,
  ChecklistRepository? checklistRepository,
}) {
  return ProviderScope(
    overrides: createDiOverrides(
      adminRepository: adminRepository,
      adminVerificationRepository: adminVerificationRepository,
      sosRepository: sosRepository,
      checklistRepository: checklistRepository,
    ),
    child: child,
  );
}

HearingOutbox? _createQueue(Ref ref) {
  final user = ref.watch(authControllerProvider.select((state) => state.user));
  if (user == null ||
      user.role == UserRole.admin ||
      !Hive.isBoxOpen('outbox_box')) {
    return null;
  }
  final queue = openQueue(
    user.id,
    AppConfig.useSupabaseAuth ? Supabase.instance.client : null,
    ref.watch(caseRepositoryProvider),
  );
  final timer = Timer.periodic(const Duration(seconds: 2), (_) {
    queue.autoFlush();
  });
  ref.onDispose(() {
    timer.cancel();
    queue.close();
  });
  queue.autoFlush();
  return queue;
}

class AppDependencyScope extends StatelessWidget {
  const AppDependencyScope({required this.child, super.key});

  final Widget child;

  static Future<void> initializeBackend() async {
    if (!AppConfig.useSupabaseAuth) return;
    if (AppConfig.supabaseUrl.isEmpty || AppConfig.supabaseAnonKey.isEmpty) {
      throw StateError('Live auth requires SUPABASE_URL and SUPABASE_ANON_KEY');
    }
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      ...createDiOverrides(),
      ..._authOverrides(),
      noticeAlertsProvider.overrideWith(
        (ref) => ref.watch(noticeSessionProvider),
      ),
      ..._onboardingOverrides(),
    ],
    child: child,
  );
}

List<Override> _authOverrides() => [
  appModeProvider.overrideWithValue(
    AppConfig.useSupabaseAuth ? AppMode.live : AppMode.demo,
  ),
  authRepositoryProvider.overrideWith(
    (ref) => AppConfig.useSupabaseAuth
        ? SupabaseAuthRepository(
            Supabase.instance.client,
            nameLoginUrl: Uri.parse(
              '${AppConfig.workerBaseUrl}/v1/auth/name-sign-in',
            ),
            beforeSignOut: () async {
              await ref.read(noticeSessionProvider)?.detach();
            },
          )
        : MockAuthRepository(Hive.box<dynamic>('auth_box')),
  ),
  client_sos.sosRepositoryProvider.overrideWith(
    (ref) => AppConfig.useSupabaseAuth
        ? SupabaseClientSosRepository(
            Supabase.instance.client,
            hub: ref.watch(_sosChannelHubProvider),
          )
        : LocalSosRepository(),
  ),
];

List<Override> _onboardingOverrides() => [
  credentialPickerProvider.overrideWithValue(PlatformCredentialPicker()),
  credentialUploadRepositoryProvider.overrideWith((ref) {
    if (!AppConfig.useSupabaseAuth) return LocalCredentialUploadRepository();
    final repository = SupabaseCredentialUploadRepository(
      Supabase.instance.client,
      endpoint: Uri.parse(
        '${AppConfig.supabaseUrl}/storage/v1/upload/resumable',
      ),
    );
    ref.onDispose(repository.dispose);
    return repository;
  }),
  advocateRegistrationRepositoryProvider.overrideWith(
    (ref) => AppConfig.useSupabaseAuth
        ? SupabaseAdvocateRegistrationRepository(Supabase.instance.client)
        : LocalAdvocateRegistrationRepository(),
  ),
];

Future<void> _saveTriage(Map<String, dynamic> input) async {
  if (AppConfig.workerBaseUrl.isEmpty) {
    throw StateError('WORKER_BASE_URL is missing');
  }
  try {
    final row = await Supabase.instance.client.rpc(
      'submit_triage',
      params: {'p_input': input},
    );
    if (row == null) throw StateError('Already taken');
  } on PostgrestException catch (e) {
    if (e.message.contains('rate_limited')) {
      final details = e.details;
      final reset = details is Map ? details['reset_at'] : details;
      throw StateError('rate_limited ${reset ?? ""}');
    }
    if (e.message.contains('not_verified_advocate')) {
      throw StateError('Account not verified');
    }
    rethrow;
  }
}

AdvocateWork _workRepository() => AppConfig.useSupabaseAuth
    ? SupabaseAdvocateWork(Supabase.instance.client)
    : DemoAdvocateWork();

List<Override> _adminWorkspaceOverrides() => [
  if (AppConfig.useSupabaseAuth)
    adminWorkspaceProvider.overrideWith(
      (ref) => SupabaseAdminWorkspace(Supabase.instance.client),
    ),
];
