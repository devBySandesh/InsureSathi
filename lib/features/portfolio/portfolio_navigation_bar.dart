import 'dart:math' as math;
import 'dart:ui' show ImageFilter, SemanticsRole, lerpDouble;

import 'package:material_ui/material_ui.dart';

class PortfolioNavigationBar extends StatelessWidget {
  const PortfolioNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  static const destinations = [
    (
      label: 'Upcoming Dues',
      icon: Icons.calendar_today_outlined,
      selectedIcon: Icons.calendar_today,
    ),
    (label: 'Active', icon: Icons.policy_outlined, selectedIcon: Icons.policy),
    (
      label: 'Drafts',
      icon: Icons.edit_note_outlined,
      selectedIcon: Icons.edit_note,
    ),
    (
      label: 'Archived',
      icon: Icons.archive_outlined,
      selectedIcon: Icons.archive,
    ),
  ];

  static final _selectedWeights = [
    for (var selected = 0; selected < destinations.length; selected++)
      [
        for (var index = 0; index < destinations.length; index++)
          index == selected ? 1.0 : 0.0,
      ],
  ];

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    assert(selectedIndex >= 0 && selectedIndex < destinations.length);
    final colors = Theme.of(context).colorScheme;
    const radius = BorderRadius.all(Radius.circular(40));
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x360B1723),
                    blurRadius: 20,
                    offset: Offset(0, 7),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: const Border.fromBorderSide(
                        BorderSide(color: Color(0x40FFFFFF)),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(
                            Colors.black,
                            colors.primary,
                            .25,
                          )!.withValues(alpha: .87),
                          Color.lerp(
                            Colors.black,
                            colors.onSurface,
                            .55,
                          )!.withValues(alpha: .94),
                        ],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Semantics(
                        container: true,
                        explicitChildNodes: true,
                        role: SemanticsRole.tabBar,
                        child: _buildTabs(colors),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabs(ColorScheme colors) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final gap = math.min(6.0, width / 24);
        final available = width - gap * (destinations.length - 1);
        final diameter = math.min(
          available / destinations.length,
          (width * .15).clamp(48.0, 58.0).toDouble(),
        );
        final labelWidth = available - diameter * destinations.length;

        // Animate one shared width allocation so rapid taps cannot overflow the bar.
        return TweenAnimationBuilder<List<double>>(
          tween: _TabWeightsTween(end: _selectedWeights[selectedIndex]),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeInOutCubic,
          builder: (context, weights, _) => Row(
            spacing: gap,
            children: [
              for (var index = 0; index < destinations.length; index++)
                _buildTab(colors, index, diameter, labelWidth, weights[index]),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTab(
    ColorScheme colors,
    int index,
    double diameter,
    double labelWidth,
    double weight,
  ) {
    final destination = destinations[index];
    final selected = index == selectedIndex;
    return SizedBox(
      width: diameter + labelWidth * weight,
      height: diameter,
      child: Semantics(
        container: true,
        role: SemanticsRole.tab,
        label: destination.label,
        selected: selected,
        child: Tooltip(
          message: destination.label,
          excludeFromSemantics: true,
          preferBelow: false,
          child: Material(
            color: colors.inverseSurface.withValues(alpha: .92),
            shape: const StadiumBorder(
              side: BorderSide(color: Color(0x16FFFFFF)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelected(index),
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: diameter,
                      child: Center(
                        child: Container(
                          width: diameter * .76,
                          height: diameter * .76,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: weight),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            selected
                                ? destination.selectedIcon
                                : destination.icon,
                            size: math.min(22.0, diameter * .44),
                            color: Color.lerp(
                              colors.secondary,
                              colors.onPrimary,
                              weight,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (weight > 0 && labelWidth > 0)
                      Expanded(
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: AlignmentDirectional.centerStart,
                            minWidth: labelWidth,
                            maxWidth: labelWidth,
                            child: Opacity(
                              opacity: weight,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 8,
                                ),
                                child: Text(
                                  destination.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.onInverseSurface,
                                    fontFamily: 'Instrument Sans',
                                    fontSize: 14,
                                    fontVariations: const [
                                      FontVariation.weight(600),
                                    ],
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabWeightsTween extends Tween<List<double>> {
  _TabWeightsTween({required List<double> end}) : super(end: end);

  @override
  List<double> lerp(double t) => [
    for (var index = 0; index < end!.length; index++)
      lerpDouble(begin![index], end![index], t)!,
  ];
}
