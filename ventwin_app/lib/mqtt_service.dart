
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

class MqttService {
  MqttService({String? clientId})
      : clientId = clientId ?? 'ventwin-app';

  late MqttServerClient client;

  final String clientId;

  bool isConnected = false;
  bool _clientInitialized = false;

  static const String broker = 'broker.mqtty.com';
  static const int port = 8883;


  // Enter the credentials from your mqtty VenTwin-Mobile credential.
  static const String username = 'mq-tpwnny3fdt';
  static const String password = 'VenTwin-Mobile';

  static const String telemetryTopic =
      'venttwin/device01/telemetry';

  static const String commandTopic =
      'venttwin/device01/command';

  static const String settingsTopic =
    'venttwin/device01/settings';

  final StreamController<Map<String, dynamic>> _dataController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get dataStream =>
      _dataController.stream;

  
  // =====================================
// PUBLISH SYSTEM SETTINGS TO ESP32
// =====================================

bool publishSettings({
  required double temperature,
  required int humidity,
}) {
  if (!isConnected ||
      client.connectionStatus?.state !=
          MqttConnectionState.connected) {
    print('Cannot send settings: MQTT not connected.');
    return false;
  }

  if (temperature < 16 ||
      temperature > 40 ||
      humidity < 0 ||
      humidity > 100) {
    print('Invalid system settings.');
    return false;
  }

  final settings = jsonEncode({
    'set_temperature': temperature,
    'set_humidity': humidity,
  });

  final builder = MqttClientPayloadBuilder();
  builder.addString(settings);

  client.publishMessage(
    settingsTopic,
    MqttQos.atLeastOnce,
    builder.payload!,
    retain: true,
  );

  print('System settings published: $settings');

  return true;
}

  // =====================================
// ONE-TIME SETTINGS PUBLISH CONNECTION
// =====================================

static Future<bool> publishSettingsOnce({
  required double temperature,
  required int humidity,
}) async {
  final service = MqttService(
    clientId:
        'ventwin-settings-${DateTime.now().millisecondsSinceEpoch}',
  );

  try {
    final connected = await service.connect();

    if (!connected) {
      print('Could not connect to MQTT to send settings.');
      return false;
    }

    final published = service.publishSettings(
      temperature: temperature,
      humidity: humidity,
    );

    // Allow the MQTT client time to transmit the QoS 1 message.
    await Future.delayed(const Duration(milliseconds: 700));

    return published;
  } catch (e) {
    print('Settings publish error: $e');
    return false;
  } finally {
    service.dispose();
  }
}

  Future<bool> connect() async {
    try {
      client = MqttServerClient.withPort(
        broker,
        clientId,
        port,
      );

      _clientInitialized = true;

      client.logging(on: true);
      client.secure = true;
      client.keepAlivePeriod = 30;
      client.autoReconnect = false;

      client.connectionMessage = MqttConnectMessage()
          .withClientIdentifier(clientId)
          .authenticateAs(username, password)
          .startClean();

      print('Connecting to mqtty cloud...');

      try {
  final addresses = await InternetAddress.lookup(broker);
  print('DNS LOOKUP SUCCESS: $addresses');
} catch (e) {
  print('DNS LOOKUP FAILED: $e');
}

      await client.connect();

      if (client.connectionStatus?.state !=
          MqttConnectionState.connected) {
        isConnected = false;
        print('MQTT connection failed: ${client.connectionStatus}');
        client.disconnect();
        return false;
      }

      isConnected = true;
      print('MQTT connected successfully!');

      client.subscribe(telemetryTopic, MqttQos.atMostOnce);
      print('Subscribed to: $telemetryTopic');

      client.updates?.listen((messages) {
        if (messages.isEmpty) return;

        final receivedMessage = messages[0];
        if (receivedMessage.topic != telemetryTopic) return;

        final message =
            receivedMessage.payload as MqttPublishMessage;

        final payload =
            MqttPublishPayload.bytesToStringAsString(
          message.payload.message,
        );

        print('Received MQTT data: $payload');

        try {
          final decoded = jsonDecode(payload);

          if (decoded is Map<String, dynamic>) {
            _dataController.add(decoded);
          } else {
            print('Telemetry is not a JSON object.');
          }
        } catch (e) {
          print('Invalid telemetry JSON: $e');
        }
      });

      client.onDisconnected = () {
        isConnected = false;
        print('MQTT disconnected!');
      };

      return true;
    } catch (e) {
      isConnected = false;
      print('MQTT connection error: $e');

      if (_clientInitialized) {
        client.disconnect();
      }

      return false;
    }
  }

  void publishFanCommand(bool turnOn) {
    if (!isConnected ||
        client.connectionStatus?.state !=
            MqttConnectionState.connected) {
      print('Cannot send command: MQTT not connected!');
      return;
    }

    final command = turnOn ? 'ON' : 'OFF';

    final builder = MqttClientPayloadBuilder();
    builder.addString(command);

    client.publishMessage(
      commandTopic,
      MqttQos.atLeastOnce,
      builder.payload!,
    );

    print('Fan command sent: $command');
  }

  void disconnect() {
    if (_clientInitialized) {
      client.disconnect();
      isConnected = false;
    }
  }

  void dispose() {
    disconnect();
    _dataController.close();
  }
}