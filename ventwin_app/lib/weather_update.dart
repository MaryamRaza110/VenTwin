
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;

final Geocoding _geocoding = Geocoding();

const Color venTwinNavy = Color(0xFF0E3460);
const Color venTwinBlue = Color(0xFF2475B9);
const Color venTwinBackground = Color(0xFFF4F7FB);

class WeatherUpdateScreen extends StatefulWidget {
  final double? indoorTemperature;
  final double? indoorHumidity;
  final double? setTemperature;
  final double? setHumidity;

  const WeatherUpdateScreen({
    super.key,
    this.indoorTemperature,
    this.indoorHumidity,
    this.setTemperature,
    this.setHumidity,
  });

  @override
  State<WeatherUpdateScreen> createState() =>
      _WeatherUpdateScreenState();
}

class _WeatherUpdateScreenState extends State<WeatherUpdateScreen> {
  bool _isLoading = true;
  String? _errorMessage;

  String _cityName = 'Finding your location...';

  Map<String, dynamic>? _currentWeather;
  Map<String, dynamic>? _hourlyWeather;
  Map<String, dynamic>? _dailyWeather;

  @override
  void initState() {
    super.initState();
    _loadWeather();
  }

  // GET PHONE LOCATION AND FETCH WEATHER
  Future<void> _loadWeather() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final serviceEnabled =
          await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw Exception(
          'Please enable your phone location service.',
        );
      }

      LocationPermission permission =
          await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw Exception('Location permission was denied.');
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception(
          'Location permission is permanently denied. '
          'Please enable it in phone settings.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 20),
        ),
      );

      // Get city name from GPS coordinates.
      String city = 'Your Location';

      try {
        final List<Placemark> placemarks =
            await _geocoding.placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );

        if (placemarks.isNotEmpty) {
          final place = placemarks.first;

          city = place.locality ??
              place.subAdministrativeArea ??
              place.administrativeArea ??
              'Your Location';

          if (place.country != null &&
              place.country!.isNotEmpty) {
            city = '$city, ${place.country}';
          }
        }
      } catch (e) {
        debugPrint('Reverse geocoding error: $e');
        city = 'Your Location';
      }

      // Open-Meteo free weather API.
      final url = Uri.https(
        'api.open-meteo.com',
        '/v1/forecast',
        {
          'latitude': position.latitude.toString(),
          'longitude': position.longitude.toString(),
          'current': [
            'temperature_2m',
            'relative_humidity_2m',
            'apparent_temperature',
            'is_day',
            'precipitation',
            'weather_code',
            'wind_speed_10m',
          ].join(','),
          'hourly': [
            'temperature_2m',
            'precipitation_probability',
            'weather_code',
          ].join(','),
          'daily': [
            'weather_code',
            'temperature_2m_max',
            'temperature_2m_min',
            'precipitation_probability_max',
          ].join(','),
          'forecast_days': '7',
          'timezone': 'auto',
          'temperature_unit': 'celsius',
          'wind_speed_unit': 'kmh',
        },
      );

      final response = await http
          .get(url)
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        throw Exception(
          'Weather service error: ${response.statusCode}',
        );
      }

      final data =
          jsonDecode(response.body) as Map<String, dynamic>;

      if (!mounted) return;

      setState(() {
        _cityName = city;
        _currentWeather =
            data['current'] as Map<String, dynamic>;
        _hourlyWeather =
            data['hourly'] as Map<String, dynamic>;
        _dailyWeather =
            data['daily'] as Map<String, dynamic>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst(
          'Exception: ',
          '',
        );
      });
    }
  }

  // WEATHER CONDITION DESCRIPTION
  String _weatherDescription(int code) {
    if (code == 0) return 'Clear Sky';
    if (code == 1) return 'Mainly Clear';
    if (code == 2) return 'Partly Cloudy';
    if (code == 3) return 'Overcast';
    if (code == 45 || code == 48) return 'Foggy';
    if (code >= 51 && code <= 57) return 'Drizzle';
    if (code >= 61 && code <= 67) return 'Rain';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code >= 80 && code <= 82) return 'Rain Showers';
    if (code >= 85 && code <= 86) return 'Snow Showers';
    if (code >= 95) return 'Thunderstorm';

    return 'Cloudy';
  }

  // WEATHER ICON
  IconData _weatherIcon(int code, {bool isDay = true}) {
    if (code == 0) {
      return isDay
          ? Icons.wb_sunny_rounded
          : Icons.nightlight_round;
    }

    if (code == 1 || code == 2) {
      return isDay
          ? Icons.wb_cloudy_rounded
          : Icons.nights_stay_rounded;
    }

    if (code == 3) return Icons.cloud_rounded;

    if (code == 45 || code == 48) {
      return Icons.foggy;
    }

    if (code >= 51 && code <= 67) {
      return Icons.water_drop_rounded;
    }

    if (code >= 71 && code <= 86) {
      return Icons.ac_unit_rounded;
    }

    if (code >= 95) {
      return Icons.thunderstorm_rounded;
    }

    return Icons.cloud_rounded;
  }

  // FAN PREDICTION USING INDOOR SENSOR VALUES
  String get _fanPrediction {
    final temperature = widget.indoorTemperature;
    final humidity = widget.indoorHumidity;

    final tempThreshold = widget.setTemperature;
    final humidityThreshold = widget.setHumidity;

    if (temperature == null && humidity == null) {
      return 'Waiting for indoor readings';
    }

    final tempExceeded =
        temperature != null &&
        tempThreshold != null &&
        temperature >= tempThreshold;

    final humidityExceeded =
        humidity != null &&
        humidityThreshold != null &&
        humidity >= humidityThreshold;

    if (tempExceeded || humidityExceeded) {
      return 'Fan is likely to turn ON';
    }

    final tempSafe = tempThreshold == null ||
        temperature == null ||
        temperature <= tempThreshold - 1;

    final humiditySafe = humidityThreshold == null ||
        humidity == null ||
        humidity <= humidityThreshold - 5;

    if (tempSafe && humiditySafe) {
      return 'Fan is likely to remain OFF';
    }

    return 'Fan may remain in its current state';
  }

  String get _fanDescription {
    if (widget.indoorTemperature == null &&
        widget.indoorHumidity == null) {
      return 'Waiting for indoor sensor data from your VenTwin system.';
    }

    return 'Based on indoor temperature and humidity readings '
        'and the limits saved in your System Setup.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: venTwinBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Weather Update',
          style: TextStyle(
            color: venTwinNavy,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadWeather,
            icon: const Icon(
              Icons.refresh_rounded,
              color: venTwinNavy,
            ),
            tooltip: 'Refresh weather',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: venTwinBlue,
              ),
            )
          : _errorMessage != null
              ? _buildErrorScreen()
              : RefreshIndicator(
                  onRefresh: _loadWeather,
                  color: venTwinBlue,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildFanPrediction(),
                      const SizedBox(height: 12),
                      _buildCurrentWeather(),
                      const SizedBox(height: 15),
                      _buildSectionTitle('Hourly Forecast'),
                      const SizedBox(height: 8),
                      _buildHourlyForecast(),
                      const SizedBox(height: 17),
                      _buildSectionTitle('7-Day Forecast'),
                      const SizedBox(height: 8),
                      _buildWeeklyForecast(),
                      const SizedBox(height: 15),
                      const Center(
                        child: Text(
                          'Weather data by Open-Meteo.com',
                          style: TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildErrorScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 65,
              color: venTwinBlue,
            ),
            const SizedBox(height: 16),
            const Text(
              'Unable to load weather',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: venTwinNavy,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage ?? 'Something went wrong.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadWeather,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: venTwinNavy,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // COMPACT FAN PREDICTION BOX
  Widget _buildFanPrediction() {
    final prediction = _fanPrediction;
    final isOn = prediction.contains('ON');
    final waiting = prediction.contains('Waiting');

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 11,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0E3460),
            Color(0xFF2475B9),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_graph_rounded,
                color: Colors.white,
                size: 19,
              ),
              const SizedBox(width: 7),
              const Text(
                'FAN PREDICTION',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Icon(
                waiting
                    ? Icons.hourglass_empty_rounded
                    : isOn
                        ? Icons.air_rounded
                        : Icons.power_settings_new_rounded,
                color: Colors.white,
                size: 23,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            prediction,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _fanDescription,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Estimated prediction • Not an automatic fan command',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 9,
            ),
          ),
        ],
      ),
    );
  }

  // COMPACT CURRENT WEATHER BOX
  Widget _buildCurrentWeather() {
    final current = _currentWeather!;

    final temperature =
        (current['temperature_2m'] as num).toDouble();

    final feelsLike =
        (current['apparent_temperature'] as num).toDouble();

    final humidity =
        (current['relative_humidity_2m'] as num).toInt();

    final wind =
        (current['wind_speed_10m'] as num).toDouble();

    final rain =
        (current['precipitation'] as num).toDouble();

    final code = (current['weather_code'] as num).toInt();

    final isDay = (current['is_day'] as num).toInt() == 1;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                color: venTwinBlue,
                size: 19,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _cityName,
                  style: const TextStyle(
                    color: venTwinNavy,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const Icon(
                Icons.my_location,
                color: venTwinBlue,
                size: 18,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                _weatherIcon(code, isDay: isDay),
                color: const Color(0xFFE5A33B),
                size: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${temperature.round()}°C',
                      style: const TextStyle(
                        fontSize: 35,
                        fontWeight: FontWeight.bold,
                        color: venTwinNavy,
                      ),
                    ),
                    Text(
                      _weatherDescription(code),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(
            height: 1,
            color: Color(0xFFEEEEEE),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _weatherDetail(
                  Icons.thermostat,
                  'Feels Like',
                  '${feelsLike.round()}°C',
                ),
              ),
              Expanded(
                child: _weatherDetail(
                  Icons.water_drop_outlined,
                  'Humidity',
                  '$humidity%',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _weatherDetail(
                  Icons.air,
                  'Wind Speed',
                  '${wind.round()} km/h',
                ),
              ),
              Expanded(
                child: _weatherDetail(
                  Icons.umbrella_outlined,
                  'Precipitation',
                  '$rain mm',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _weatherDetail(
    IconData icon,
    String title,
    String value,
  ) {
    return Row(
      children: [
        Icon(
          icon,
          color: venTwinBlue,
          size: 20,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  color: venTwinNavy,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: venTwinNavy,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  // COMPACT HOURLY TEMPERATURE GRAPH
  Widget _buildHourlyForecast() {
    final times =
        _hourlyWeather!['time'] as List<dynamic>;

    final temperatures =
        _hourlyWeather!['temperature_2m'] as List<dynamic>;

    final codes =
        _hourlyWeather!['weather_code'] as List<dynamic>;

    final probabilities =
        _hourlyWeather!['precipitation_probability']
            as List<dynamic>;

    final now = DateTime.now();
    final nextHours = <int>[];

    for (int i = 0; i < times.length; i++) {
      final forecastTime =
          DateTime.tryParse(times[i].toString());

      if (forecastTime != null &&
          !forecastTime.isBefore(now)) {
        nextHours.add(i);

        if (nextHours.length == 12) break;
      }
    }

    if (nextHours.isEmpty) {
      return const Text('Hourly forecast is unavailable.');
    }

    final values = nextHours
        .map((i) => (temperatures[i] as num).toDouble())
        .toList();

    final minTemp = values.reduce(math.min);
    final maxTemp = values.reduce(math.max);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.show_chart_rounded,
                color: venTwinBlue,
                size: 19,
              ),
              SizedBox(width: 7),
              Text(
                'Temperature Trend',
                style: TextStyle(
                  color: venTwinNavy,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 115,
            width: double.infinity,
            child: CustomPaint(
              painter: _HourlyGraphPainter(
                temperatures: values,
                minTemperature: minTemp,
                maxTemperature: maxTemp,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: List.generate(nextHours.length, (index) {
              final i = nextHours[index];
              final time = DateTime.parse(times[i].toString());
              final rainChance =
                  (probabilities[i] as num).toInt();

              return Expanded(
                child: Column(
                  children: [
                    Text(
                      index == 0
                          ? 'Now'
                          : '${time.hour.toString().padLeft(2, '0')}:00',
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 9,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Icon(
                      _weatherIcon(
                        (codes[i] as num).toInt(),
                      ),
                      color: const Color(0xFFE5A33B),
                      size: 16,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$rainChance%',
                      style: const TextStyle(
                        color: venTwinBlue,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: 5),
          const Center(
            child: Text(
              'Rain probability',
              style: TextStyle(
                color: Colors.black45,
                fontSize: 9,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 7-DAY FORECAST
  Widget _buildWeeklyForecast() {
    final days =
        _dailyWeather!['time'] as List<dynamic>;

    final codes =
        _dailyWeather!['weather_code'] as List<dynamic>;

    final maxTemps =
        _dailyWeather!['temperature_2m_max']
            as List<dynamic>;

    final minTemps =
        _dailyWeather!['temperature_2m_min']
            as List<dynamic>;

    final rain =
        _dailyWeather!['precipitation_probability_max']
            as List<dynamic>;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: List.generate(days.length, (index) {
          final date =
              DateTime.parse(days[index].toString());

          final dayName = index == 0
              ? 'Today'
              : index == 1
                  ? 'Tomorrow'
                  : const [
                      'Monday',
                      'Tuesday',
                      'Wednesday',
                      'Thursday',
                      'Friday',
                      'Saturday',
                      'Sunday',
                    ][date.weekday - 1];

          final code = (codes[index] as num).toInt();
          final max = (maxTemps[index] as num).round();
          final min = (minTemps[index] as num).round();
          final rainChance = (rain[index] as num).toInt();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        dayName,
                        style: const TextStyle(
                          color: venTwinNavy,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Icon(
                      _weatherIcon(code),
                      color: const Color(0xFFE5A33B),
                      size: 23,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$rainChance%',
                      style: const TextStyle(
                        color: Colors.black45,
                        fontSize: 11,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$max°',
                      style: const TextStyle(
                        color: venTwinNavy,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Text(
                      '$min°',
                      style: const TextStyle(
                        color: Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
              if (index != days.length - 1)
                const Divider(
                  height: 1,
                  color: Color(0xFFEEEEEE),
                ),
            ],
          );
        }),
      ),
    );
  }
}

// HOURLY TEMPERATURE GRAPH PAINTER
class _HourlyGraphPainter extends CustomPainter {
  final List<double> temperatures;
  final double minTemperature;
  final double maxTemperature;

  _HourlyGraphPainter({
    required this.temperatures,
    required this.minTemperature,
    required this.maxTemperature,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (temperatures.isEmpty) return;

    const horizontalPadding = 12.0;
    const verticalPadding = 15.0;

    final chartWidth = size.width - horizontalPadding * 2;
    final chartHeight = size.height - verticalPadding * 2;

    final range = (maxTemperature - minTemperature).abs();
    final safeRange = range < 0.1 ? 1.0 : range;

    final linePaint = Paint()
      ..color = venTwinBlue
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final dotPaint = Paint()
      ..color = venTwinBlue
      ..style = PaintingStyle.fill;

    final gridPaint = Paint()
      ..color = const Color(0xFFEAF0F6)
      ..strokeWidth = 1;

    // Horizontal grid lines.
    for (int i = 0; i < 3; i++) {
      final y = verticalPadding +
          (chartHeight / 2) * i;

      canvas.drawLine(
        Offset(horizontalPadding, y),
        Offset(size.width - horizontalPadding, y),
        gridPaint,
      );
    }

    final points = <Offset>[];

    for (int i = 0; i < temperatures.length; i++) {
      final x = temperatures.length == 1
          ? size.width / 2
          : horizontalPadding +
              (chartWidth * i / (temperatures.length - 1));

      final normalized =
          (temperatures[i] - minTemperature) / safeRange;

      final y = verticalPadding +
          chartHeight -
          (normalized * chartHeight);

      points.add(Offset(x, y));
    }

    final path = Path();
    path.moveTo(points.first.dx, points.first.dy);

    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }

    canvas.drawPath(path, linePaint);

    for (int i = 0; i < points.length; i++) {
      canvas.drawCircle(points[i], 3.5, dotPaint);

      final textPainter = TextPainter(
        text: TextSpan(
          text: '${temperatures[i].round()}°',
          style: const TextStyle(
            color: venTwinNavy,
            fontSize: 9,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      );

      textPainter.layout();

      textPainter.paint(
        canvas,
        Offset(
          points[i].dx - textPainter.width / 2,
          points[i].dy - 17,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(
    covariant _HourlyGraphPainter oldDelegate,
  ) {
    return oldDelegate.temperatures != temperatures ||
        oldDelegate.minTemperature != minTemperature ||
        oldDelegate.maxTemperature != maxTemperature;
  }
}
