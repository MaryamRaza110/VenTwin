import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'mqtt_service.dart';

class VenTwinDashboardScreen extends StatefulWidget {
  final MqttService mqtt;

  const VenTwinDashboardScreen({
    super.key,
    required this.mqtt,
  });

  @override
  State<VenTwinDashboardScreen> createState() =>
      _VenTwinDashboardScreenState();
}

class _VenTwinDashboardScreenState
    extends State<VenTwinDashboardScreen>
    with SingleTickerProviderStateMixin {

  late final MqttService _mqtt = widget.mqtt;

  bool _isConnected = false;
  bool _isFanOn = false;
  bool _isConnecting = false;

  bool? _pendingFanState;

  StreamSubscription<Map<String, dynamic>>?
      _telemetrySubscription;

  Timer? _mqttRetryTimer;

  double _temperature = 0.0;
  double _humidity = 0.0;

  String _buttonStatus = 'NOT PRESSED';
  String _controlMode = 'AUTOMATIC';

  late final AnimationController _fanController;

  @override
  void initState() {
    super.initState();

    _fanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    // Listen for incoming MQTT messages.
    _telemetrySubscription =
        _mqtt.dataStream.listen(_handleTelemetry);

    // Connect when Home screen opens.
    _connectMqtt();

    // Retry connection every 5 seconds if disconnected.
    _mqttRetryTimer = Timer.periodic(
      const Duration(seconds: 5),
      (timer) {
        if (!mounted) return;

        if (!_mqtt.isConnected && !_isConnecting) {
          debugPrint(
            'MQTT disconnected. Retrying connection...',
          );
          _connectMqtt();
        } else if (_mqtt.isConnected && !_isConnected) {
          setState(() {
            _isConnected = true;
          });
        }
      },
    );
  }

  // ==========================================
  // MQTT CONNECTION
  // ==========================================

  Future<void> _connectMqtt() async {
    if (_isConnecting || _mqtt.isConnected) return;

    _isConnecting = true;

    try {
      debugPrint('Attempting MQTT connection...');

      final connected = await _mqtt.connect();

      if (!mounted) return;

      setState(() {
        _isConnected = connected;
      });

      if (connected) {
        debugPrint('MQTT connected successfully!');
      } else {
        debugPrint(
          'MQTT connection failed. Will retry in 5 seconds.',
        );
      }
    } catch (e) {
      debugPrint('MQTT Error: $e');

      if (mounted) {
        setState(() {
          _isConnected = false;
        });
      }
    } finally {
      _isConnecting = false;
    }
  }

  // ==========================================
  // RECEIVE TELEMETRY
  // ==========================================

  void _handleTelemetry(Map<String, dynamic> data) {
    if (!mounted) return;

    debugPrint('Dashboard received telemetry: $data');

    final tempValue = data['temperature'];
    final humidityValue = data['humidity'];

    final newTemperature = tempValue is num
        ? tempValue.toDouble()
        : double.tryParse(
            tempValue?.toString() ?? '',
          );

    final newHumidity = humidityValue is num
        ? humidityValue.toDouble()
        : double.tryParse(
            humidityValue?.toString() ?? '',
          );

    final reportedFanOn = data['fan'] == 'ON';

    bool updateFanState = true;

    if (_pendingFanState != null) {
      if (reportedFanOn == _pendingFanState) {
        // ESP32 confirmed the mobile command.
        _pendingFanState = null;
      } else {
        // Ignore outdated fan status.
        updateFanState = false;
      }
    }

    setState(() {
      if (newTemperature != null) {
        _temperature = newTemperature;
      }

      if (newHumidity != null) {
        _humidity = newHumidity;
      }

      if (updateFanState && data.containsKey('fan')) {
        _isFanOn = reportedFanOn;
      }

      _buttonStatus =
          data['button']?.toString() ?? _buttonStatus;

      _controlMode =
          data['mode']?.toString() ?? _controlMode;

      _isConnected = true;
    });

    // Update fan animation.
    // Update fan animation.
if (_isFanOn) {
  _fanController.repeat();
} else {
  _fanController.stop();
  _fanController.reset();
}

// Save the received MQTT telemetry to Supabase.
unawaited(_saveTelemetryToSupabase(data));
  }

  // ==========================================
// SAVE MQTT TELEMETRY TO SUPABASE
// ==========================================

Future<void> _saveTelemetryToSupabase(
  Map<String, dynamic> data,
) async {
  try {
    final supabase = Supabase.instance.client;

    final temperature = data['temperature'];
    final humidity = data['humidity'];

    final tempValue = temperature is num
        ? temperature.toDouble()
        : double.tryParse(temperature?.toString() ?? '');

    final humidityValue = humidity is num
        ? humidity.toDouble()
        : double.tryParse(humidity?.toString() ?? '');

    if (tempValue == null || humidityValue == null) {
      debugPrint(
        'Supabase: Invalid temperature or humidity data.',
      );
      return;
    }

    await supabase.from('ventwin_telemetry').insert({
      'device_id': data['device_id']?.toString() ?? 'device01',
      'temperature': tempValue,
      'humidity': humidityValue,
      'fan': data['fan']?.toString() ?? 'OFF',
      'button': data['button']?.toString() ?? 'UNKNOWN',
      'mode': data['mode']?.toString() ?? 'UNKNOWN',
    });

    debugPrint('Supabase: Telemetry saved successfully!');
  } catch (e) {
    debugPrint('Supabase save error: $e');
  }
}

  // ==========================================
  // FAN CONTROL
  // ==========================================

  void _toggleFan() {
    if (!_isConnected) {
      debugPrint('MQTT is not connected.');
      return;
    }

    final newFanState = !_isFanOn;

    // Wait for ESP32 confirmation.
    _pendingFanState = newFanState;

    // Update dashboard immediately.
    setState(() {
      _isFanOn = newFanState;
    });

    if (newFanState) {
      _fanController.repeat();
    } else {
      _fanController.stop();
      _fanController.reset();
    }

    _mqtt.publishFanCommand(newFanState);

    debugPrint(
      'Command sent: ${newFanState ? 'ON' : 'OFF'}',
    );
  }

  // ==========================================
  // DISPOSE
  // ==========================================

  @override
  void dispose() {
    _mqttRetryTimer?.cancel();
    _telemetrySubscription?.cancel();
    
    _fanController.dispose();

    super.dispose();
  }

  // ==========================================
  // DASHBOARD UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    const navyColor = Color(0xFF0E3460);
    const mutedText = Color(0xFF5D6B7E);
    const greenDot = Color(0xFF158A3E);
    const greenBadgeBg = Color(0xFFDFF3E3);
    const greenStatusCardBg = Color(0xFFE7F5E9);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FE),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _DashboardBackgroundPainter(),
            ),
          ),

          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                16, 10, 16, 16,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 440,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.stretch,
                    children: [

                      // HEADER
                      Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.center,
                        children: [
                          const _MiniBrandMark(size: 62),

                          const SizedBox(width: 10),

                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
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
                                  overflow:
                                      TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(width: 8),

                          GestureDetector(
                            onTap: _connectMqtt,
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: _isConnected
                                    ? greenBadgeBg
                                    : const Color(0xFFFEE2E2),
                                borderRadius:
                                    BorderRadius.circular(24),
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
                                          : const Color(
                                              0xFFDC2626,
                                            ),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    _isConnecting
                                        ? 'Connecting'
                                        : (_isConnected
                                            ? 'Connected'
                                            : 'Offline'),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight:
                                          FontWeight.w500,
                                      color: _isConnected
                                          ? navyColor
                                          : const Color(
                                              0xFF991B1B,
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      // FAN CONTROL CARD
                      Container(
                        padding:
                            const EdgeInsets.fromLTRB(
                          16, 22, 16, 22,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5EEFA)
                              .withValues(alpha: 0.88),
                          borderRadius:
                              BorderRadius.circular(26),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1A3B6E)
                                  .withValues(alpha: 0.06),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 215,
                              child: Center(
                                child: CustomPaint(
                                  size: const Size(310, 210),
                                  painter: _AirflowArcsPainter(
                                    active: _isFanOn,
                                  ),
                                  child: Center(
                                    child: _FanDialWidget(
                                      controller: _fanController,
                                      isFanOn: _isFanOn,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 14),

                            Container(
                              padding:
                                  const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: _isFanOn
                                    ? const Color(0xFFD6EEDB)
                                    : const Color(0xFFE2E8F0),
                                borderRadius:
                                    BorderRadius.circular(24),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: _isFanOn
                                          ? greenDot
                                          : const Color(
                                              0xFF64748B,
                                            ),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    _isFanOn
                                        ? 'Fan is ON'
                                        : 'Fan is OFF',
                                    style: const TextStyle(
                                      fontSize: 21,
                                      fontWeight:
                                          FontWeight.w600,
                                      color: navyColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 16),

                            SizedBox(
                              width: double.infinity,
                              height: 58,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius:
                                      BorderRadius.circular(29),
                                  gradient:
                                      const LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    colors: [
                                      Color(0xFF2858B8),
                                      Color(0xFF3E7BF0),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          const Color(0xFF2858B8)
                                              .withValues(
                                                  alpha: 0.28),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton(
                                  onPressed: _isConnected
                                      ? _toggleFan
                                      : null,
                                  style:
                                      ElevatedButton.styleFrom(
                                    backgroundColor:
                                        Colors.transparent,
                                    shadowColor:
                                        Colors.transparent,
                                    foregroundColor:
                                        Colors.white,
                                    shape:
                                        RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(
                                              29),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.touch_app,
                                        size: 28,
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        _isFanOn
                                            ? 'TURN OFF'
                                            : 'TURN ON',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight:
                                              FontWeight.w600,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // TEMPERATURE AND HUMIDITY
                      Row(
                        children: [
                          Expanded(
                            child: _MetricCard(
                              leading:
                                  const _ThermometerIcon(),
                              label: 'Temperature',
                              value:
                                  '${_temperature.toStringAsFixed(1)} °C',
                              valueColor: navyColor,
                            ),
                          ),

                          const SizedBox(width: 14),

                          Expanded(
                            child: _MetricCard(
                              leading: const _DropletIcon(),
                              label: 'Humidity',
                              value:
                                  '${_humidity.toStringAsFixed(0)}%',
                              valueColor: navyColor,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // FAN STATUS CARD
                      Container(
                        padding:
                            const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: _isFanOn
                              ? greenStatusCardBg
                              : const Color(0xFFF1F5F9),
                          borderRadius:
                              BorderRadius.circular(22),
                          border: Border.all(
                            color: _isFanOn
                                ? const Color(0xFFD5EAD8)
                                : const Color(0xFFE2E8F0),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1A3B6E)
                                  .withValues(alpha: 0.05),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: _isFanOn
                                    ? const Color(0xFFD8E8FA)
                                    : const Color(0xFFE2E8F0),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.power_settings_new,
                                size: 34,
                                color: _isFanOn
                                    ? const Color(0xFF2858B8)
                                    : const Color(0xFF64748B),
                              ),
                            ),

                            const SizedBox(width: 16),

                            Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Fan Status',
                                  style: TextStyle(
                                    fontSize: 17,
                                    color: mutedText,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _isFanOn ? 'ON' : 'OFF',
                                  style: TextStyle(
                                    fontSize: 30,
                                    fontWeight:
                                        FontWeight.w700,
                                    color: _isFanOn
                                        ? const Color(
                                            0xFF1B8A3E,
                                          )
                                        : const Color(
                                            0xFF64748B,
                                          ),
                                    height: 1.05,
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
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// METRIC CARD
// ==========================================

class _MetricCard extends StatelessWidget {
  const _MetricCard({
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
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 16,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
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
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF5D6B7E),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 27,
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

// ==========================================
// FAN DIAL
// ==========================================

class _FanDialWidget extends StatelessWidget {
  const _FanDialWidget({
    required this.controller,
    required this.isFanOn,
  });

  final AnimationController controller;
  final bool isFanOn;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 204,
      height: 204,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 204,
            height: 204,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isFanOn
                    ? const Color(0xFF1F58B5)
                    : const Color(0xFF94A3B8),
                width: 9,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1A3B6E)
                      .withValues(alpha: 0.10),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
          ),
          RotationTransition(
            turns: controller,
            child: CustomPaint(
              size: const Size(176, 176),
              painter: _FanBladesPainter(
                isFanOn: isFanOn,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FanBladesPainter extends CustomPainter {
  const _FanBladesPainter({
    required this.isFanOn,
  });

  final bool isFanOn;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(
      size.width / 2,
      size.height / 2,
    );

    final r = size.width / 2;

    final bladeColor = isFanOn
        ? const Color(0xFF215AB8)
        : const Color(0xFF7C8DA6);

    final bladePaint = Paint()
      ..color = bladeColor
      ..style = PaintingStyle.fill;

    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i * math.pi / 2 + 0.25);

      final path = Path()
        ..moveTo(0, -r * 0.06)
        ..cubicTo(
          r * 0.12,
          -r * 0.84,
          r * 0.78,
          -r * 0.78,
          r * 0.70,
          -r * 0.14,
        )
        ..cubicTo(
          r * 0.58,
          r * 0.08,
          r * 0.18,
          r * 0.08,
          0,
          0,
        )
        ..close();

      canvas.drawPath(path, bladePaint);
      canvas.restore();
    }

    canvas.drawCircle(center, r * 0.15, bladePaint);

    canvas.drawCircle(
      center,
      r * 0.06,
      Paint()..color = const Color(0xFFE5EEFA),
    );
  }

  @override
  bool shouldRepaint(
    covariant _FanBladesPainter oldDelegate,
  ) {
    return oldDelegate.isFanOn != isFanOn;
  }
}

// ==========================================
// AIRFLOW ARCS
// ==========================================

class _AirflowArcsPainter extends CustomPainter {
  const _AirflowArcsPainter({
    required this.active,
  });

  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = active
          ? const Color(0xFF9EC2F5)
              .withValues(alpha: 0.75)
          : const Color(0xFFCBD5E1)
              .withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    final center = Offset(
      size.width / 2,
      size.height / 2,
    );

    for (int i = 0; i < 2; i++) {
      final radius = 124.0 + i * 16.0;

      canvas.drawArc(
        Rect.fromCircle(
          center: center,
          radius: radius,
        ),
        math.pi * 0.82,
        math.pi * 0.36,
        false,
        paint,
      );
    }

    for (int i = 0; i < 2; i++) {
      final radius = 124.0 + i * 16.0;

      canvas.drawArc(
        Rect.fromCircle(
          center: center,
          radius: radius,
        ),
        -math.pi * 0.18,
        math.pi * 0.36,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(
    covariant _AirflowArcsPainter oldDelegate,
  ) {
    return oldDelegate.active != active;
  }
}

// ==========================================
// THERMOMETER ICON
// ==========================================

class _ThermometerIcon extends StatelessWidget {
  const _ThermometerIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 54,
      child: CustomPaint(
        painter: _ThermometerPainter(),
      ),
    );
  }
}

class _ThermometerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const navy = Color(0xFF0E3460);
    const red = Color(0xFFE04848);

    final outlinePaint = Paint()
      ..color = navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;

    final stemRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        w * 0.34,
        h * 0.08,
        w * 0.32,
        h * 0.58,
      ),
      Radius.circular(w * 0.16),
    );

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.74),
      w * 0.30,
      Paint()..color = Colors.white,
    );

    canvas.drawRRect(
      stemRect,
      Paint()..color = Colors.white,
    );

    canvas.drawRRect(stemRect, outlinePaint);

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.74),
      w * 0.30,
      outlinePaint,
    );

    final redPaint = Paint()..color = red;

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.74),
      w * 0.21,
      redPaint,
    );

    canvas.drawRect(
      Rect.fromLTWH(
        w * 0.42,
        h * 0.42,
        w * 0.16,
        h * 0.32,
      ),
      redPaint,
    );
  }

  @override
  bool shouldRepaint(
    covariant CustomPainter oldDelegate,
  ) => false;
}

// ==========================================
// DROPLET ICON
// ==========================================

class _DropletIcon extends StatelessWidget {
  const _DropletIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 38,
      height: 50,
      child: CustomPaint(
        painter: _DropletPainter(),
      ),
    );
  }
}

class _DropletPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final rect = Rect.fromLTWH(0, 0, w, h);

    final dropPath = Path()
      ..moveTo(w * 0.5, h * 0.06)
      ..cubicTo(
        w * 0.88,
        h * 0.46,
        w * 0.94,
        h * 0.88,
        w * 0.5,
        h * 0.94,
      )
      ..cubicTo(
        w * 0.06,
        h * 0.88,
        w * 0.12,
        h * 0.46,
        w * 0.5,
        h * 0.06,
      )
      ..close();

    canvas.drawPath(
      dropPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF4CA3F7),
            Color(0xFF1D6CE0),
          ],
        ).createShader(rect),
    );

    canvas.drawArc(
      Rect.fromLTWH(
        w * 0.24,
        h * 0.46,
        w * 0.28,
        h * 0.34,
      ),
      math.pi * 0.9,
      math.pi * 0.6,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(
    covariant CustomPainter oldDelegate,
  ) => false;
}

// ==========================================
// MINI BRAND MARK
// ==========================================

class _MiniBrandMark extends StatelessWidget {
  const _MiniBrandMark({
    this.size = 62,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.12,
      height: size,
      child: CustomPaint(
        painter: _MiniBrandPainter(),
      ),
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

    final wifiCenter = Offset(
      w * 0.72,
      h * 0.32,
    );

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

    final fanCenter = Offset(
      w * 0.48,
      h * 0.54,
    );

    final fanPaint = Paint()..color = navy;

    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(
        fanCenter.dx,
        fanCenter.dy,
      );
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

    canvas.drawCircle(
      fanCenter,
      w * 0.032,
      fanPaint,
    );

    final leafRect = Rect.fromLTWH(
      w * 0.56,
      h * 0.62,
      w * 0.30,
      h * 0.26,
    );

    canvas.save();

    canvas.translate(
      leafRect.center.dx,
      leafRect.center.dy,
    );

    canvas.rotate(-0.45);

    canvas.translate(
      -leafRect.center.dx,
      -leafRect.center.dy,
    );

    final leafPath = Path()
      ..moveTo(
        leafRect.left,
        leafRect.center.dy,
      )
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

    canvas.drawPath(
      leafPath,
      Paint()..color = green,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(
    covariant CustomPainter oldDelegate,
  ) => false;
}

// ==========================================
// DASHBOARD BACKGROUND
// ==========================================

class _DashboardBackgroundPainter extends CustomPainter {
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

    final wave1 = Path()
      ..moveTo(0, h * 0.78)
      ..cubicTo(
        w * 0.30,
        h * 0.75,
        w * 0.68,
        h * 0.82,
        w,
        h * 0.77,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      wave1,
      Paint()..color = const Color(0xFFD9E8FC),
    );

    final wave2 = Path()
      ..moveTo(0, h * 0.82)
      ..cubicTo(
        w * 0.38,
        h * 0.79,
        w * 0.72,
        h * 0.85,
        w,
        h * 0.81,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      wave2,
      Paint()..color = const Color(0xFFC3DCFA),
    );
  }

  @override
  bool shouldRepaint(
    covariant CustomPainter oldDelegate,
  ) => false;
}
