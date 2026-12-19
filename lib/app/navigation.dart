import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const sections = [
  ('Ảnh', Icons.photo_library_outlined, Icons.photo_library),
  (
    'Bộ sưu tập',
    Icons.collections_bookmark_outlined,
    Icons.collections_bookmark,
  ),
  ('Kỷ niệm', Icons.auto_awesome_outlined, Icons.auto_awesome),
  ('Dot', Icons.blur_on, Icons.blur_circular),
  ('Vault', Icons.shield_outlined, Icons.shield),
];

class GlassNavigation extends StatelessWidget {
  final int current;
  final ValueChanged<int> select;
  const GlassNavigation({
    required this.current,
    required this.select,
    super.key,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final accessible =
        MediaQuery.textScalerOf(context).scale(12) > 16 ||
        MediaQuery.sizeOf(context).width < 355;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(34),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1c13132b),
                  blurRadius: 18,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(34),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Material(
                  color: c.surface.withValues(
                    alpha: MediaQuery.highContrastOf(context) ? 1 : .9,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Row(
                      children: [
                        for (int i = 0; i < sections.length; i++)
                          Expanded(
                            child: Semantics(
                              label: sections[i].$1,
                              selected: i == current,
                              button: true,
                              child: Tooltip(
                                message: sections[i].$1,
                                excludeFromSemantics: true,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(28),
                                  onTap: () {
                                    if (i != current) {
                                      HapticFeedback.selectionClick();
                                    }
                                    select(i);
                                  },
                                  child: AnimatedContainer(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 220),
                                    height: accessible ? 50 : 56,
                                    decoration: BoxDecoration(
                                      color: i == current
                                          ? c.primary.withValues(alpha: .13)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(28),
                                    ),
                                    child: ExcludeSemantics(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            i == current
                                                ? sections[i].$3
                                                : sections[i].$2,
                                            size: 23,
                                            color: i == current
                                                ? c.primary
                                                : c.onSurfaceVariant,
                                          ),
                                          if (!accessible)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 2,
                                              ),
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  sections[i].$1,
                                                  maxLines: 1,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: i == current
                                                        ? FontWeight.w700
                                                        : FontWeight.w500,
                                                    color: i == current
                                                        ? c.primary
                                                        : c.onSurfaceVariant,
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
                          ),
                      ],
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
}
