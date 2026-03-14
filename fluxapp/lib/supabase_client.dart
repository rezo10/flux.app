import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  // Anon key zaten public (JWT decode edilebilir), URL açıklanması kabul edilebilir.
  // Gerçek güvenlik RLS (Row Level Security) politikaları ile sağlanır.
  static const String _supabaseUrl = 'https://ybzgbirvpaeagktcxica.supabase.co';
  static const String _supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InliemdiaXJ2cGFlYWdrdGN4aWNhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njk1NTA0MzgsImV4cCI6MjA4NTEyNjQzOH0.R7gnMvtcLKZT4Fm4KY7zImvqtYCnwxvZyIwSEud5P9Q';

  static String get url => _supabaseUrl;
  static String get anonKey => _supabaseAnonKey;
}

Future<void> initSupabase() async {
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: kIsWeb ? AuthFlowType.implicit : AuthFlowType.pkce,
      detectSessionInUri: true,
      autoRefreshToken: true,
    ),
  );
}

SupabaseClient get supabase => Supabase.instance.client;
