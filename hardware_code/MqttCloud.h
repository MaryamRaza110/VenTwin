#pragma once

#include <WiFi.h>
#include <PubSubClient.h>

// ================================
// EDIT THESE SETTINGS
// ================================

#define WIFI_SSID       "Vodafone-C04259074"
#define WIFI_PASSWORD   "kpJGpKLbF4mJMt39"

#define MQTT_SERVER     "192.168.1.3"
#define MQTT_PORT       1883
#define MQTT_USERNAME   "venttwin"
#define MQTT_PASSWORD   "VenTwin"

#define MQTT_TOPIC      "venttwin/device01/telemetry"

namespace VentTwinMQTT {

  // Function-local static objects avoid requiring C++17 inline variables.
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

  inline void begin() {

  Serial.println();
  Serial.println("Connecting to Wi-Fi...");

  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

  int attempts = 0;

  while (WiFi.status() != WL_CONNECTED && attempts < 30) {
    delay(500);
    Serial.print(".");
    attempts++;
  }

  if (WiFi.status() == WL_CONNECTED) {

    Serial.println();
    Serial.println("Wi-Fi Connected!");

    Serial.print("Wi-Fi Name: ");
    Serial.println(WiFi.SSID());

    Serial.print("ESP32 IP Address: ");
    Serial.println(WiFi.localIP());

  } else {
    Serial.println();
    Serial.println("Wi-Fi Connection Failed!");
  }

  client().setServer(MQTT_SERVER, MQTT_PORT);
  client().setBufferSize(256);
}

  inline void connectIfNeeded() {
    if (WiFi.status() != WL_CONNECTED || client().connected()) {
      return;
    }

    if (millis() - lastReconnectAttempt() < 5000) {
      return;
    }

    lastReconnectAttempt() = millis();

    Serial.print("Connecting to MQTT broker...");

    String clientId = "VentTwin-ESP32-";
    clientId += String((uint32_t)ESP.getEfuseMac(), HEX);

    bool connected;

    if (String(MQTT_USERNAME).length() > 0) {
      connected = client().connect(
        clientId.c_str(),
        MQTT_USERNAME,
        MQTT_PASSWORD
      );
    } else {
      connected = client().connect(clientId.c_str());
    }

    if (connected) {
      Serial.println(" connected!");
    } else {
      Serial.print(" failed, MQTT state = ");
      Serial.println(client().state());
    }
  }

  inline void loop() {
    connectIfNeeded();

    if (client().connected()) {
      client().loop();
    }
  }

  inline bool publishTelemetry(
    float temperature,
    float humidity,
    bool fanOn,
    const char* buttonStatus,
    const char* controlMode
  ) {
    if (!client().connected()) {
      Serial.println("MQTT not connected: telemetry not published");
      return false;
    }

    char payload[256];

    snprintf(
      payload,
      sizeof(payload),
      "{\"temperature\":%.1f,\"humidity\":%.1f,"
      "\"fan\":\"%s\",\"button\":\"%s\",\"mode\":\"%s\"}",
      temperature,
      humidity,
      fanOn ? "ON" : "OFF",
      buttonStatus,
      controlMode
    );

    bool success = client().publish(MQTT_TOPIC, payload);

    if (success) {
      Serial.print("MQTT published: ");
      Serial.println(payload);
    } else {
      Serial.println("MQTT publish failed");
    }

    return success;
  }

} // namespace VentTwinMQTT
