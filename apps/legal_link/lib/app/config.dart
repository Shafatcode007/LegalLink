abstract final class AppConfig {
  /// Production hosted Supabase & Cloudflare Worker defaults (Integration Guide §7).
  /// `SUPABASE_ANON_KEY` is public by design (TRD §9.5).
  static const prodSupabaseUrl = 'https://pxfbrapkosgwvplztfxk.supabase.co';
  static const prodSupabaseAnonKey =
      'sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p';
  static const prodWorkerBaseUrl =
      'https://legallink-llm-gateway-prod.atauz-shafat.workers.dev';

  static const useSupabaseAuth =
      bool.fromEnvironment('USE_SUPABASE_AUTH') ||
      bool.fromEnvironment('USE_SUPABASE');

  static const _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const _envSupabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );
  static const _envWorkerBaseUrl = String.fromEnvironment('WORKER_BASE_URL');

  static String get supabaseUrl => _envSupabaseUrl.isNotEmpty
      ? _envSupabaseUrl
      : (useSupabaseAuth ? prodSupabaseUrl : '');

  static String get supabaseAnonKey => _envSupabaseAnonKey.isNotEmpty
      ? _envSupabaseAnonKey
      : (useSupabaseAuth ? prodSupabaseAnonKey : '');

  static String get workerBaseUrl => _envWorkerBaseUrl.isNotEmpty
      ? _envWorkerBaseUrl
      : (useSupabaseAuth ? prodWorkerBaseUrl : '');
}
