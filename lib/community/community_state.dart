import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart' show sharedPreferencesProvider;
import 'community_api.dart';
import 'page_community_stub.dart' if (dart.library.js_interop) 'page_community_web.dart';

/// The community server's address. The web app is served by that server,
/// so it uses its own origin, or none where the page keeps the community
/// itself (the Artifact build); the phone app uses the address saved in the
/// community screen (or COMMUNITY_URL given at build time).
final communityServerProvider = NotifierProvider<CommunityServerNotifier, String?>(CommunityServerNotifier.new);

class CommunityServerNotifier extends Notifier<String?> {
  static const _key = 'community.server';
  static const _fromBuild = String.fromEnvironment('COMMUNITY_URL');

  @override
  String? build() {
    if (kIsWeb) return pageCommunityClient() != null ? '' : Uri.base.origin;
    final saved = ref.watch(sharedPreferencesProvider).getString(_key);
    if (saved != null && saved.isNotEmpty) return saved;
    return _fromBuild.isEmpty ? null : _fromBuild;
  }

  /// Saves an address like "10.0.0.5:8080" or "http://10.0.0.5:8080".
  /// Returns false when it isn't a usable http address.
  bool set(String input) {
    var s = input.trim();
    if (s.isEmpty) return false;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty) return false;
    final base = uri.replace(path: '', query: null, fragment: null).toString().replaceAll(RegExp(r'/+$'), '');
    ref.read(sharedPreferencesProvider).setString(_key, base);
    state = base;
    return true;
  }
}

/// Whether the server's address may be typed in on this device: in a
/// developer build only. Learners get the address with the build
/// (COMMUNITY_URL) and are never asked for one.
final serverSetupAllowedProvider = Provider<bool>((ref) => kDebugMode);

/// The signed-in member, kept across restarts.
final accountProvider = NotifierProvider<AccountNotifier, Member?>(AccountNotifier.new);

class AccountNotifier extends Notifier<Member?> {
  static const _key = 'community.account.v1';

  @override
  Member? build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(_key);
    if (raw == null) return null;
    try {
      return Member.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  void signedIn(Member m) {
    ref.read(sharedPreferencesProvider).setString(_key, jsonEncode(m.toJson()));
    state = m;
  }

  /// After the account was deleted: forgets the sign-in and deletes this
  /// device's learning data kept for it (word book, progress, experience,
  /// badges: every key of member [id]'s scope).
  Future<void> deletedHere(int id) async {
    final prefs = ref.read(sharedPreferencesProvider);
    for (final key in prefs.getKeys().where((k) => k.endsWith('@member-$id')).toList()) {
      await prefs.remove(key);
    }
    await prefs.remove(_key);
    state = null;
  }

  /// Forgets the sign-in on this device only: for when the server has
  /// already ended it (a password reset ends every sign-in).
  Future<void> signedOutHere() async {
    await ref.read(sharedPreferencesProvider).remove(_key);
    state = null;
  }

  Future<void> signOut() async {
    final api = ref.read(communityApiProvider);
    if (api != null && state != null) {
      try {
        await api.logOut();
      } catch (_) {
        // Signing out locally is what matters.
      }
    }
    await ref.read(sharedPreferencesProvider).remove(_key);
    state = null;
  }
}

/// The API, signed in when a member is; null until a server is set.
final communityApiProvider = Provider<CommunityApi?>((ref) {
  final base = ref.watch(communityServerProvider);
  if (base == null) return null;
  return CommunityApi(base, token: ref.watch(accountProvider)?.token, client: pageCommunityClient());
});

/// Whose learning data is in use: '' on this device without an account,
/// or the member's id, so each account keeps its own word book, progress,
/// experience and badges.
final userScopeProvider = Provider<String>((ref) {
  final m = ref.watch(accountProvider);
  return m == null ? '' : 'member-${m.id}';
});
