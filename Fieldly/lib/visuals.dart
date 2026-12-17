import 'package:material_ui/material_ui.dart';

import 'store.dart';

const ink = Color(0xff102e28),
    green = Color(0xff00684e),
    paper = Color(0xfff6f8f5),
    muted = Color(0xff596e67),
    lime = Color(0xffc6f477);
const outcomes = [
  (label: 'Order placed', icon: Icons.shopping_bag_outlined, color: green),
  (
    label: 'No order',
    icon: Icons.remove_shopping_cart_outlined,
    color: Color(0xffa55719),
  ),
  (
    label: 'Follow-up',
    icon: Icons.event_repeat_outlined,
    color: Color(0xff5655ad),
  ),
  (label: 'Shop closed', icon: Icons.lock_outline, color: muted),
];

class ActionBar extends StatelessWidget {
  const ActionBar({
    super.key,
    required this.label,
    required this.icon,
    required this.action,
  });
  final String label;
  final IconData icon;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: FilledButton.icon(
        onPressed: action,
        icon: Icon(icon, size: 24),
        label: Text(label),
      ),
    ),
  );
}

class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.total,
    required this.synced,
    required this.date,
  });
  final int total, synced;
  final DateTime date;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      gradient: const LinearGradient(
        colors: [ink, Color(0xff095a46)],
        end: Alignment.bottomRight,
      ),
    ),
    padding: const EdgeInsets.all(22),
    child: DefaultTextStyle(
      style: const TextStyle(color: Colors.white, fontSize: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            MaterialLocalizations.of(context).formatFullDate(date),
            style: const TextStyle(
              color: Color(0xffd9eae4),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              SizedBox.square(
                dimension: 94,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CircularProgressIndicator(
                        value: total == 0 ? 0 : synced / total,
                        strokeWidth: 8,
                        strokeCap: StrokeCap.round,
                        color: lime,
                        backgroundColor: Colors.white24,
                      ),
                    ),
                    FittedBox(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$total',
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            total == 1 ? 'Visit' : 'Visits',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 26),
              Expanded(
                child: Column(
                  children: [
                    metric(Icons.cloud_done_outlined, 'Synced', synced, lime),
                    const Divider(height: 24, color: Colors.white24),
                    metric(
                      Icons.schedule_rounded,
                      'Pending',
                      total - synced,
                      const Color(0xffffcf87),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  Widget metric(IconData icon, String label, int count, Color color) => Row(
    children: [
      Icon(icon, size: 19, color: color),
      const SizedBox(width: 7),
      Expanded(child: Text(label)),
      Text(
        '$count',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
      ),
    ],
  );
}

class EmptyDay extends StatelessWidget {
  const EmptyDay({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 38),
    child: Column(
      children: [
        SizedBox(
          width: 156,
          height: 118,
          child: CustomPaint(painter: ShopPainter()),
        ),
        SizedBox(height: 18),
        Text(
          'First stop of the day?',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
        SizedBox(height: 7),
        Text(
          'Log a visit, even without signal.',
          style: TextStyle(fontSize: 15, color: muted),
        ),
      ],
    ),
  );
}

class ShopPainter extends CustomPainter {
  const ShopPainter();
  @override
  void paint(Canvas c, Size size) {
    final p = Paint();
    void box(
      double x,
      double y,
      double w,
      double h,
      Color color, [
      double radius = 4,
    ]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(radius),
        ),
        p..color = color,
      );
    }

    c.drawCircle(const Offset(78, 58), 56, p..color = const Color(0xffdfeee4));
    c.drawCircle(const Offset(125, 20), 12, p..color = const Color(0xffffc465));
    box(9, 102, 138, 5, ink);
    box(34, 38, 88, 65, ink);
    box(38, 44, 80, 58, Colors.white);
    box(48, 63, 29, 39, green);
    box(84, 63, 26, 23, const Color(0xffa0dece));
    box(69, 81, 4, 4, lime);
    for (int i = 0; i < 6; i++) {
      final x = 24.0 + i * 18;
      c.drawPath(
        Path()
          ..moveTo(36 + i * 14.0, 27)
          ..lineTo(50 + i * 14.0, 27)
          ..lineTo(x + 18, 46)
          ..arcToPoint(Offset(x, 46), radius: const Radius.circular(9))
          ..close(),
        p..color = i.isEven ? green : lime,
      );
    }
    box(34, 24, 88, 6, ink);
    box(126, 87, 15, 15, green);
    c.drawCircle(const Offset(133, 80), 10, p..color = const Color(0xff83c46d));
  }

  @override
  bool shouldRepaint(ShopPainter oldDelegate) => false;
}

class VisitTile extends StatelessWidget {
  const VisitTile({
    super.key,
    required this.row,
    required this.active,
    required this.open,
  });
  final VisitRow row;
  final bool active;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final outcome = outcomes[row['outcome'] as int];
    final done = row['synced'] != null;
    final status = done
        ? 'Synced'
        : active
        ? 'Syncing'
        : row['problem'] != null
        ? 'Check visit'
        : row['attempts'] != 0
        ? 'Will retry'
        : 'Pending';
    final color = done ? green : const Color(0xff94530c);
    final time = TimeOfDay.fromDateTime(
      DateTime.fromMillisecondsSinceEpoch(row['created'] as int),
    ).format(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 23,
                  backgroundColor: outcome.color.withValues(alpha: .1),
                  child: Icon(outcome.icon, color: outcome.color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['shop'] as String,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              outcome.label,
                              style: const TextStyle(color: muted),
                            ),
                          ),
                          if (row['attached'] == 1)
                            const Padding(
                              padding: EdgeInsets.only(left: 5),
                              child: Icon(
                                Icons.image_outlined,
                                size: 16,
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      time,
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          done
                              ? Icons.check_circle_outline
                              : active
                              ? Icons.sync
                              : Icons.schedule,
                          size: 15,
                          color: color,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          status,
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
