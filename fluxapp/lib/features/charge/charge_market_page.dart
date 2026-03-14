import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/flux_background.dart';

class ChargeMarketPage extends StatefulWidget {
  final bool isActive;

  const ChargeMarketPage({super.key, this.isActive = false});

  @override
  State<ChargeMarketPage> createState() => _ChargeMarketPageState();
}

class _ChargeMarketPageState extends State<ChargeMarketPage> with TickerProviderStateMixin {
  _MarketMetric _metric = _MarketMetric.dcPrice;
  String? _focusedProvider;
  late final AnimationController _dcChartController;
  late final AnimationController _preferenceBarController;

  static const List<int> _dcYears = [2023, 2024, 2025, 2026];
  static const List<_DcProviderSeries> _dcSeries = [
    _DcProviderSeries(
      name: 'Trugo',
      color: Color(0xFF44BCEB),
      dc: [7.99, 11.82, 11.82, 15.36],
    ),
    _DcProviderSeries(
      name: 'ZES',
      color: Color(0xFF7488E6),
      dc: [8.50, 11.99, 12.99, 16.49],
    ),
    _DcProviderSeries(
      name: 'Eşarj',
      color: Color(0xFF4DCFA0),
      dc: [8.00, 10.50, 11.50, 13.50],
    ),
    _DcProviderSeries(
      name: 'Tesla Supercharger',
      color: Color(0xFFD05B66),
      dc: [6.90, 7.50, 8.90, 10.60],
    ),
    _DcProviderSeries(
      name: 'Astor',
      color: Color(0xFF73C152),
      dc: [7.99, 9.50, 10.99, 12.49],
    ),
    _DcProviderSeries(
      name: 'Voltrun',
      color: Color(0xFF8F76DE),
      dc: [7.80, 9.20, 10.49, 12.49],
    ),
    _DcProviderSeries(
      name: 'WAT Mobilite',
      color: Color(0xFF6DB7E2),
      dc: [8.20, 9.90, 10.99, 12.99],
    ),
    _DcProviderSeries(
      name: 'Beefull',
      color: Color(0xFFE39A54),
      dc: [8.10, 9.80, 10.99, 12.99],
    ),
  ];

  static const List<_PreferenceEntry> _preferenceEntries = [
    _PreferenceEntry(
      name: 'Trugo',
      color: Color(0xFF44BCEB),
      marketShare: 27.0,
      strategicPosition: 'Togg etkisiyle toplam tüketimin 1/4\'ünden fazlasını yönetiyor.',
    ),
    _PreferenceEntry(
      name: 'ZES',
      color: Color(0xFF7488E6),
      marketShare: 17.3,
      strategicPosition: 'Soket sayısında lider olsa da tüketimde ikinci.',
    ),
    _PreferenceEntry(
      name: 'Eşarj',
      color: Color(0xFF4DCFA0),
      marketShare: 9.6,
      strategicPosition: 'Ticari filolar ve AVM entegrasyonu ile istikrarlı.',
    ),
    _PreferenceEntry(
      name: 'Astor Şarj',
      color: Color(0xFF73C152),
      marketShare: 6.8,
      strategicPosition: 'Otoyol odaklı büyümesiyle yüksek güç satışı yapıyor.',
    ),
    _PreferenceEntry(
      name: 'WAT Mobilite',
      color: Color(0xFF6DB7E2),
      marketShare: 5.0,
      strategicPosition:
          'Koç Grubu gücüyle otoyol ve şehir içine yayıldı, %5 barajını aştı.',
    ),
    _PreferenceEntry(
      name: 'Tesla Supercharger',
      color: Color(0xFFD05B66),
      marketShare: 4.8,
      strategicPosition:
          'Butik ağ yapısına rağmen Tesla sahiplerinin ana tercihi.',
    ),
    _PreferenceEntry(
      name: 'Voltrun',
      color: Color(0xFF8F76DE),
      marketShare: 3.5,
      strategicPosition:
          'Türkiye\'nin en köklü ağlarından biri, 81 il yayılımı yüksek.',
    ),
    _PreferenceEntry(
      name: 'Shell',
      color: Color(0xFFE0BD56),
      marketShare: 3.2,
      strategicPosition:
          'Akaryakıt istasyonu dönüşümü ile belirli bir kitleyi tutuyor.',
    ),
    _PreferenceEntry(
      name: 'Beefull',
      color: Color(0xFFE39A54),
      marketShare: 2.8,
      strategicPosition: 'Yaşam tarzı ve otel/restoran odaklı noktalarıyla büyüyor.',
    ),
    _PreferenceEntry(
      name: 'Otopriz',
      color: Color(0xFF4865A8),
      marketShare: 1.5,
      strategicPosition: 'Aksa Enerji iştiraki olarak bölgesel ve ticari odaklı.',
    ),
    _PreferenceEntry(
      name: 'Diğer',
      color: Color(0xFF9BA4B4),
      marketShare: 18.5,
      strategicPosition:
          'Geriye kalan 170\'ten fazla küçük/yerel operatörün toplamı.',
    ),
  ];

  void _toggleProviderFocus(String providerName) {
    setState(() {
      _focusedProvider = _focusedProvider == providerName ? null : providerName;
    });
  }

  void _onAnimationTick() {
    if (mounted) {
      setState(() {});
    }
  }

  double get _dcDrawProgress => Curves.easeOutCubic.transform(_dcChartController.value);
  double get _preferenceFillProgress =>
      Curves.easeOutCubic.transform(_preferenceBarController.value);

  void _replayCurrentMetricAnimation() {
    if (_metric == _MarketMetric.dcPrice) {
      _dcChartController
        ..value = 0
        ..forward();
    } else {
      _preferenceBarController
        ..value = 0
        ..forward();
    }
  }

  void _handleMetricChanged(_MarketMetric metric) {
    setState(() {
      _metric = metric;
      _focusedProvider = null;
    });
    if (metric == _MarketMetric.dcPrice) {
      _dcChartController
        ..value = 0
        ..forward();
    } else {
      _preferenceBarController
        ..value = 0
        ..forward();
    }
  }

  @override
  void initState() {
    super.initState();
    _dcChartController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(_onAnimationTick);
    _preferenceBarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..addListener(_onAnimationTick);

    if (widget.isActive) {
      _replayCurrentMetricAnimation();
    }
  }

  @override
  void didUpdateWidget(covariant ChargeMarketPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _replayCurrentMetricAnimation();
    }
  }

  @override
  void dispose() {
    _dcChartController.removeListener(_onAnimationTick);
    _preferenceBarController.removeListener(_onAnimationTick);
    _dcChartController.dispose();
    _preferenceBarController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allValues = _dcSeries.expand((s) => s.dc).toList();
    final min = allValues.reduce((a, b) => a < b ? a : b);
    final max = allValues.reduce((a, b) => a > b ? a : b);
    final yMin = (min - 0.6).clamp(0, double.infinity).toDouble();
    final yMax = (max + 0.6).toDouble();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Şarj Borsası'),
      ),
      body: FluxBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _MarketInfoCard(
              metric: _metric,
              onMetricChanged: _handleMetricChanged,
            ),
            const SizedBox(height: 12),
            if (_metric == _MarketMetric.dcPrice) ...[
              _TrendChartCard(
                years: _dcYears,
                series: _dcSeries
                    .map((s) => _ChartSeries(name: s.name, color: s.color, values: s.dc))
                    .toList(),
                yMin: yMin,
                yMax: yMax,
                title: 'DC Fiyat Trendi (TL/kWh)',
                focusedProviderName: _focusedProvider,
                drawProgress: _dcDrawProgress,
              ),
              const SizedBox(height: 10),
              const _DcChangeBasisNote(),
              const SizedBox(height: 12),
              ..._dcSeries.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PriceTickerCard(
                    provider: s.name,
                    color: s.color,
                    yearlySeries: s.dc,
                    years: _dcYears,
                    isFocused: _focusedProvider == s.name,
                    dimmed: _focusedProvider != null && _focusedProvider != s.name,
                    onTap: () => _toggleProviderFocus(s.name),
                  ),
                ),
              ),
            ] else ...[
              _PreferenceIndexChartCard(
                entries: _preferenceEntries,
                focusedProviderName: _focusedProvider,
                onEntryTap: _toggleProviderFocus,
                fillProgress: _preferenceFillProgress,
              ),
              const SizedBox(height: 10),
              const _PreferenceBasisNote(),
              const SizedBox(height: 12),
              ..._preferenceEntries.map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PreferenceInsightCard(
                    entry: e,
                    isFocused: _focusedProvider == e.name,
                    dimmed: _focusedProvider != null && _focusedProvider != e.name,
                    onTap: () => _toggleProviderFocus(e.name),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PreferenceBasisNote extends StatelessWidget {
  const _PreferenceBasisNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: FluxColors.surface.withOpacity(0.58),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: FluxColors.textSecondary.withOpacity(0.9),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Tercih verileri 2026 başı EPDK şarj tüketim (MWh) ve kullanıcı anketlerinden üretilmiştir.',
              style: TextStyle(
                color: FluxColors.textSecondary.withOpacity(0.92),
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DcChangeBasisNote extends StatelessWidget {
  const _DcChangeBasisNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: FluxColors.surface.withOpacity(0.58),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: FluxColors.textSecondary.withOpacity(0.9),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Aşağıdaki % oranlar 2025 bazına göre son güncel tarifeyi gösterir. Bazı markalarda geçmiş yıllar trend amaçlı normalize edilmiştir.',
              style: TextStyle(
                color: FluxColors.textSecondary.withOpacity(0.92),
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _MarketMetric { preference, dcPrice }

class _DcProviderSeries {
  final String name;
  final Color color;
  final List<double> dc;

  const _DcProviderSeries({
    required this.name,
    required this.color,
    required this.dc,
  });
}

class _PreferenceEntry {
  final String name;
  final Color color;
  final double marketShare;
  final String strategicPosition;

  const _PreferenceEntry({
    required this.name,
    required this.color,
    required this.marketShare,
    required this.strategicPosition,
  });
}

class _MarketInfoCard extends StatelessWidget {
  final _MarketMetric metric;
  final ValueChanged<_MarketMetric> onMetricChanged;

  const _MarketInfoCard({
    required this.metric,
    required this.onMetricChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            FluxColors.chatAccent.withOpacity(0.18),
            FluxColors.primaryAction.withOpacity(0.08),
          ],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(CupertinoIcons.chart_bar_alt_fill, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Firmaların yıllık tercih ve fiyat trendlerini inceleyin.',
              style: TextStyle(
                color: FluxColors.textSecondary.withOpacity(0.95),
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          CupertinoSlidingSegmentedControl<_MarketMetric>(
            groupValue: metric,
            backgroundColor: Colors.white.withOpacity(0.08),
            thumbColor: FluxColors.primaryAction.withOpacity(0.9),
            children: const {
              _MarketMetric.preference: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text('Tercih', style: TextStyle(fontSize: 11.5, color: Colors.white)),
              ),
              _MarketMetric.dcPrice: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text('DC Fiyat', style: TextStyle(fontSize: 11.5, color: Colors.white)),
              ),
            },
            onValueChanged: (v) {
              if (v != null) onMetricChanged(v);
            },
          ),
        ],
      ),
    );
  }
}

class _TrendChartCard extends StatelessWidget {
  final List<int> years;
  final List<_ChartSeries> series;
  final double yMin;
  final double yMax;
  final String title;
  final String valueSuffix;
  final String? focusedProviderName;
  final double drawProgress;

  const _TrendChartCard({
    required this.years,
    required this.series,
    required this.yMin,
    required this.yMax,
    required this.title,
    this.valueSuffix = '',
    this.focusedProviderName,
    required this.drawProgress,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: FluxColors.surface.withOpacity(0.74),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: FluxColors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${years.first} - ${years.last}',
                style: TextStyle(
                  color: FluxColors.textSecondary.withOpacity(0.9),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: CustomPaint(
              painter: _TrendChartPainter(
                years: years,
                series: series,
                yMin: yMin,
                yMax: yMax,
                ySuffix: valueSuffix,
                focusedProviderName: focusedProviderName,
                drawProgress: drawProgress,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: series
                .map(
                  (s) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        s.name,
                        style: TextStyle(
                          color: FluxColors.textSecondary.withOpacity(
                            focusedProviderName == null || focusedProviderName == s.name
                                ? 0.95
                                : 0.45,
                          ),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _ChartSeries {
  final String name;
  final Color color;
  final List<double> values;

  const _ChartSeries({
    required this.name,
    required this.color,
    required this.values,
  });
}

class _TrendChartPainter extends CustomPainter {
  final List<int> years;
  final List<_ChartSeries> series;
  final double yMin;
  final double yMax;
  final String ySuffix;
  final String? focusedProviderName;
  final double drawProgress;

  _TrendChartPainter({
    required this.years,
    required this.series,
    required this.yMin,
    required this.yMax,
    this.ySuffix = '',
    this.focusedProviderName,
    required this.drawProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 34.0;
    const rightPad = 10.0;
    const topPad = 10.0;
    const bottomPad = 28.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    if (chartW <= 0 || chartH <= 0 || years.length < 2) return;

    final grid = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = topPad + chartH * (i / 4);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), grid);
      final value = yMax - (yMax - yMin) * (i / 4);
      final tp = TextPainter(
        text: TextSpan(
          text: '${value.toStringAsFixed(1)}$ySuffix',
          style: TextStyle(
            color: FluxColors.textSecondary.withOpacity(0.78),
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - 6));
    }

    for (int i = 0; i < years.length; i++) {
      final x = leftPad + chartW * (i / (years.length - 1));
      final tp = TextPainter(
        text: TextSpan(
          text: years[i].toString(),
          style: TextStyle(
            color: FluxColors.textSecondary.withOpacity(0.78),
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, topPad + chartH + 8));
    }

    final progress = drawProgress.clamp(0.0, 1.0);
    final fadeProgress =
        Curves.easeOut.transform((progress / 0.42).clamp(0.0, 1.0));
    final lineFade = 0.35 + (0.65 * fadeProgress);
    final orderedSeries = <_ChartSeries>[
      ...series.where((s) => focusedProviderName == null || s.name != focusedProviderName),
      ...series.where((s) => focusedProviderName != null && s.name == focusedProviderName),
    ];
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(leftPad, topPad, chartW * progress, chartH));
    for (final s in orderedSeries) {
      if (s.values.length != years.length) continue;
      final hasFocus = focusedProviderName != null;
      final isFocused = !hasFocus || s.name == focusedProviderName;
      final lineColor =
          s.color.withOpacity((isFocused ? 1.0 : 0.22) * lineFade);
      final line = Paint()
        ..color = lineColor
        ..strokeWidth = isFocused ? 2.8 : 2.0
        ..style = PaintingStyle.stroke;
      final glow = Paint()
        ..color = s.color.withOpacity((isFocused ? 0.28 : 0.06) * lineFade)
        ..strokeWidth = isFocused ? 7 : 4
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

      final path = Path();
      for (int i = 0; i < s.values.length; i++) {
        final x = leftPad + chartW * (i / (years.length - 1));
        final ratio = ((s.values[i] - yMin) / (yMax - yMin)).clamp(0.0, 1.0);
        final y = topPad + chartH * (1 - ratio);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, glow);
      canvas.drawPath(path, line);

      final dot = Paint()..color = lineColor;
      for (int i = 0; i < s.values.length; i++) {
        final x = leftPad + chartW * (i / (years.length - 1));
        final ratio = ((s.values[i] - yMin) / (yMax - yMin)).clamp(0.0, 1.0);
        final y = topPad + chartH * (1 - ratio);
        canvas.drawCircle(Offset(x, y), isFocused ? 3.2 : 2.2, dot);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return oldDelegate.yMin != yMin ||
        oldDelegate.yMax != yMax ||
        oldDelegate.years != years ||
        oldDelegate.series != series ||
        oldDelegate.drawProgress != drawProgress ||
        oldDelegate.focusedProviderName != focusedProviderName;
  }
}

class _PreferenceIndexChartCard extends StatelessWidget {
  final List<_PreferenceEntry> entries;
  final String? focusedProviderName;
  final ValueChanged<String> onEntryTap;
  final double fillProgress;

  const _PreferenceIndexChartCard({
    required this.entries,
    required this.focusedProviderName,
    required this.onEntryTap,
    required this.fillProgress,
  });

  @override
  Widget build(BuildContext context) {
    final sorted = [...entries]..sort((a, b) => b.marketShare.compareTo(a.marketShare));
    final maxShare = sorted.fold<double>(0, (m, e) => e.marketShare > m ? e.marketShare : m);
    final safeFillProgress = fillProgress.clamp(0.0, 1.0);
    const totalAnimMs = 700.0;
    const staggerMs = 65.0;
    final staggerStep = staggerMs / totalAnimMs;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: FluxColors.surface.withOpacity(0.74),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'DC Tercih Edilme (Tüketim Payı, %)',
                style: TextStyle(
                  color: FluxColors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '2026',
                style: TextStyle(
                  color: FluxColors.textSecondary.withOpacity(0.9),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...sorted.asMap().entries.map((entry) {
            final i = entry.key;
            final e = entry.value;
            final isFocused = focusedProviderName == null || focusedProviderName == e.name;
            final dimmed = focusedProviderName != null && focusedProviderName != e.name;
            final rowStart = (i * staggerStep).clamp(0.0, 0.92);
            final rowProgress = Curves.easeOutCubic.transform(
              ((safeFillProgress - rowStart) / (1 - rowStart)).clamp(0.0, 1.0),
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: () => onEntryTap(e.name),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: dimmed ? 0.45 : 1,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 86,
                        child: Text(
                          e.name,
                          style: TextStyle(
                            color: e.color,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 9,
                            color: Colors.white.withOpacity(0.08),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                width: (((e.marketShare / maxShare).clamp(0.0, 1.0)) *
                                        rowProgress) *
                                    (MediaQuery.of(context).size.width - 160),
                                decoration: BoxDecoration(
                                  color: e.color.withOpacity(isFocused ? 0.95 : 0.45),
                                  boxShadow: isFocused
                                      ? [
                                          BoxShadow(
                                            color: e.color.withOpacity(0.35),
                                            blurRadius: 8,
                                            spreadRadius: 0.2,
                                          ),
                                        ]
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '%${e.marketShare.toStringAsFixed(1).replaceAll('.', ',')}',
                        style: TextStyle(
                          color: FluxColors.textSecondary.withOpacity(0.92),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _PreferenceInsightCard extends StatelessWidget {
  final _PreferenceEntry entry;
  final bool isFocused;
  final bool dimmed;
  final VoidCallback onTap;

  const _PreferenceInsightCard({
    required this.entry,
    required this.isFocused,
    required this.dimmed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      opacity: dimmed ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: FluxColors.surface.withOpacity(isFocused ? 0.88 : 0.76),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isFocused
                    ? entry.color.withOpacity(0.52)
                    : Colors.white.withOpacity(0.08),
                width: isFocused ? 1.2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.name,
                        style: TextStyle(
                          color: entry.color,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      'Pay %${entry.marketShare.toStringAsFixed(1).replaceAll('.', ',')}',
                      style: TextStyle(
                        color: FluxColors.textSecondary.withOpacity(0.9),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  entry.strategicPosition,
                  style: TextStyle(
                    color: FluxColors.textSecondary.withOpacity(0.88),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PriceTickerCard extends StatelessWidget {
  final String provider;
  final Color color;
  final List<double> yearlySeries;
  final List<int> years;
  final bool isPercent;
  final bool isFocused;
  final bool dimmed;
  final VoidCallback onTap;

  const _PriceTickerCard({
    required this.provider,
    required this.color,
    required this.yearlySeries,
    required this.years,
    this.isPercent = false,
    required this.isFocused,
    required this.dimmed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final latestPrice = yearlySeries.last;
    final baseIndex = years.indexOf(2025);
    final safeBaseIndex = baseIndex >= 0 ? baseIndex : (years.length >= 2 ? years.length - 2 : 0);
    final basePrice = yearlySeries[safeBaseIndex];
    final diffPct = ((latestPrice - basePrice) / basePrice) * 100;
    final trend = '${diffPct >= 0 ? '+' : ''}${diffPct.toStringAsFixed(1)}%';
    final up = trend.startsWith('+');
    final trendColor = up ? const Color(0xFF64D8B2) : const Color(0xFFFF9C9C);
    final baseLabel = isPercent
        ? '${basePrice.toStringAsFixed(1)}%'
        : basePrice.toStringAsFixed(2);
    final latestLabel = isPercent
        ? '${latestPrice.toStringAsFixed(1)}%'
        : latestPrice.toStringAsFixed(2);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      opacity: dimmed ? 0.52 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: FluxColors.surface.withOpacity(isFocused ? 0.9 : 0.78),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isFocused ? color.withOpacity(0.55) : Colors.white.withOpacity(0.08),
                width: isFocused ? 1.2 : 1,
              ),
              boxShadow: isFocused
                  ? [
                      BoxShadow(
                        color: color.withOpacity(0.2),
                        blurRadius: 10,
                        spreadRadius: 0.2,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    provider,
                    style: TextStyle(
                      color: color,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      baseLabel,
                      style: TextStyle(
                        color: FluxColors.textSecondary.withOpacity(0.9),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: Colors.white.withOpacity(0.06),
                        border: Border.all(color: Colors.white.withOpacity(0.12)),
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 12,
                        color: FluxColors.textSecondary.withOpacity(0.92),
                      ),
                    ),
                    Text(
                      latestLabel,
                      style: TextStyle(
                        color: FluxColors.textSecondary.withOpacity(0.9),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Text(
                  trend,
                  style: TextStyle(
                    color: trendColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
