
import 'dart:async';
import 'dart:convert';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

class MqttService {
  late MqttServerClient client;

  bool isConnected = false;

  // MQTT Topics
  static const String telemetryTopic =
      'venttwin/device01/telemetry';

  static const String commandTopic =
      'venttwin/device01/command';

  // MQTT Credentials
  static const String username = 'venttwin';
  static const String password = 'VenTwin';

  // Receive sensor data
  final StreamController<Map<String, dynamic>> _dataController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get dataStream =>
      _dataController.stream;

  // =====================================
  // CONNECT TO MQTT BROKER
  // =====================================

  Future<void> connect(String brokerIp) async {
    client = MqttServerClient.withPort(
      brokerIp,
      'VenTwin-Mobile',
      1883,
    );

    client.logging(on: false);

    client.keepAlivePeriod = 20;
    client.autoReconnect = true;

    client.connectionMessage = MqttConnectMessage()
        .withClientIdentifier('VenTwin-Mobile')
        .authenticateAs(username, password)
        .startClean();

    try {
      await client.connect();

      if (client.connectionStatus?.state ==
          MqttConnectionState.connected) {

        isConnected = true;

        print('MQTT Connected Successfully!');
        print('Broker IP: $brokerIp');

        // Subscribe to ESP32 sensor data
        client.subscribe(
          telemetryTopic,
          MqttQos.atMostOnce,
        );

        print('Subscribed to telemetry topic!');

        // Listen for incoming messages
        client.updates?.listen((messages) {

          if (messages.isEmpty) return;

          final message =
              messages[0].payload as MqttPublishMessage;

          final receivedTopic = messages[0].topic;

          if (receivedTopic != telemetryTopic) return;

          final payload =
              MqttPublishPayload.bytesToStringAsString(
            message.payload.message,
          );

          print('Received MQTT Data: $payload');

          try {
            final data =
                jsonDecode(payload) as Map<String, dynamic>;

            _dataController.add(data);

          } catch (e) {
            print('Invalid telemetry JSON: $e');
          }
        });

        // Update connection state
        client.onDisconnected = () {
          isConnected = false;
          print('MQTT Disconnected!');
        };

      } else {
        isConnected = false;
        print('MQTT Connection Failed!');
        print('Status: ${client.connectionStatus}');
      }

    } catch (e) {
      isConnected = false;
      print('MQTT Connection Error: $e');

      client.disconnect();
    }
  }

  // =====================================
  // PUBLISH FAN ON/OFF COMMAND
  // =====================================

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

  // =====================================
  // DISCONNECT
  // =====================================

  void disconnect() {
    isConnected = false;

    if (client.connectionStatus?.state ==
        MqttConnectionState.connected) {
      client.disconnect();
    }

    print('MQTT Disconnected!');
  }

  // =====================================
  // DISPOSE STREAM
  // =====================================

  void dispose() {
    disconnect();
    _dataController.close();
  }
}
