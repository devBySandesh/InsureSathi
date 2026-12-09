import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app/app_branding.dart';
import '../profile/profile_avatar.dart';

class PortfolioDrawer extends StatelessWidget {
  const PortfolioDrawer({
    super.key,
    required this.profileName,
    required this.profilePhoto,
    required this.onOpenProfile,
    required this.onOpenInsurers,
    required this.onOpenPlans,
    required this.onSignOut,
  });

  final String profileName;
  final Future<Uint8List?>? profilePhoto;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenInsurers;
  final VoidCallback? onOpenPlans;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Drawer(
          width: (MediaQuery.sizeOf(context).width * .84)
              .clamp(0.0, 312.0)
              .toDouble(),
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(28)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _buildHeader(context),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 16),
                child: Column(
                  spacing: 8,
                  children: [
                    _item(
                      context,
                      label: 'My Profile',
                      icon: Icons.person_outline_rounded,
                      background: colors.secondaryContainer,
                      foreground: colors.onSecondaryContainer,
                      onSelected: onOpenProfile,
                    ),
                    _item(
                      context,
                      label: 'Insurers',
                      icon: Icons.business_outlined,
                      background: Color.lerp(
                        colors.surface,
                        colors.secondary,
                        .15,
                      )!,
                      foreground: colors.onSurface,
                      onSelected: onOpenInsurers,
                    ),
                    _item(
                      context,
                      label: 'Plans',
                      icon: Icons.description_outlined,
                      background: colors.tertiaryContainer,
                      foreground: colors.onTertiaryContainer,
                      onSelected: onOpenPlans,
                    ),
                    const Divider(height: 16),
                    _item(
                      context,
                      label: 'Sign Out',
                      icon: Icons.logout_rounded,
                      background: colors.errorContainer,
                      foreground: colors.onErrorContainer,
                      onSelected: onSignOut,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final heading = theme.textTheme.titleLarge?.copyWith(
      color: colors.onPrimary,
      fontFamily: 'Instrument Sans',
      fontWeight: FontWeight.w600,
      fontVariations: const [FontVariation.weight(600)],
    );
    return ClipPath(
      clipper: const _DrawerHeaderWave(),
      child: ColoredBox(
        color: colors.primary,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 42),
          child: Column(
            spacing: 12,
            children: [
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      appName,
                      style: heading,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  CloseButton(
                    onPressed: Scaffold.of(context).closeDrawer,
                    style: IconButton.styleFrom(
                      foregroundColor: colors.onPrimary,
                      backgroundColor: colors.onPrimary.withValues(alpha: .12),
                    ),
                  ),
                ],
              ),
              ProfileAvatar(fullName: profileName, photo: profilePhoto),
              Text(
                profileName.isEmpty ? 'Hi 👋🏻' : 'Hi 👋🏻 $profileName',
                textAlign: TextAlign.center,
                style: heading,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context, {
    required String label,
    required IconData icon,
    required Color background,
    required Color foreground,
    required VoidCallback? onSelected,
  }) {
    return ListTile(
      leading: Icon(icon, size: 22),
      title: Text(label),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
      tileColor: onSelected == null
          ? Theme.of(context).colorScheme.surfaceContainerLow
          : background,
      textColor: onSelected == null ? null : foreground,
      iconColor: onSelected == null ? null : foreground,
      enabled: onSelected != null,
      onTap: onSelected == null
          ? null
          : () {
              Scaffold.of(context).closeDrawer();
              onSelected();
            },
    );
  }
}

class _DrawerHeaderWave extends CustomClipper<Path> {
  const _DrawerHeaderWave();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - 20)
    ..cubicTo(
      size.width * .64,
      size.height - 48,
      size.width * .37,
      size.height + 14,
      0,
      size.height - 12,
    )
    ..close();

  @override
  bool shouldReclip(_DrawerHeaderWave oldClipper) => false;
}
