import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../../app/app_branding.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({
    super.key,
    required VoidCallback this.onOpenProfile,
    required VoidCallback this.onOpenInsurerInfo,
    required Future<void> Function() this.onSignOut,
  });

  const PortfolioScreen.restoringSession({super.key})
    : onOpenProfile = null,
      onOpenInsurerInfo = null,
      onSignOut = null;

  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenInsurerInfo;
  final Future<void> Function()? onSignOut;

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  int _tab = 0;
  bool _isSigningOut = false;

  static final _appBarDecoration = appEdgeFade(appThemeColor);
  static const _emptyMessages = [
    'No premiums due in the next 15 days.',
    'No active policies yet.',
    'No saved drafts yet.',
  ];

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (_isSigningOut || signOut == null) return;
    setState(() => _isSigningOut = true);
    try {
      await signOut();
    } catch (_) {
      if (mounted) _showMessage('Could not sign out. Try again.');
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final openProfile = widget.onOpenProfile;
    final openInsurerInfo = widget.onOpenInsurerInfo;
    final hasSession = widget.onSignOut != null;
    final canSignOut = hasSession && !_isSigningOut;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          appName,
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        scrolledUnderElevation: 0,
        flexibleSpace: DecoratedBox(decoration: _appBarDecoration),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Builder(
            builder: (context) => ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Profile'),
                  enabled: openProfile != null,
                  onTap: openProfile == null
                      ? null
                      : () {
                          Scaffold.of(context).closeDrawer();
                          openProfile();
                        },
                ),
                ListTile(
                  leading: const Icon(Icons.business_outlined),
                  title: const Text('Insurer Info'),
                  enabled: openInsurerInfo != null,
                  onTap: openInsurerInfo == null
                      ? null
                      : () {
                          Scaffold.of(context).closeDrawer();
                          openInsurerInfo();
                        },
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  enabled: canSignOut,
                  onTap: canSignOut
                      ? () {
                          Scaffold.of(context).closeDrawer();
                          _signOut();
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
      body: Center(
        child: hasSession
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_emptyMessages[_tab], textAlign: TextAlign.center),
              )
            : const CircularProgressIndicator(
                semanticsLabel: 'Restoring session',
              ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'Upcoming Dues',
          ),
          NavigationDestination(
            icon: Icon(Icons.policy_outlined),
            label: 'Active',
          ),
          NavigationDestination(icon: Icon(Icons.edit_note), label: 'Drafts'),
        ],
      ),
    );
  }
}
