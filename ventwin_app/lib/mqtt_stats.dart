
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

class MqttService {
  late MqttServerClient client;

  bool isConnected = false;
  bool _clientInitialized = false;

  static const String broker = 'broker.mqtty.com';
  static const int port = 8883;

  static const String clientId = 'ventwin-stats';

  // Enter the credentials from your mqtty VenTwin-Mobile credential.
  static const String username = 'mq-ngtg5ifuzw';
  static const String password = 'VenTwin-Stats';

  static const String telemetryTopic =
      'venttwin/device01/telemetry';

  static const String commandTopic =
      'venttwin/device01/command';

  final StreamController<Map<String, dynamic>> _dataController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get dataStream =>
      _dataController.stream;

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