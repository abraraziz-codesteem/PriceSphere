import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class PriceHistoryPoint {
  const PriceHistoryPoint({required this.date, required this.price});

  final DateTime date;
  final double price;
}

class ProductPriceHistoryScreen extends StatelessWidget {
  final String productName;
  final double currentPrice;
  final List<PriceHistoryPoint> history;
  final VoidCallback onMarketPricesTap;

  const ProductPriceHistoryScreen({
    super.key,
    required this.productName,
    required this.currentPrice,
    required this.history,
    required this.onMarketPricesTap,
  });

  static const _background = Color(0xFFFCFCFA);
  static const _ink = Color(0xFF14211B);
  static const _green = Color(0xFF168A4A);

  @override
  Widget build(BuildContext context) {
    final points = [...history]..sort((a, b) => a.date.compareTo(b.date));
    final firstPoint = points.isEmpty ? null : points.first;
    final change = firstPoint == null || firstPoint.price == 0
        ? null
        : ((currentPrice - firstPoint.price) / firstPoint.price) * 100;

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.15,
      child: Scaffold(
        backgroundColor: _background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                children: [
                  _topBar(context),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: _tabs(),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _priceSummary(change, firstPoint?.date.year),
                          const SizedBox(height: 12),
                          if (points.isNotEmpty)
                            _historyChart(points)
                          else
                            _emptyHistory(),
                          if (points.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _purchaseHistoryCard(
                              firstPoint: firstPoint!,
                              lastPoint: points.last,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: 1,
          onTap: (index) {
            if (index == 0) {
              Navigator.of(context).popUntil((route) => route.isFirst);
            } else if (index == 1) {
              Navigator.of(context).maybePop();
            } else if (index == 2) {
              Navigator.of(context).pushNamed('/community');
            }
          },
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          elevation: 12,
          selectedItemColor: _green,
          unselectedItemColor: const Color(0xFF2B2B2B),
          selectedFontSize: 12,
          unselectedFontSize: 12,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.signal_cellular_alt_rounded),
              label: 'My Prices',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.people_outline),
              label: 'Community',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.chevron_left, size: 34, color: _ink),
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  productName,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(
            width: 48,
            child: Center(child: Icon(Icons.more_horiz, size: 26, color: _ink)),
          ),
        ],
      ),
    );
  }

  Widget _tabs() {
    Widget tab(String label, {required bool selected, VoidCallback? onTap}) {
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: selected
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF26AA62), Color(0xFF078248)],
                      )
                    : null,
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : _ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1F1),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          tab('My History', selected: true),
          tab('Market Prices', selected: false, onTap: onMarketPricesTap),
        ],
      ),
    );
  }

  Widget _priceSummary(double? change, int? startYear) {
    final changeColor = change == null || change >= 0
        ? const Color(0xFFFF3B40)
        : _green;

    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _currency(currentPrice),
              style: const TextStyle(
                color: Colors.black,
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        if (change != null && startYear != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFFECEC),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  change >= 0
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  color: changeColor,
                  size: 20,
                ),
                const SizedBox(width: 2),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: changeColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'vs. $startYear',
                      style: TextStyle(
                        color: changeColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _historyChart(List<PriceHistoryPoint> points) {
    const chartHeight = 178.0;
    const labelWidth = 44.0;

    final minPrice = points.map((point) => point.price).reduce(math.min);
    final maxPrice = points.map((point) => point.price).reduce(math.max);
    final range = maxPrice - minPrice;
    final step = _niceStep(range == 0 ? maxPrice / 4 : range / 4);
    final axisMin = (minPrice / step).floor() * step;
    var axisMax = (maxPrice / step).ceil() * step;
    if (axisMax <= axisMin) axisMax = axisMin + step; // all prices are equal
    final tickCount = ((axisMax - axisMin) / step).round();
    final ticks = [for (var i = 0; i <= tickCount; i++) axisMin + step * i];

    return Column(
      children: [
        SizedBox(
          height: chartHeight,
          child: Row(
            children: [
              // Price labels, each centred on its gridline.
              SizedBox(
                width: 48,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = 0; i <= tickCount; i++)
                      Positioned(
                        right: 0,
                        top: chartHeight * (tickCount - i) / tickCount - 8,
                        child: Text(
                          _currency(ticks[i]),
                          style: const TextStyle(
                            color: Color(0xFF6D7478),
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CustomPaint(
                  painter: _PriceHistoryChartPainter(
                    points: points.map((point) => point.price).toList(),
                    minPrice: axisMin,
                    maxPrice: axisMax,
                    gridIntervals: tickCount,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        // Each year sits exactly under its point.
        Padding(
          padding: const EdgeInsets.only(left: 56),
          child: LayoutBuilder(
            builder: (context, box) {
              const inset = _PriceHistoryChartPainter.inset;
              final plotWidth = box.maxWidth - inset * 2;
              return SizedBox(
                height: 20,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = 0; i < points.length; i++)
                      Positioned(
                        left: points.length == 1
                            ? (box.maxWidth - labelWidth) / 2
                            : inset +
                                  plotWidth * i / (points.length - 1) -
                                  labelWidth / 2,
                        width: labelWidth,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${points[i].date.month}/${points[i].date.day}',
                            style: const TextStyle(
                              color: Color(0xFF29333A),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _emptyHistory() {
    return Container(
      height: 180,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9E9E5)),
      ),
      child: const Text(
        'No price history available yet',
        style: TextStyle(color: Color(0xFF6D7478), fontSize: 14),
      ),
    );
  }

  Widget _purchaseHistoryCard({
    required PriceHistoryPoint firstPoint,
    required PriceHistoryPoint lastPoint,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEAECE9)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0C000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your recorded prices',
            style: TextStyle(
              color: _ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _priceDate(firstPoint.date, firstPoint.price)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: Color(0xFF9AA5A9),
                  size: 28,
                ),
              ),
              Expanded(child: _priceDate(lastPoint.date, lastPoint.price)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _priceDate(DateTime date, double price) {
    return Column(
      children: [
        Text(
          '${date.month}/${date.day}/${date.year}',
          style: const TextStyle(
            color: Color(0xFF39454B),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          _currency(price),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  double _niceStep(double rawStep) {
    if (rawStep <= 0 || !rawStep.isFinite) return 1;
    final magnitude = math
        .pow(10, (math.log(rawStep) / math.ln10).floor())
        .toDouble();
    final normalized = rawStep / magnitude;
    final nice = normalized <= 1
        ? 1.0
        : normalized <= 1.5
        ? 1.5
        : normalized <= 2.5
        ? 2.5
        : normalized <= 5
        ? 5.0
        : 10.0;
    return nice * magnitude;
  }

  String _currency(double value) => '\$${value.toStringAsFixed(2)}';
}

class _PriceHistoryChartPainter extends CustomPainter {
  final List<double> points;
  final double minPrice;
  final double maxPrice;
  final int gridIntervals;

  /// Space left and right of the plot, shared with the year labels.
  static const double inset = 8;

  const _PriceHistoryChartPainter({
    required this.points,
    required this.minPrice,
    required this.maxPrice,
    required this.gridIntervals,
  });

  static const _green = Color(0xFF159447);

  @override
  void paint(Canvas canvas, Size size) {
    final plotWidth = size.width - (inset * 2);
    final priceRange = maxPrice - minPrice;
    if (points.isEmpty || plotWidth <= 0 || priceRange <= 0) return;

    // One gridline for every price label.
    final lines = gridIntervals < 1 ? 1 : gridIntervals;
    for (var index = 0; index <= lines; index++) {
      final y = size.height * index / lines;
      canvas.drawLine(
        Offset(inset, y),
        Offset(size.width - inset, y),
        Paint()
          ..color = const Color(0xFFE8ECE8)
          ..strokeWidth = 1,
      );
    }

    final coordinates = <Offset>[
      for (var index = 0; index < points.length; index++)
        Offset(
          points.length == 1
              ? size.width / 2
              : inset + plotWidth * index / (points.length - 1),
          size.height - ((points[index] - minPrice) / priceRange) * size.height,
        ),
    ];
    if (points.length == 1) {
      final point = coordinates.single;
      canvas.drawLine(
        Offset(inset, size.height / 2),
        Offset(size.width - inset, size.height / 2),
        Paint()
          ..color = const Color(0xFFE8ECE8)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(point, 7, Paint()..color = Colors.white);
      canvas.drawCircle(
        point,
        7,
        Paint()
          ..color = _green
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
      return;
    }
    final linePath = Path()..moveTo(coordinates.first.dx, coordinates.first.dy);
    for (final point in coordinates.skip(1)) {
      linePath.lineTo(point.dx, point.dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(coordinates.last.dx, size.height)
      ..lineTo(coordinates.first.dx, size.height)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x6685E97F), Color(0x087BEA78)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = _green
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    for (var index = 0; index < coordinates.length; index++) {
      final point = coordinates[index];
      final isLast = index == coordinates.length - 1;
      canvas.drawCircle(
        point,
        isLast ? 7 : 5,
        Paint()..color = isLast ? Colors.white : _green,
      );
      canvas.drawCircle(
        point,
        isLast ? 7 : 5,
        Paint()
          ..color = _green
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PriceHistoryChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.minPrice != minPrice ||
        oldDelegate.maxPrice != maxPrice ||
        oldDelegate.gridIntervals != gridIntervals;
  }
}
