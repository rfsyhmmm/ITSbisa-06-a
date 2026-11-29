import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:itsbisa/screens/auth/auth_page.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/models/campaign_extras.dart';

/// UI guard supplements the server's RLS/RPC checks. Rebuilds on session changes.
class RouteGuard extends StatelessWidget {
  const RouteGuard({
    super.key,
    required this.child,
    this.ownerId,
    this.adminOnly = false,
  });
  final Widget child;
  final String? ownerId;
  final bool adminOnly;

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final user = auth.currentUser;
        if (user == null) return const AuthPage();
        if (ownerId != null && ownerId != user.id) return const _Denied();
        if (!adminOnly) {
          return KeyedSubtree(key: ValueKey(user.id), child: child);
        }
        return _AdminGuard(key: ValueKey(user.id), child: child);
      },
    );
  }
}

class _AdminGuard extends StatefulWidget {
  const _AdminGuard({super.key, required this.child});
  final Widget child;
  @override
  State<_AdminGuard> createState() => _AdminGuardState();
}

class _AdminGuardState extends State<_AdminGuard> {
  late Future<PayoutInfo> _profile = CampaignService.fetchMyProfile();
  @override
  Widget build(BuildContext context) => FutureBuilder<PayoutInfo>(
    future: _profile,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: ErrorRetry(
            error: snapshot.error!,
            onRetry: () {
              setState(() => _profile = CampaignService.fetchMyProfile());
            },
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return snapshot.data!.isAdmin ? widget.child : const _Denied();
    },
  );
}

class _Denied extends StatelessWidget {
  const _Denied();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Akses ditolak')),
    body: const Center(
      child: Text('Anda tidak memiliki akses ke halaman ini.'),
    ),
  );
}
