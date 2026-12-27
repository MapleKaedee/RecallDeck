class SupabaseConfig {
  const SupabaseConfig({required this.url, required this.publishableKey});

  final String url;
  final String publishableKey;

  static SupabaseConfig? fromEnvironment() {
    const rawUrl = String.fromEnvironment('SUPABASE_URL');
    const rawPublishableKey = String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
    );
    const rawAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

    final trimmedUrl = rawUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final trimmedKey = rawPublishableKey.trim().isNotEmpty
        ? rawPublishableKey.trim()
        : rawAnonKey.trim();

    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return null;
    }

    return SupabaseConfig(url: trimmedUrl, publishableKey: trimmedKey);
  }
}
