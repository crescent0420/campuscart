/// Where the app finds its backend. The values come from a file in `config/`,
/// passed with `--dart-define-from-file`. Neither value is a secret: the
/// database permissions protect the data, not the key.
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get isComplete => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
