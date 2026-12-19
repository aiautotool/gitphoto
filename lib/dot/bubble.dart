import 'package:flutter/material.dart';

class DotBubble extends StatefulWidget {
  final VoidCallback open;
  const DotBubble({super.key, required this.open});
  @override
  State<DotBubble> createState() => _DotBubbleState();
}

class _DotBubbleState extends State<DotBubble> {
  static const size = 58.0;
  double x = 1, y = .92;
  bool dragging = false;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final w = (bounds.maxWidth - size - 24).clamp(1.0, double.infinity);
      final h = (bounds.maxHeight - size - 24).clamp(1.0, double.infinity);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedPositioned(
            duration: dragging || MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            left: 12 + x * w,
            top: 12 + y * h,
            width: size,
            height: size,
            child: Semantics(
              label: 'Mở trợ lý Dot',
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.open,
                onPanStart: (_) => setState(() => dragging = true),
                onPanUpdate: (d) => setState(() {
                  x = (x + d.delta.dx / w).clamp(0.0, 1.0);
                  y = (y + d.delta.dy / h).clamp(0.0, 1.0);
                }),
                onPanCancel: snap,
                onPanEnd: (_) => snap(),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .8),
                      width: 1.5,
                    ),
                    gradient: const RadialGradient(
                      center: Alignment(-.4, -.65),
                      radius: 1.1,
                      colors: [
                        Color(0xff61fff1),
                        Color(0xff009d99),
                        Color(0xff004c62),
                      ],
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x42002336),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 0; i < 2; i++)
                            Container(
                              width: 5,
                              height: 9,
                              margin: const EdgeInsets.fromLTRB(4, 4, 4, 2),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                        ],
                      ),
                      const ExcludeSemantics(
                        child: Text(
                          'Dot',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            letterSpacing: .3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
  void snap() => setState(() {
    dragging = false;
    x = x < .5 ? 0 : 1;
  });
}
