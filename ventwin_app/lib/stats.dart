import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'mqtt_service.dart';

class StatsScreen extends StatefulWidget {
  final MqttService mqtt;

  const StatsScreen({
    super.key,
    required this.mqtt,
  });

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  bool _isConnected = false;
  int _selectedRangeIndex = 0;

  Timer? _refreshTimer;

  static const _ranges = ['24H', '7D', '30D'];

  late final StreamSubscription<Map<String, dynamic>>
      _mqttSubscription;

  final List<_TelemetrySample> _samples = [];
  final List<_FanEvent> _fanEvents = [];

  bool? _lastFanState;

  @override
void initState() {
  super.initState();

  _isConnected = widget.mqtt.isConnected;

  // Listen to MQTT telemetry.
  _mqttSubscription =
      widget.mqtt.dataStream.listen(_handleTelemetry);

  // Refresh the Stats screen every 10 seconds.
  _refreshTimer = Timer.periodic(
    const Duration(seconds: 10),
    (timer) {
      if (!mounted) return;

      setState(() {
        _isConnected = widget.mqtt.isConnected;
      });
    },
  );
}

  void _handleTelemetry(Map<String, dynamic> data) {
    final temperature =
        double.tryParse(data['temperature']?.toString() ?? '');

    final humidity =
        double.tryParse(data['humidity']?.toString() ?? '');

    final fanValue = data['fan']?.toString().toUpperCase();
    final fanIsOn = fanValue == 'ON' || fanValue == 'TRUE';

    final now = DateTime.now();

    if (temperature != null && humidity != null) {
      _samples.add(
        _TelemetrySample(
          time: now,
          temperature: temperature,
          humidity: humidity,
        ),
      );
    }

    // Record the initial fan state and every subsequent change.
    if (_lastFanState == null || _lastFanState != fanIsOn) {
      _fanEvents.add(
        _FanEvent(
          time: now,
          isOn: fanIsOn,
        ),
      );

      _lastFanState = fanIsOn;
    }

    if (!mounted) return;

    setState(() {
      _isConnected = widget.mqtt.isConnected;
    });
  }

  @override
void dispose() {
  _refreshTimer?.cancel();
  _mqttSubscription.cancel();

  super.dispose();
}

  Duration _runtimeBetween(DateTime start, DateTime end) {
    if (end.isBefore(start)) return Duration.zero;

    bool isOn = false;
    DateTime cursor = start;
    Duration total = Duration.zero;

    for (final event in _fanEvents) {
      if (event.time.isAfter(end)) break;

      if (!event.time.isAfter(start)) {
        isOn = event.isOn;
        continue;
      }

      if (isOn) {
        total += event.time.difference(cursor);
      }

      cursor = event.time;
      isOn = event.isOn;
    }

    if (isOn) {
      total += end.difference(cursor);
    }

    return total;
  }

  String _formatDuration(Duration duration) {
    final totalMinutes = duration.inMinutes;
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;

    if (hours == 0) return '${minutes}m';

    return '${hours}h ${minutes}m';
  }

  String _weekdayLabel(DateTime date) {
    const days = [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];

    return days[date.weekday - 1];
  }

  List<double> _buildAveragePoints(
    List<_TelemetrySample> samples,
    DateTime start,
    DateTime end,
    int bucketCount,
    bool temperature,
  ) {
    final sums = List<double>.filled(bucketCount, 0);
    final counts = List<int>.filled(bucketCount, 0);

    final totalSeconds =
        end.difference(start).inMilliseconds / 1000;

    if (totalSeconds <= 0) {
      return List<double>.filled(bucketCount, 0.5);
    }

    for (final sample in samples) {
      final seconds =
          sample.time.difference(start).inMilliseconds / 1000;

      final index =
          (seconds / totalSeconds * bucketCount).floor();

      if (index < 0 || index >= bucketCount) continue;

      sums[index] += temperature
          ? sample.temperature
          : sample.humidity;

      counts[index]++;
    }

    return List.generate(bucketCount, (index) {
      if (counts[index] == 0) return 0.5;

      final average = sums[index] / counts[index];

      if (temperature) {
        // Temperature chart axis: 25°C to 35°C.
        return ((average - 25) / 10)
            .clamp(0.05, 0.95)
            .toDouble();
      }

      // Humidity chart axis: 50% to 80%.
      return ((average - 50) / 30)
          .clamp(0.05, 0.95)
          .toDouble();
    });
  }

  _StatsRangeData _buildRangeData() {
    final now = DateTime.now();

    final rangeDuration = switch (_selectedRangeIndex) {
      0 => const Duration(hours: 24),
      1 => const Duration(days: 7),
      _ => const Duration(days: 30),
    };

    final start = now.subtract(rangeDuration);

    final rangeSamples = _samples.where((sample) {
      return !sample.time.isBefore(start) &&
          !sample.time.isAfter(now);
    }).toList();

    double averageTemperature = 0;
    double averageHumidity = 0;

    if (rangeSamples.isNotEmpty) {
      averageTemperature = rangeSamples
              .map((sample) => sample.temperature)
              .reduce((a, b) => a + b) /
          rangeSamples.length;

      averageHumidity = rangeSamples
              .map((sample) => sample.humidity)
              .reduce((a, b) => a + b) /
          rangeSamples.length;
    }

    final pointCount = _selectedRangeIndex == 1 ? 7 : 6;

    final tempPoints = _buildAveragePoints(
      rangeSamples,
      start,
      now,
      pointCount,
      true,
    );

    final humidityPoints = _buildAveragePoints(
      rangeSamples,
      start,
      now,
      pointCount,
      false,
    );

    final bucketDuration = Duration(
      milliseconds: rangeDuration.inMilliseconds ~/ 7,
    );

    final barValues = List.generate(7, (index) {
      final bucketStart = start.add(
        Duration(
          milliseconds: bucketDuration.inMilliseconds * index,
        ),
      );

      final bucketEnd = index == 6
          ? now
          : bucketStart.add(bucketDuration);

      final runtime = _runtimeBetween(bucketStart, bucketEnd);

      final possibleMinutes =
          bucketEnd.difference(bucketStart).inMinutes;

      if (possibleMinutes <= 0) return 0.0;

      return (runtime.inMinutes / possibleMinutes)
          .clamp(0.0, 1.0)
          .toDouble();
    });

    final xLabels = switch (_selectedRangeIndex) {
      0 => ['-24h', '-20h', '-16h', '-12h', '-8h', 'Now'],
      1 => List.generate(7, (i) {
          return _weekdayLabel(start.add(Duration(days: i)));
        }),
      _ => ['W1', 'W2', 'W3', 'W4', 'W5', 'Now'],
    };

    final runtimeLabels = switch (_selectedRangeIndex) {
      0 => ['00', '04', '08', '12', '16', '20', 'Now'],
      1 => List.generate(7, (i) {
          return _weekdayLabel(start.add(Duration(days: i)));
        }),
      _ => ['W1', 'W2', 'W3', 'W4', 'W5', 'W6', 'Now'],
    };

    return _StatsRangeData(
      avgTempLabel: rangeSamples.isEmpty
          ? '-- °C'
          : '${averageTemperature.toStringAsFixed(1)} °C',
      avgHumidityLabel: rangeSamples.isEmpty
          ? '--%'
          : '${averageHumidity.toStringAsFixed(0)}%',
      totalRuntimeLabel: _formatDuration(
        _runtimeBetween(start, now),
      ),
      xLabels: xLabels,
      runtimeLabels: runtimeLabels,
      tempPoints: tempPoints,
      humidityPoints: humidityPoints,
      barValues: barValues,
    );
  }

  @override
  Widget build(BuildContext context) {
    const navyColor = Color(0xFF0E3460);
    const mutedText = Color(0xFF5D6B7E);
    const greenDot = Color(0xFF158A3E);
    const greenBadgeBg = Color(0xFFDFF3E3);
    const activeBlue = Color(0xFF2864CC);

    final current = _buildRangeData();

    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FE),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _StatsBackgroundPainter(),
            ),
          ),
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Header
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const _MiniBrandMark(size: 62),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                Text(
                                  'VenTwin',
                                  style: TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w700,
                                    color: navyColor,
                                    height: 1.05,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Smart Ventilation System',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                    color: mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: _isConnected
                                  ? greenBadgeBg
                                  : const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: _isConnected
                                    ? const Color(0xFFC7E7CE)
                                    : const Color(0xFFFECACA),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: _isConnected
                                        ? greenDot
                                        : const Color(0xFFDC2626),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  _isConnected ? 'Connected' : 'Offline',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: _isConnected
                                        ? navyColor
                                        : const Color(0xFF991B1B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 24H / 7D / 30D Selector
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE7EFFA),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: List.generate(_ranges.length, (index) {
                            final isSelected =
                                _selectedRangeIndex == index;

                            return Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedRangeIndex = index;
                                  });
                                },
                                child: AnimatedContainer(
                                  duration:
                                      const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? activeBlue
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(11),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: activeBlue.withValues(
                                                alpha: 0.25,
                                              ),
                                              blurRadius: 8,
                                              offset: const Offset(0, 3),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _ranges[index],
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? Colors.white
                                          : navyColor,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Temperature & Humidity Trends Card
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1A3B6E)
                                  .withValues(alpha: 0.06),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Temperature & Humidity Trends',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: navyColor,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 14,
                              runSpacing: 6,
                              children: [
                                _LegendItem(
                                  color: const Color(0xFFE55353),
                                  label:
                                      'Temperature (Avg: ${current.avgTempLabel})',
                                  textColor: mutedText,
                                ),
                                _LegendItem(
                                  color: const Color(0xFF3A7BE8),
                                  label:
                                      'Humidity (Avg: ${current.avgHumidityLabel})',
                                  textColor: mutedText,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 148,
                              child: Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  // Left Temperature Axis
                                  Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.end,
                                    children: const [
                                      Text(
                                        '35°C',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                      Text(
                                        '30°C',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                      Text(
                                        '25°C',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 8),

                                  // Chart Area + X Labels
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: CustomPaint(
                                            size: Size.infinite,
                                            painter: _TrendsChartPainter(
                                              tempPoints: current.tempPoints,
                                              humidityPoints:
                                                  current.humidityPoints,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: current.xLabels.map(
                                            (label) {
                                              return Text(
                                                label,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: mutedText,
                                                ),
                                              );
                                            },
                                          ).toList(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),

                                  // Right Humidity Axis
                                  Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: const [
                                      Text(
                                        '80%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                      Text(
                                        '65%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                      Text(
                                        '50%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Fan Runtime & Activity Card
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1A3B6E)
                                  .withValues(alpha: 0.06),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Fan Runtime & Activity',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: navyColor,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              height: 152,
                              child: Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.end,
                                    children: const [
                                      Text(
                                        '6h',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                      Text(
                                        '4h',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                      Text(
                                        '2h',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                      Text(
                                        '0h',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: CustomPaint(
                                            size: Size.infinite,
                                            painter:
                                                _RuntimeBarChartPainter(
                                              values: current.barValues,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceAround,
                                          children:
                                              current.runtimeLabels.map(
                                            (label) {
                                              return Text(
                                                label,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: mutedText,
                                                ),
                                              );
                                            },
                                          ).toList(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Bottom Summary Cards
                      Row(
                        children: [
                          Expanded(
                            child: _SummaryStatCard(
                              leading: const _ThermometerIcon(),
                              label: 'Avg Temp',
                              value: current.avgTempLabel,
                              valueColor: navyColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _SummaryStatCard(
                              leading: const _RuntimeTimerIcon(),
                              label: 'Total Runtime',
                              value: current.totalRuntimeLabel,
                              valueColor: navyColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsRangeData {
  const _StatsRangeData({
    required this.avgTempLabel,
    required this.avgHumidityLabel,
    required this.totalRuntimeLabel,
    required this.xLabels,
    required this.runtimeLabels,
    required this.tempPoints,
    required this.humidityPoints,
    required this.barValues,
  });

  final String avgTempLabel;
  final String avgHumidityLabel;
  final String totalRuntimeLabel;
  final List<String> xLabels;
  final List<String> runtimeLabels;
  final List<double> tempPoints;
  final List<double> humidityPoints;
  final List<double> barValues;
}

class _TelemetrySample {
  const _TelemetrySample({
    required this.time,
    required this.temperature,
    required this.humidity,
  });

  final DateTime time;
  final double temperature;
  final double humidity;
}

class _FanEvent {
  const _FanEvent({
    required this.time,
    required this.isOn,
  });

  final DateTime time;
  final bool isOn;
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.textColor,
  });

  final Color color;
  final String label;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            color: textColor,
          ),
        ),
      ],
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.leading,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final Widget leading;
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A3B6E).withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF5D6B7E),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      color: valueColor,
                      height: 1.05,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendsChartPainter extends CustomPainter {
  const _TrendsChartPainter({
    required this.tempPoints,
    required this.humidityPoints,
  });

  final List<double> tempPoints;
  final List<double> humidityPoints;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const red = Color(0xFFE55353);
    const blue = Color(0xFF3A7BE8);

    final gridPaint = Paint()
      ..color = const Color(0xFFE8EEF6)
      ..strokeWidth = 1;

    for (final yRatio in [0.0, 0.5, 1.0]) {
      final y = h * yRatio;
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    Path buildSmoothPath(List<double> pts) {
      if (pts.isEmpty) return Path();

      final offsets = List.generate(pts.length, (i) {
        final dx =
            pts.length == 1 ? w / 2 : (w * i) / (pts.length - 1);

        final dy = h * (1.0 - pts[i].clamp(0.05, 0.95));

        return Offset(dx, dy);
      });

      final path = Path()
        ..moveTo(offsets.first.dx, offsets.first.dy);

      for (int i = 0; i < offsets.length - 1; i++) {
        final p0 = offsets[i];
        final p1 = offsets[i + 1];
        final midX = (p0.dx + p1.dx) / 2;

        path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }

      return path;
    }

    // Temperature area and line.
    final tempLine = buildSmoothPath(tempPoints);

    if (tempPoints.isNotEmpty) {
      final tempArea = Path.from(tempLine)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();

      canvas.drawPath(
        tempArea,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              red.withValues(alpha: 0.16),
              red.withValues(alpha: 0.01),
            ],
          ).createShader(Rect.fromLTWH(0, 0, w, h)),
      );

      canvas.drawPath(
        tempLine,
        Paint()
          ..color = red
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }

    // Humidity line.
    if (humidityPoints.isNotEmpty) {
      final humidityLine = buildSmoothPath(humidityPoints);

      canvas.drawPath(
        humidityLine,
        Paint()
          ..color = blue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrendsChartPainter oldDelegate) {
    return oldDelegate.tempPoints != tempPoints ||
        oldDelegate.humidityPoints != humidityPoints;
  }
}

class _RuntimeBarChartPainter extends CustomPainter {
  const _RuntimeBarChartPainter({required this.values});

  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const barBlue = Color(0xFF2864CC);

    final gridPaint = Paint()
      ..color = const Color(0xFFE8EEF6)
      ..strokeWidth = 1;

    for (int i = 0; i <= 3; i++) {
      final y = (h * i) / 3;
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    if (values.isEmpty) return;

    final slotWidth = w / values.length;
    final barWidth = math.min(28.0, slotWidth * 0.52);

    for (int i = 0; i < values.length; i++) {
      final ratio = values[i].clamp(0.0, 1.0);
      final barHeight = h * ratio;
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = h - barHeight;

      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );

      canvas.drawRRect(rrect, Paint()..color = barBlue);
    }
  }

  @override
  bool shouldRepaint(covariant _RuntimeBarChartPainter oldDelegate) {
    return oldDelegate.values != values;
  }
}

class _ThermometerIcon extends StatelessWidget {
  const _ThermometerIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 46,
      child: CustomPaint(painter: _ThermometerPainter()),
    );
  }
}

class _ThermometerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const red = Color(0xFFE04848);

    final outlinePaint = Paint()
      ..color = red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;

    final stemRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.30, h * 0.08, w * 0.28, h * 0.56),
      Radius.circular(w * 0.14),
    );

    canvas.drawCircle(
      Offset(w * 0.44, h * 0.74),
      w * 0.28,
      Paint()..color = Colors.white,
    );

    canvas.drawRRect(stemRect, Paint()..color = Colors.white);
    canvas.drawRRect(stemRect, outlinePaint);

    canvas.drawCircle(
      Offset(w * 0.44, h * 0.74),
      w * 0.28,
      outlinePaint,
    );

    canvas.drawCircle(
      Offset(w * 0.44, h * 0.74),
      w * 0.18,
      Paint()..color = red,
    );

    canvas.drawRect(
      Rect.fromLTWH(w * 0.38, h * 0.44, w * 0.12, h * 0.30),
      Paint()..color = red,
    );

    final tickPaint = Paint()
      ..color = red
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (final yRatio in [0.22, 0.36, 0.50]) {
      canvas.drawLine(
        Offset(w * 0.68, h * yRatio),
        Offset(w * 0.86, h * yRatio),
        tickPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RuntimeTimerIcon extends StatelessWidget {
  const _RuntimeTimerIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 38,
      height: 44,
      child: CustomPaint(painter: _RuntimeTimerPainter()),
    );
  }
}

class _RuntimeTimerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const blue = Color(0xFF2864CC);

    final center = Offset(w * 0.52, h * 0.56);
    final radius = math.min(w, h) * 0.36;

    // Top crown and button.
    canvas.drawLine(
      Offset(center.dx, center.dy - radius - 2),
      Offset(center.dx, center.dy - radius - 7),
      Paint()
        ..color = blue
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center.dx, center.dy - radius - 8),
          width: 10,
          height: 4,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = blue,
    );

    // Outer circle.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = blue.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill,
    );

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // Clock hands.
    canvas.drawLine(
      center,
      Offset(center.dx, center.dy - radius * 0.55),
      Paint()
        ..color = blue
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawLine(
      center,
      Offset(
        center.dx + radius * 0.45,
        center.dy + radius * 0.15,
      ),
      Paint()
        ..color = blue
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MiniBrandMark extends StatelessWidget {
  const _MiniBrandMark({this.size = 62});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.12,
      height: size,
      child: CustomPaint(painter: _MiniBrandPainter()),
    );
  }
}

class _MiniBrandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const navy = Color(0xFF0E3460);
    const blue = Color(0xFF2D6CE2);
    const green = Color(0xFF6BB13E);

    final w = size.width;
    final h = size.height;

    final wifiCenter = Offset(w * 0.72, h * 0.32);

    final wifiPaint = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.045;

    for (int i = 1; i <= 3; i++) {
      canvas.drawArc(
        Rect.fromCircle(
          center: wifiCenter,
          radius: w * 0.065 * i,
        ),
        -math.pi * 0.42,
        math.pi * 0.48,
        false,
        wifiPaint,
      );
    }

    final housePath = Path()
      ..moveTo(w * 0.63, h * 0.23)
      ..lineTo(w * 0.46, h * 0.11)
      ..lineTo(w * 0.16, h * 0.34)
      ..lineTo(w * 0.22, h * 0.39)
      ..lineTo(w * 0.22, h * 0.76)
      ..quadraticBezierTo(
        w * 0.22,
        h * 0.84,
        w * 0.30,
        h * 0.84,
      )
      ..lineTo(w * 0.68, h * 0.84)
      ..quadraticBezierTo(
        w * 0.76,
        h * 0.84,
        w * 0.76,
        h * 0.76,
      )
      ..lineTo(w * 0.76, h * 0.45);

    canvas.drawPath(
      housePath,
      Paint()
        ..color = navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.055
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final fanCenter = Offset(w * 0.48, h * 0.54);
    final fanPaint = Paint()..color = navy;

    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(fanCenter.dx, fanCenter.dy);
      canvas.rotate(i * math.pi / 2 + 0.25);

      final blade = Path()
        ..moveTo(0, -w * 0.02)
        ..cubicTo(
          w * 0.03,
          -w * 0.15,
          w * 0.14,
          -w * 0.14,
          w * 0.12,
          -w * 0.03,
        )
        ..cubicTo(
          w * 0.10,
          w * 0.02,
          w * 0.03,
          w * 0.02,
          0,
          0,
        )
        ..close();

      canvas.drawPath(blade, fanPaint);
      canvas.restore();
    }

    canvas.drawCircle(fanCenter, w * 0.032, fanPaint);

    final leafRect = Rect.fromLTWH(
      w * 0.56,
      h * 0.62,
      w * 0.30,
      h * 0.26,
    );

    canvas.save();
    canvas.translate(leafRect.center.dx, leafRect.center.dy);
    canvas.rotate(-0.45);
    canvas.translate(-leafRect.center.dx, -leafRect.center.dy);

    final leafPath = Path()
      ..moveTo(leafRect.left, leafRect.center.dy)
      ..quadraticBezierTo(
        leafRect.center.dx,
        leafRect.top - h * 0.03,
        leafRect.right,
        leafRect.center.dy,
      )
      ..quadraticBezierTo(
        leafRect.center.dx,
        leafRect.bottom + h * 0.03,
        leafRect.left,
        leafRect.center.dy,
      )
      ..close();

    canvas.drawPath(leafPath, Paint()..color = green);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StatsBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topArc = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.52, 0)
      ..cubicTo(
        w * 0.42,
        h * 0.12,
        w * 0.16,
        h * 0.14,
        0,
        h * 0.24,
      )
      ..close();

    canvas.drawPath(
      topArc,
      Paint()..color = const Color(0xFFE7EFFC),
    );

    final bottomWave = Path()
      ..moveTo(0, h * 0.86)
      ..cubicTo(
        w * 0.34,
        h * 0.83,
        w * 0.68,
        h * 0.89,
        w,
        h * 0.85,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      bottomWave,
      Paint()..color = const Color(0xFFDCEAFB),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
