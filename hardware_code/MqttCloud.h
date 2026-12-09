
#pragma once

#include <WiFi.h>
#include <PubSubClient.h>
#include <cstring>

// =====================================
// MQTT SETTINGS
// =====================================

#define MQTT_PORT 1883

#define MQTT_USERNAME "venttwin"
#define MQTT_PASSWORD "VenTwin"

#define MQTT_TELEMETRY_TOPIC "venttwin/device01/telemetry"
#define MQTT_COMMAND_TOPIC   "venttwin/device01/command"

// =====================================
// RELAY SETTINGS
// =====================================

#define RELAY_PIN 27
#define RELAY_ON HIGH
#define RELAY_OFF LOW

// =====================================
// BROKER SCAN SETTINGS
// =====================================

#define MQTT_SCAN_TIMEOUT_MS 150
#define MQTT_SCAN_MAX_HOSTS 254

namespace VentTwinMQTT {

  // =====================================
  // MQTT CLIENT
  // =====================================

  inline WiFiClient& wifiClient() {
    static WiFiClient client;
    return client;
  }

  inline PubSubClient& client() {
    static PubSubClient mqtt(wifiClient());
    return mqtt;
  }

  inline unsigned long& lastReconnectAttempt() {
    static unsigned long lastAttempt = 0;
    return lastAttempt;
  }

  inline String& ssidStore() {
    static String ssid = "";
    return ssid;
  }

  inline String& passwordStore() {
    static String password = "";
    return password;
  }

  inline IPAddress& brokerIpStore() {
    static IPAddress ip(0, 0, 0, 0);
    return ip;
  }

  inline bool& brokerFoundStore() {
    static bool found = false;
    return found;
  }

  // =====================================
  // REMOTE FAN COMMAND STATE
  // =====================================

  inline bool& remoteCommandReceived() {
    static bool received = false;
    return received;
  }

  inline bool& remoteFanState() {
    static bool state = false;
    return state;
  }

  // =====================================
  // SERIAL INPUT
  // =====================================

  inline String readSerialLine(
    const char* prompt,
    bool maskInput = false
  ) {
    while (Serial.available() > 0) {
      Serial.read();
    }

    Serial.print(prompt);

    String input = "";

    while (true) {
      while (Serial.available() > 0) {

        char c = (char)Serial.read();

        if (c == '\r') {
          continue;
        }

        if (c == '\n') {

          if (maskInput) {
            Serial.println("********");
          } else {
            Serial.println(input);
          }

          input.trim();
          return input;
        }

        input += c;
      }

      delay(10);
    }
  }

  // =====================================
  // MQTT BROKER DISCOVERY
  // =====================================

  inline bool probeMqttBroker(
    const IPAddress& candidateIp,
    uint16_t port,
    uint16_t timeoutMs
  ) {

    WiFiClient probe;

    probe.setTimeout(timeoutMs);

    if (!probe.connect(candidateIp, port, timeoutMs)) {
      return false;
    }

    const char* clientId = "vtwin-probe";
    uint16_t idLen = strlen(clientId);

    uint8_t packet[32];
    size_t idx = 0;

    uint8_t remainingLength = 10 + 2 + idLen;

    packet[idx++] = 0x10;
    packet[idx++] = remainingLength;

    packet[idx++] = 0x00;
    packet[idx++] = 0x04;

    packet[idx++] = 'M';
    packet[idx++] = 'Q';
    packet[idx++] = 'T';
    packet[idx++] = 'T';

    packet[idx++] = 0x04;
    packet[idx++] = 0x02;

    packet[idx++] = 0x00;
    packet[idx++] = 0x0A;

    packet[idx++] = (uint8_t)(idLen >> 8);
    packet[idx++] = (uint8_t)(idLen & 0xFF);

    memcpy(&packet[idx], clientId, idLen);
    idx += idLen;

    probe.write(packet, idx);
    probe.flush();

    unsigned long start = millis();

    while (
      probe.connected() &&
      (millis() - start) < timeoutMs
    ) {

      if (probe.available() >= 2) {

        uint8_t respType = probe.read();
        uint8_t remLen = probe.read();

        bool valid = (respType == 0x20 && remLen >= 2);

        probe.stop();

        return valid;
      }

      delay(5);
    }

    probe.stop();

    return false;
  }

  inline bool discoverMqttBrokerIp(IPAddress& outIp) {

    if (WiFi.status() != WL_CONNECTED) {
      return false;
    }

    IPAddress localIp = WiFi.localIP();
    IPAddress subnet = WiFi.subnetMask();

    uint32_t ipNum = (uint32_t)localIp;
    uint32_t maskNum = (uint32_t)subnet;

    uint32_t networkNum = ipNum & maskNum;
    uint32_t broadcastNum = networkNum | (~maskNum);

    uint32_t netHost = ntohl(networkNum);
    uint32_t bcastHost = ntohl(broadcastNum);
    uint32_t selfHost = ntohl(ipNum);

    if (bcastHost <= netHost + 1) {
      return false;
    }

    uint32_t totalHosts = bcastHost - netHost - 1;

    uint32_t scanLimit =
      totalHosts < MQTT_SCAN_MAX_HOSTS
      ? totalHosts
      : MQTT_SCAN_MAX_HOSTS;

    Serial.printf(
      "Scanning local subnet for MQTT broker on port %u...\n",
      MQTT_PORT
    );

    for (uint32_t offset = 1; offset <= scanLimit; offset++) {

      uint32_t candidateHost = netHost + offset;

      if (candidateHost >= bcastHost) {
        break;
      }

      if (candidateHost == selfHost) {
        continue;
      }

      IPAddress candidateIp(htonl(candidateHost));

      if (
        probeMqttBroker(
          candidateIp,
          MQTT_PORT,
          MQTT_SCAN_TIMEOUT_MS
        )
      ) {

        outIp = candidateIp;

        Serial.print("MQTT broker found at IP: ");
        Serial.println(outIp);

        return true;
      }

      if (offset % 32 == 0) {
        Serial.print(".");
      }
    }

    Serial.println();
    Serial.println("No MQTT broker discovered.");

    return false;
  }

  // =====================================
  // RECEIVE COMMANDS FROM FLUTTER
  // =====================================

  inline void mqttCallback(
    char* topic,
    byte* payload,
    unsigned int length
  ) {

    String receivedTopic = String(topic);
    String message = "";

    for (unsigned int i = 0; i < length; i++) {
      message += (char)payload[i];
    }

    message.trim();
    message.toUpperCase();

    Serial.println();
    Serial.println("========== MQTT COMMAND ==========");

    Serial.print("Topic: ");
    Serial.println(receivedTopic);

    Serial.print("Command: ");
    Serial.println(message);

    if (receivedTopic == MQTT_COMMAND_TOPIC) {

      if (message == "ON") {

        digitalWrite(RELAY_PIN, RELAY_ON);

        remoteFanState() = true;
        remoteCommandReceived() = true;

        Serial.println("Remote command: FAN ON");
        Serial.println("Relay turned ON");

      }

      else if (message == "OFF") {

        digitalWrite(RELAY_PIN, RELAY_OFF);

        remoteFanState() = false;
        remoteCommandReceived() = true;

        Serial.println("Remote command: FAN OFF");
        Serial.println("Relay turned OFF");

      }

      else {

        Serial.println("Unknown MQTT command!");
      }
    }

    Serial.println("==================================");
  }

  // =====================================
  // WIFI AND MQTT SETUP
  // =====================================

  inline void begin() {

    if (!Serial) {
      Serial.begin(115200);
    }

    // Configure relay
    pinMode(RELAY_PIN, OUTPUT);
    digitalWrite(RELAY_PIN, RELAY_OFF);

    // Configure MQTT callback
    client().setCallback(mqttCallback);

    Serial.println();
    Serial.println("=== VentTwin Wi-Fi & MQTT Setup ===");

    ssidStore() = readSerialLine(
      "Enter Wi-Fi SSID: "
    );

    passwordStore() = readSerialLine(
      "Enter Wi-Fi Password: ",
      true
    );

    Serial.print("Connecting to Wi-Fi: ");
    Serial.println(ssidStore());

    WiFi.mode(WIFI_STA);
    WiFi.disconnect(true);

    delay(100);

    WiFi.begin(
      ssidStore().c_str(),
      passwordStore().c_str()
    );

    int attempts = 0;

    while (
      WiFi.status() != WL_CONNECTED &&
      attempts < 30
    ) {

      delay(500);
      Serial.print(".");
      attempts++;
    }

    if (WiFi.status() != WL_CONNECTED) {

      Serial.println();
      Serial.println("Wi-Fi Connection Failed!");

      brokerFoundStore() = false;

      return;
    }

    Serial.println();
    Serial.println("Wi-Fi Connected!");

    Serial.print("Wi-Fi Name: ");
    Serial.println(WiFi.SSID());

    Serial.print("ESP32 IP Address: ");
    Serial.println(WiFi.localIP());

    IPAddress foundIp;

    brokerFoundStore() = discoverMqttBrokerIp(foundIp);

    if (brokerFoundStore()) {

      brokerIpStore() = foundIp;

      client().setServer(
        brokerIpStore(),
        MQTT_PORT
      );

      client().setBufferSize(256);

      client().setCallback(mqttCallback);
    }
  }

  // =====================================
  // MQTT CONNECTION
  // =====================================

  inline void connectIfNeeded() {

    if (
      WiFi.status() != WL_CONNECTED ||
      client().connected()
    ) {
      return;
    }

    if (millis() - lastReconnectAttempt() < 5000) {
      return;
    }

    lastReconnectAttempt() = millis();

    if (!brokerFoundStore()) {

      IPAddress foundIp;

      brokerFoundStore() = discoverMqttBrokerIp(foundIp);

      if (!brokerFoundStore()) {
        return;
      }

      brokerIpStore() = foundIp;

      client().setServer(
        brokerIpStore(),
        MQTT_PORT
      );

      client().setBufferSize(256);
      client().setCallback(mqttCallback);
    }

    Serial.print("Connecting to MQTT broker at ");
    Serial.print(brokerIpStore());
    Serial.print("...");

    String clientId = "VentTwin-ESP32-";

    clientId += String(
      (uint32_t)ESP.getEfuseMac(),
      HEX
    );

    bool connected = client().connect(
      clientId.c_str(),
      MQTT_USERNAME,
      MQTT_PASSWORD
    );

    if (connected) {

      Serial.println(" connected!");

      // Subscribe to Flutter commands
      if (client().subscribe(MQTT_COMMAND_TOPIC)) {

        Serial.println("Subscribed to command topic!");

      } else {

        Serial.println("Command subscription failed!");
      }

    } else {

      Serial.print(" failed, MQTT state = ");
      Serial.println(client().state());

      brokerFoundStore() = false;
    }
  }

  // =====================================
  // MQTT LOOP
  // =====================================

  inline void loop() {

    connectIfNeeded();

    if (client().connected()) {
      client().loop();
    }
  }

  // =====================================
  // PUBLISH SENSOR DATA TO FLUTTER
  // =====================================

  inline bool publishTelemetry(
    float temperature,
    float humidity,
    bool fanOn,
    const char* buttonStatus,
    const char* controlMode
  ) {

    if (!client().connected()) {

      Serial.println(
        "MQTT not connected: telemetry not published"
      );

      return false;
    }

    char payload[256];

    snprintf(
      payload,
      sizeof(payload),

      "{\"temperature\":%.1f,"
      "\"humidity\":%.1f,"
      "\"fan\":\"%s\","
      "\"button\":\"%s\","
      "\"mode\":\"%s\"}",

      temperature,
      humidity,
      fanOn ? "ON" : "OFF",
      buttonStatus,
      controlMode
    );

    bool success = client().publish(
      MQTT_TELEMETRY_TOPIC,
      payload
    );

    if (success) {

      Serial.print("MQTT published: ");
      Serial.println(payload);

    } else {

      Serial.println("MQTT publish failed");
    }

    return success;
  }

} // namespace VentTwinMQTT
