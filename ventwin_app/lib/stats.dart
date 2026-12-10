
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'mqtt_stats.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _TelemetrySample {
  final DateTime time;
  final double temperature;
  final double humidity;
  final bool fanOn;

  const _TelemetrySample({
    required this.time,
    required this.temperature,
    required this.humidity,
    required this.fanOn,
  });
}

class _StatsScreenState extends State<StatsScreen> {
  // Separate Stats MQTT client. Backend settings remain in mqtt_stats.dart.
  late final MqttService _mqtt = MqttService();

  StreamSubscription<Map<String, dynamic>>? _telemetrySubscription;
  Timer? _retryTimer;
  Timer? _refreshTimer;

  bool _isConnected = false;
  bool _isConnecting = false;

  String _temperature = '--';
  String _humidity = '--';

  int _selectedRangeIndex = 0;

  final List<_TelemetrySample> _samples = [];

  final Map<DateTime, Duration> _dailyFanRuntime = {};

  DateTime? _lastTelemetryTime;
  bool _lastFanWasOn = false;

  Duration _totalFanRuntime = Duration.zero;

  static const List<String> _ranges = ['24H', '7D', '30D'];

  static const Color navy = Color(0xFF10294B);
  static const Color blue = Color(0xFF2864E8);
  static const Color coral = Color(0xFFED7777);
  static const Color skyBlue = Color(0xFF65A9E3);

  @override
  void initState() {
    super.initState();

    _telemetrySubscription =
        _mqtt.dataStream.listen(_handleTelemetry);

    _connectMqtt();

    _retryTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        if (!mounted) return;

        if (!_mqtt.isConnected && !_isConnecting) {
          if (_isConnected) {
            setState(() => _isConnected = false);
          }
          _connectMqtt();
        }
      },
    );

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (mounted && _lastFanWasOn) {
          setState(() {});
        }
      },
    );
  }

  Future<void> _connectMqtt() async {
    if (_isConnecting || _mqtt.isConnected) return;

    _isConnecting = true;

    if (mounted) setState(() {});

    try {
      final connected = await _mqtt.connect();

      if (!mounted) return;

      setState(() {
        _isConnected = connected;
      });
    } catch (e) {
      debugPrint('Stats MQTT connection error: $e');

      if (mounted) {
        setState(() {
          _isConnected = false;
        });
      }
    } finally {
      _isConnecting = false;
      if (mounted) setState(() {});
    }
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  void _handleTelemetry(Map<String, dynamic> data) {
    if (!mounted) return;

    final temp = _toDouble(data['temperature']);
    final humidity = _toDouble(data['humidity']);

    final fanValue =
        data['fan']?.toString().trim().toUpperCase() ?? '';

    final fanIsOn = fanValue == 'ON';
    final now = DateTime.now();

    if (temp != null && humidity != null) {
      _samples.add(
        _TelemetrySample(
          time: now,
          temperature: temp,
          humidity: humidity,
          fanOn: fanIsOn,
        ),
      );

      final cutoff = now.subtract(const Duration(days: 30));

      _samples.removeWhere(
        (sample) => sample.time.isBefore(cutoff),
      );
    }

    // Estimate runtime between consecutive telemetry messages.
    // Ignore long gaps to avoid counting disconnected time.
    if (_lastTelemetryTime != null && _lastFanWasOn) {
      final elapsed = now.difference(_lastTelemetryTime!);

      if (elapsed > Duration.zero &&
          elapsed <= const Duration(minutes: 2)) {
        _totalFanRuntime += elapsed;

        final day = _dateOnly(_lastTelemetryTime!);

        _dailyFanRuntime[day] =
            (_dailyFanRuntime[day] ?? Duration.zero) + elapsed;
      }
    }

    _lastFanWasOn = fanIsOn;
    _lastTelemetryTime = now;

    setState(() {
      _isConnected = true;

      _temperature = temp == null
          ? '--'
          : '${temp.toStringAsFixed(1)} °C';

      _humidity = humidity == null
          ? '--'
          : '${humidity.toStringAsFixed(0)}%';
    });

    debugPrint('Stats telemetry: $data');
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _refreshTimer?.cancel();
    _telemetrySubscription?.cancel();
    _mqtt.dispose();
    super.dispose();
  }

  List<_TelemetrySample> get _filteredSamples {
    final duration = switch (_selectedRangeIndex) {
      0 => const Duration(hours: 24),
      1 => const Duration(days: 7),
      _ => const Duration(days: 30),
    };

    final cutoff = DateTime.now().subtract(duration);

    return _samples
        .where((sample) => sample.time.isAfter(cutoff))
        .toList();
  }

  double? get _averageTemperature {
    final values = _filteredSamples
        .map((sample) => sample.temperature)
        .toList();

    if (values.isEmpty) return null;

    return values.reduce((a, b) => a + b) / values.length;
  }

  double? get _averageHumidity {
    final values = _filteredSamples
        .map((sample) => sample.humidity)
        .toList();

    if (values.isEmpty) return null;

    return values.reduce((a, b) => a + b) / values.length;
  }

  Duration get _currentFanRuntime {
    if (_lastFanWasOn && _lastTelemetryTime != null) {
      final elapsed = DateTime.now().difference(_lastTelemetryTime!);

      if (elapsed <= const Duration(minutes: 2)) {
        return _totalFanRuntime + elapsed;
      }
    }

    return _totalFanRuntime;
  }

  String _formatDuration(Duration duration) {
    return '${duration.inHours}h '
        '${duration.inMinutes.remainder(60)}m';
  }

  List<double> get _weeklyRuntimeHours {
    final today = _dateOnly(DateTime.now());

    return List.generate(7, (index) {
      final day = today.subtract(Duration(days: 6 - index));
      final runtime = _dailyFanRuntime[day] ?? Duration.zero;
      return runtime.inSeconds / 3600;
    });
  }

  List<String> get _weeklyLabels {
    final today = _dateOnly(DateTime.now());

    const names = [
      'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
    ];

    return List.generate(7, (index) {
      final day = today.subtract(Duration(days: 6 - index));
      return names[day.weekday - 1];
    });
  }

  // ---------------------------------------------------------
  // HEADER
  // ---------------------------------------------------------

  Widget _header() {
    return Row(
      children: [
        SizedBox(
          width: 118,
          height: 100,
          child: CustomPaint(
            painter: _VenTwinLogoPainter(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'VenTwin',
                  style: TextStyle(
                    color: navy,
                    fontSize: 33,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.2,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              const FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Smart Ventilation System',
                  style: TextStyle(
                    color: Color(0xFF46566B),
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 5),
        _connectionBadge(),
      ],
    );
  }

  Widget _connectionBadge() {
    final color = _isConnected
        ? const Color(0xFF16834B)
        : const Color(0xFFE05252);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: _isConnected
            ? const Color(0xFFE0F8E8)
            : const Color(0xFFFFE9E9),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: color.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            _isConnected ? 'Connected' : 'Offline',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // TIME RANGE SELECTOR
  // ---------------------------------------------------------

  Widget _rangeSelector() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E9F3),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        children: List.generate(_ranges.length, (index) {
          final selected = _selectedRangeIndex == index;

          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _selectedRangeIndex = index;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: selected ? blue : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _ranges[index],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected
                        ? Colors.white
                        : const Color(0xFF59677A),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ---------------------------------------------------------
  // COMMON CARD
  // ---------------------------------------------------------

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(
          color: const Color(0xFFDCE2EA),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A3B6E).withValues(alpha: 0.09),
            blurRadius: 13,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }

  // ---------------------------------------------------------
  // TEMPERATURE AND HUMIDITY CHART
  // ---------------------------------------------------------

  Widget _legendItem(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF536174),
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _trendCard() {
    final samples = _filteredSamples;

    final temperatures = samples
        .map((sample) => sample.temperature)
        .toList();

    final humidities = samples
        .map((sample) => sample.humidity)
        .toList();

    final tempAverage = _averageTemperature;
    final humidityAverage = _averageHumidity;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Temperature & Humidity Trends',
            style: TextStyle(
              color: navy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              _legendItem(
                coral,
                'Temperature (Avg: ${tempAverage == null ? '--' : '${tempAverage.toStringAsFixed(1)} °C'})',
              ),
              _legendItem(
                skyBlue,
                'Humidity (Avg: ${humidityAverage == null ? '--' : '${humidityAverage.toStringAsFixed(0)}%'})',
              ),
            ],
          ),
          const SizedBox(height: 23),
          SizedBox(
            height: 157,
            child: samples.length < 2
                ? const Center(
                    child: Text(
                      'Waiting for device readings...',
                      style: TextStyle(
                        color: Color(0xFF8995A5),
                        fontSize: 12,
                      ),
                    ),
                  )
                : Row(
                    children: [
                      const SizedBox(
                        width: 40,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('35°C', style: _axisStyle),
                            Text('30°C', style: _axisStyle),
                            Text('25°C', style: _axisStyle),
                          ],
                        ),
                      ),
                      Expanded(
                        child: CustomPaint(
                          size: const Size(double.infinity, 150),
                          painter: _CombinedTrendPainter(
                            temperatures: temperatures,
                            humidities: humidities,
                          ),
                        ),
                      ),
                      const SizedBox(
                        width: 39,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('80%', style: _axisStyle),
                            Text('65%', style: _axisStyle),
                            Text('50%', style: _axisStyle),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          if (samples.length >= 2) ...[
            const SizedBox(height: 3),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('00:00', style: _timeStyle),
                Text('04:00', style: _timeStyle),
                Text('08:00', style: _timeStyle),
                Text('12:00', style: _timeStyle),
                Text('16:00', style: _timeStyle),
                Text('20:00', style: _timeStyle),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static const TextStyle _axisStyle = TextStyle(
    color: Color(0xFF536174),
    fontSize: 11,
  );

  static const TextStyle _timeStyle = TextStyle(
    color: Color(0xFF536174),
    fontSize: 10,
  );

  // ---------------------------------------------------------
  // FAN RUNTIME CHART
  // ---------------------------------------------------------

  Widget _fanRuntimeCard() {
    final values = _weeklyRuntimeHours;
    final labels = _weeklyLabels;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Fan Runtime & Activity',
            style: TextStyle(
              color: navy,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 21),
          SizedBox(
            height: 177,
            child: Row(
              children: [
                const SizedBox(
                  width: 34,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('6h', style: _axisStyle),
                      Text('4h', style: _axisStyle),
                      Text('2h', style: _axisStyle),
                      Text('0h', style: _axisStyle),
                    ],
                  ),
                ),
                Expanded(
                  child: CustomPaint(
                    size: const Size(double.infinity, 155),
                    painter: _RuntimeBarPainter(values: values),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: List.generate(7, (index) {
              return Expanded(
                child: Text(
                  labels[index],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF536174),
                    fontSize: 11,
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // BOTTOM SUMMARY CARDS
  // ---------------------------------------------------------

  Widget _summaryCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        constraints: const BoxConstraints(minHeight: 105),
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 15,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(
            color: const Color(0xFFDCE2EA),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1A3B6E).withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: color,
              size: 37,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF536174),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: const TextStyle(
                        color: navy,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // MAIN SCREEN
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final averageTemp = _averageTemperature == null
        ? '--'
        : '${_averageTemperature!.toStringAsFixed(1)} °C';

    final runtime = _formatDuration(_currentFanRuntime);

    return Scaffold(
      backgroundColor: const Color(0xFFF0F6FD),
      body: Stack(
        children: [
          // Soft blue background decoration.
          Positioned.fill(
            child: CustomPaint(
              painter: _BackgroundWavePainter(),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(),

                  const SizedBox(height: 24),

                  _rangeSelector(),

                  const SizedBox(height: 20),

                  _trendCard(),

                  const SizedBox(height: 18),

                  _fanRuntimeCard(),

                  const SizedBox(height: 18),

                  Row(
                    children: [
                      _summaryCard(
                        icon: Icons.thermostat_rounded,
                        label: 'Avg Temp',
                        value: averageTemp,
                        color: coral,
                      ),
                      const SizedBox(width: 12),
                      _summaryCard(
                        icon: Icons.timer_outlined,
                        label: 'Total Runtime',
                        value: runtime,
                        color: blue,
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================
// VENTWIN LOGO
// =============================================================

class _VenTwinLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 118;

    canvas.save();
    canvas.scale(scale);

    final housePaint = Paint()
      ..color = const Color(0xFF10294B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final house = Path()
      ..moveTo(12, 48)
      ..lineTo(52, 16)
      ..lineTo(91, 48)
      ..moveTo(20, 43)
      ..lineTo(20, 85)
      ..quadraticBezierTo(20, 91, 26, 91)
      ..lineTo(83, 91)
      ..quadraticBezierTo(88, 91, 88, 85)
      ..lineTo(88, 55);

    canvas.drawPath(house, housePaint);

    // Fan blades.
    final fanCenter = const Offset(52, 59);

    final bladePaint = Paint()
      ..color = const Color(0xFF10294B)
      ..style = PaintingStyle.fill;

    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(fanCenter.dx, fanCenter.dy);
      canvas.rotate(i * math.pi / 2);

      final blade = Path()
        ..moveTo(0, -3)
        ..cubicTo(-9, -12, -8, -24, 0, -23)
        ..cubicTo(8, -22, 8, -11, 3, -3)
        ..close();

      canvas.drawPath(blade, bladePaint);
      canvas.restore();
    }

    canvas.drawCircle(
      fanCenter,
      5,
      Paint()..color = const Color(0xFF10294B),
    );

    // Green leaf.
    final leafPaint = Paint()
      ..color = const Color(0xFF49AA68)
      ..style = PaintingStyle.fill;

    final leaf = Path()
      ..moveTo(70, 87)
      ..cubicTo(75, 68, 91, 60, 109, 60)
      ..cubicTo(108, 78, 96, 93, 77, 97)
      ..close();

    canvas.drawPath(leaf, leafPaint);

    final leafLine = Paint()
      ..color = const Color(0xFFE7F8E9)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      const Offset(76, 94),
      const Offset(99, 69),
      leafLine,
    );

    // Wi-Fi arcs.
    final wifiPaint = Paint()
      ..color = const Color(0xFF2864E8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      const Rect.fromLTWH(76, 6, 34, 30),
      -math.pi / 2,
      math.pi / 2,
      false,
      wifiPaint,
    );

    canvas.drawArc(
      const Rect.fromLTWH(84, 0, 30, 26),
      -math.pi / 2,
      math.pi / 2,
      false,
      wifiPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VenTwinLogoPainter oldDelegate) => false;
}

// =============================================================
// COMBINED TEMPERATURE + HUMIDITY CHART
// =============================================================

class _CombinedTrendPainter extends CustomPainter {
  final List<double> temperatures;
  final List<double> humidities;

  const _CombinedTrendPainter({
    required this.temperatures,
    required this.humidities,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (temperatures.length < 2 || humidities.length < 2) {
      return;
    }

    const top = 5.0;
    const bottom = 5.0;
    const left = 2.0;
    const right = 2.0;

    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;

    final gridPaint = Paint()
      ..color = const Color(0xFFDCE2EA)
      ..strokeWidth = 1;

    for (int i = 0; i < 3; i++) {
      final y = top + chartHeight * i / 2;

      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
    }

    List<Offset> makePoints(
      List<double> values,
      double min,
      double max,
    ) {
      return List.generate(values.length, (index) {
        final x = left +
            chartWidth * index / (values.length - 1);

        final normalized =
            ((values[index] - min) / (max - min)).clamp(0.0, 1.0);

        final y = top + chartHeight * (1 - normalized);

        return Offset(x, y);
      });
    }

    final tempPoints = makePoints(temperatures, 25, 35);
    final humidityPoints = makePoints(humidities, 50, 80);

    Path smoothPath(List<Offset> points) {
      final path = Path()
        ..moveTo(points.first.dx, points.first.dy);

      for (int i = 0; i < points.length - 1; i++) {
        final current = points[i];
        final next = points[i + 1];
        final middleX = (current.dx + next.dx) / 2;

        path.cubicTo(
          middleX,
          current.dy,
          middleX,
          next.dy,
          next.dx,
          next.dy,
        );
      }

      return path;
    }

    // Temperature fill.
    final tempPath = smoothPath(tempPoints);

    final fillPath = Path.from(tempPath)
      ..lineTo(tempPoints.last.dx, size.height - bottom)
      ..lineTo(tempPoints.first.dx, size.height - bottom)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x33ED7777),
            Color(0x00ED7777),
          ],
        ).createShader(
          Rect.fromLTWH(0, 0, size.width, size.height),
        ),
    );

    // Temperature line.
    canvas.drawPath(
      tempPath,
      Paint()
        ..color = const Color(0xFFED7777)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Humidity line.
    final humidityPath = smoothPath(humidityPoints);

    canvas.drawPath(
      humidityPath,
      Paint()
        ..color = const Color(0xFF65A9E3)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CombinedTrendPainter oldDelegate) {
    return oldDelegate.temperatures != temperatures ||
        oldDelegate.humidities != humidities;
  }
}

// =============================================================
// WEEKLY FAN RUNTIME BAR CHART
// =============================================================

class _RuntimeBarPainter extends CustomPainter {
  final List<double> values;

  const _RuntimeBarPainter({
    required this.values,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const top = 5.0;
    const bottom = 5.0;

    final chartHeight = size.height - top - bottom;
    final chartWidth = size.width;

    final gridPaint = Paint()
      ..color = const Color(0xFFDCE2EA)
      ..strokeWidth = 1;

    for (int i = 0; i < 4; i++) {
      final y = top + chartHeight * i / 3;

      canvas.drawLine(
        Offset(0, y),
        Offset(chartWidth, y),
        gridPaint,
      );
    }

    if (values.isEmpty) return;

    final slotWidth = chartWidth / values.length;
    final barWidth = slotWidth * 0.45;

    for (int i = 0; i < values.length; i++) {
      final value = values[i].clamp(0.0, 6.0);
      final barHeight = chartHeight * value / 6.0;

      final x = slotWidth * i + (slotWidth - barWidth) / 2;
      final y = top + chartHeight - barHeight;

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x,
          y,
          barWidth,
          barHeight,
        ),
        const Radius.circular(7),
      );

      canvas.drawRRect(
        rect,
        Paint()..color = const Color(0xFF2864E8),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RuntimeBarPainter oldDelegate) {
    return oldDelegate.values != values;
  }
}

// =============================================================
// SOFT BLUE BACKGROUND SHAPE
// =============================================================

class _BackgroundWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.83)
      ..cubicTo(
        size.width * 0.25,
        size.height * 0.78,
        size.width * 0.48,
        size.height * 0.91,
        size.width * 0.70,
        size.height * 0.83,
      )
      ..cubicTo(
        size.width * 0.85,
        size.height * 0.78,
        size.width * 0.94,
        size.height * 0.80,
        size.width,
        size.height * 0.82,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      path,
      Paint()..color = const Color(0xFFDCEBFC).withValues(alpha: 0.65),
    );

    final secondPath = Path()
      ..moveTo(0, size.height * 0.90)
      ..cubicTo(
        size.width * 0.30,
        size.height * 0.86,
        size.width * 0.68,
        size.height * 0.96,
        size.width,
        size.height * 0.88,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      secondPath,
      Paint()..color = const Color(0xFFC9DFFC).withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(covariant _BackgroundWavePainter oldDelegate) => false;
}
