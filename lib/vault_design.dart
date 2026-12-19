import 'package:flutter/material.dart';

const sea = Color(0xff00878b);
const heading = TextStyle(
  fontSize: 30,
  fontWeight: FontWeight.w800,
  letterSpacing: -.8,
);

class Brand extends StatelessWidget {
  final String section;
  const Brand({super.key, this.section = ''});
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(size: const Size(34, 25), painter: _Mark()),
        const SizedBox(width: 9),
        const Text(
          'KCT Vault',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 19,
            letterSpacing: -.5,
          ),
        ),
        if (section.isNotEmpty)
          Flexible(
            child: Text(
              ' / $section',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    ),
  );
}

class _Mark extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 36, size.height / 26);
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xff00d9db), sea],
      ).createShader(const Rect.fromLTWH(0, 0, 36, 26));
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(10, 0)
        ..lineTo(24, 26)
        ..lineTo(14, 26)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(26, 0)
        ..lineTo(36, 0)
        ..lineTo(24, 23)
        ..lineTo(18.8, 14)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Mark old) => false;
}

class GroupBox extends StatelessWidget {
  final List<Widget> children;
  const GroupBox(this.children, {super.key});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08002339),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTileTheme(
          data: ListTileThemeData(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 3,
            ),
            iconColor: colors.onSurface,
            titleTextStyle: TextStyle(
              color: colors.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            subtitleTextStyle: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          child: Column(
            children: [
              for (int i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 54),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Widget entry(
  IconData icon,
  String text,
  VoidCallback go, {
  String? detail,
  Widget? end,
}) => ListTile(
  leading: Icon(icon),
  title: Text(text),
  subtitle: detail == null ? null : Text(detail),
  trailing: end ?? const Icon(Icons.chevron_right),
  onTap: go,
);
Widget primary(String text, IconData icon, VoidCallback? go) =>
    FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        backgroundColor: sea,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: go,
      icon: Icon(icon),
      label: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
