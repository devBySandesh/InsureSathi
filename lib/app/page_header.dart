import 'package:material_ui/material_ui.dart';

class PageHeader extends StatelessWidget implements PreferredSizeWidget {
  const PageHeader({super.key, required this.title, this.actions});

  final String title;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(80);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scaffold = Scaffold.of(context);
    final route = ModalRoute.of(context);
    final Widget? leading;
    if (scaffold.hasDrawer) {
      leading = const DrawerButton();
    } else if (route?.impliesAppBarDismissal ?? false) {
      leading = route is PageRoute && route.fullscreenDialog
          ? const CloseButton()
          : const BackButton();
    } else {
      leading = null;
    }

    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          backgroundColor: colors.surface,
          fixedSize: const Size.square(48),
          shape: const CircleBorder(),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .55)),
        ),
      ),
      child: AppBar(
        automaticallyImplyLeading: false,
        leading: leading == null
            ? null
            : Align(alignment: AlignmentDirectional.centerEnd, child: leading),
        leadingWidth: 64,
        actions: actions,
        actionsPadding: const EdgeInsetsDirectional.only(end: 16),
        title: Text(
          title,
          textAlign: TextAlign.center,
          softWrap: true,
          maxLines: 2,
        ),
        titleSpacing: 8,
        titleTextStyle: TextStyle(
          color: colors.onSurface,
          fontFamily: 'Instrument Sans',
          fontSize: 24,
          fontWeight: FontWeight.w600,
          fontVariations: const [FontVariation.weight(600)],
          letterSpacing: -.5,
          height: 1.14,
        ),
        iconTheme: IconThemeData(color: colors.primary, size: 22),
        toolbarHeight: preferredSize.height,
        centerTitle: true,
        backgroundColor:
            scaffold.widget.backgroundColor ?? theme.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
    );
  }
}
