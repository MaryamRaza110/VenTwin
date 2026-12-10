
#pragma once

#include <Preferences.h>
#include <WebServer.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <PubSubClient.h>
#include <cstring>
#include <time.h>

// =====================================
// MQTT CLOUD SETTINGS
// =====================================

#define MQTT_SERVER "broker.mqtty.com"
#define MQTT_PORT 8883

#define MQTT_USERNAME "mq-apfp64grfm"
#define MQTT_PASSWORD "VenTwin32"

#define MQTT_TELEMETRY_TOPIC "venttwin/device01/telemetry"
#define MQTT_COMMAND_TOPIC   "venttwin/device01/command"

// =====================================
// TLS ROOT CERTIFICATE
// =====================================

static const char ROOT_CA[] PROGMEM = R"EOF(
-----BEGIN CERTIFICATE-----
MIIFazCCA1OgAwIBAgIRAIIQz7DSQONZRGPgu2OCiwAwDQYJKoZIhvcNAQELBQAw
TzELMAkGA1UEBhMCVVMxKTAnBgNVBAoTIEludGVybmV0IFNlY3VyaXR5IFJlc2Vh
cmNoIEdyb3VwMRUwEwYDVQQDEwxJU1JHIFJvb3QgWDEwHhcNMTUwNjA0MTEwNDM4
WhcNMzUwNjA0MTEwNDM4WjBPMQswCQYDVQQGEwJVUzEpMCcGA1UEChMgSW50ZXJu
ZXQgU2VjdXJpdHkgUmVzZWFyY2ggR3JvdXAxFTATBgNVBAMTDElTUkcgUm9vdCBY
MTCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBAK3oJHP0FDfzm54rVygc
h77ct984kIxuPOZXoHj3dcKi/vVqbvYATyjb3miGbESTtrFj/RQSa78f0uoxmyF+
0TM8ukj13Xnfs7j/EvEhmkvBioZxaUpmZmyPfjxwv60pIgbz5MDmgK7iS4+3mX6U
A5/TR5d8mUgjU+g4rk8Kb4Mu0UlXjIB0ttov0DiNewNwIRt18jA8+o+u3dpjq+sW
T8KOEUt+zwvo/7V3LvSye0rgTBIlDHCNAymg4VMk7BPZ7hm/ELNKjD+Jo2FR3qyH
B5T0Y3HsLuJvW5iB4YlcNHlsdu87kGJ55tukmi8mxdAQ4Q7e2RCOFvu396j3x+UC
B5iPNgiV5+I3lg02dZ77DnKxHZu8A/lJBdiB3QW0KtZB6awBdpUKD9jf1b0SHzUv
KBds0pjBqAlkd25HN7rOrFleaJ1/ctaJxQZBKT5ZPt0m9STJEadao0xAH0ahmbWn
OlFuhjuefXKnEgV4We0+UXgVCwOPjdAvBbI+e0ocS3MFEvzG6uBQE3xDk3SzynTn
jh8BCNAw1FtxNrQHusEwMFxIt4I7mKZ9YIqioymCzLq9gwQbooMDQaHWBfEbwrbw
qHyGO0aoSCqI3Haadr8faqU9GY/rOPNk3sgrDQoo//fb4hVC1CLQJ13hef4Y53CI
rU7m2Ys6xt0nUW7/vGT1M0NPAgMBAAGjQjBAMA4GA1UdDwEB/wQEAwIBBjAPBgNV
HRMBAf8EBTADAQH/MB0GA1UdDgQWBBR5tFnme7bl5AFzgAiIyBpY9umbbjANBgkq
hkiG9w0BAQsFAAOCAgEAVR9YqbyyqFDQDLHYGmkgJykIrGF1XIpu+ILlaS/V9lZL
ubhzEFnTIZd+50xx+7LSYK05qAvqFyFWhfFQDlnrzuBZ6brJFe+GnY+EgPbk6ZGQ
3BebYhtF8GaV0nxvwuo77x/Py9auJ/GpsMiu/X1+mvoiBOv/2X/qkSsisRcOj/KK
NFtY2PwByVS5uCbMiogziUwthDyC3+6WVwW6LLv3xLfHTjuCvjHIInNzktHCgKQ5
ORAzI4JMPJ+GslWYHb4phowim57iaztXOoJwTdwJx4nLCgdNbOhdjsnvzqvHu7Ur
TkXWStAmzOVyyghqpZXjFaH3pO3JLF+l+/+sKAIuvtd7u+Nxe5AW0wdeRlN8NwdC
jNPElpzVmbUq4JUagEiuTDkHzsxHpFKVK7q4+63SM1N95R1NbdWhscdCb+ZAJzVc
oyi3B43njTOQ5yOf+1CceWxG1bQVs5ZufpsMljq4Ui0/1lvh+wjChP4kqKOJ2qxq
4RgqsahDYVvTH9w7jXbyLeiNdd8XM2w9U/t7y0Ff/9yi0GE44Za4rF2LN9d11TPA
mRGunUHBcnWEvgJBQl9nJEiU0Zsnvgc/ubhPgXRR4Xq37Z0j4r7g1SgEEzwxA57d
emyPxgcYxn/eR44/KJ4EBs+lVDR3veyJm+kXQ99b21/+jh5Xos1AnX5iItreGCc=
-----END CERTIFICATE-----
)EOF";

// =====================================
// RELAY SETTINGS
// =====================================

#define RELAY_PIN 27
#define RELAY_ON HIGH
#define RELAY_OFF LOW

// =====================================
// CONNECTION SETTINGS
// =====================================

#define MQTT_RECONNECT_INTERVAL 5000
#define WIFI_TIME_WAIT_MS 30000

#define WIFI_RECONNECT_INTERVAL 10000
#define TLS_RETRY_INTERVAL 60000

namespace VentTwinMQTT {

  // =====================================
  // SECURE MQTT CLIENT
  // =====================================

  inline WiFiClientSecure& secureClient() {
    static WiFiClientSecure client;
    return client;
  }

  inline PubSubClient& client() {
    static PubSubClient mqtt(secureClient());
    return mqtt;
  }

  inline unsigned long& lastReconnectAttempt() {
    static unsigned long value = 0;
    return value;
  }

  inline String& ssidStore() {
    static String value = "";
    return value;
  }

  inline String& passwordStore() {
    static String value = "";
    return value;
  }

  inline bool& timeSynced() {
    static bool value = false;
    return value;
  }

  inline unsigned long& lastWiFiReconnectAttempt() {
    static unsigned long value = 0;
    return value;
  }

  inline unsigned long& lastTLSAttempt() {
    static unsigned long value = 0;
    return value;
  }

  // =====================================
  // PROVISIONING WEB SERVER
  // =====================================

  inline WebServer& provisioningServer() {
    static WebServer server(80);
    return server;
  }

  inline bool& provisioningServerStarted() {
    static bool started = false;
    return started;
  }

  // =====================================
  // SAVE AND LOAD WIFI CREDENTIALS
  // =====================================

  inline bool loadWiFiCredentials() {

    Preferences preferences;

    if (!preferences.begin("venttwin", true)) {
      Serial.println("Could not open Wi-Fi storage.");
      return false;
    }

    ssidStore() = preferences.getString("ssid", "");
    passwordStore() = preferences.getString("password", "");

    preferences.end();

    return ssidStore().length() > 0;
  }

  inline bool saveWiFiCredentials() {

    Preferences preferences;

    if (!preferences.begin("venttwin", false)) {
      Serial.println("Failed to open Wi-Fi storage!");
      return false;
    }

    preferences.putString("ssid", ssidStore());
    preferences.putString("password", passwordStore());

    preferences.end();

    Serial.println("Wi-Fi credentials saved in ESP32 memory!");

    return true;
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

      } else if (message == "OFF") {

        digitalWrite(RELAY_PIN, RELAY_OFF);

        remoteFanState() = false;
        remoteCommandReceived() = true;

        Serial.println("Remote command: FAN OFF");
        Serial.println("Relay turned OFF");

      } else {

        Serial.println("Unknown MQTT command!");
      }
    }

    Serial.println("==================================");
  }

  // =====================================
  // RECEIVE WIFI CREDENTIALS FROM FLUTTER
  // =====================================

  inline void handleWiFiConfiguration() {

    WebServer& server = provisioningServer();

    String newSSID = server.arg("ssid");
    String newPassword = server.arg("password");

    newSSID.trim();

    if (newSSID.length() == 0) {
      server.send(
        400,
        "application/json",
        "{\"success\":false,\"message\":\"SSID is required\"}"
      );
      return;
    }

    Serial.println();
    Serial.println("Wi-Fi credentials received from VenTwin app.");
    Serial.print("Testing Wi-Fi network: ");
    Serial.println(newSSID);
    Serial.println("Attempting connection...");

    String previousSSID = ssidStore();
    String previousPassword = passwordStore();

    // Keep the setup hotspot running while connecting.
    WiFi.disconnect(false, false);
delay(1000);

WiFi.mode(WIFI_AP_STA);
delay(500);

WiFi.begin(newSSID.c_str(), newPassword.c_str());

    unsigned long startTime = millis();

    while (
      WiFi.status() != WL_CONNECTED &&
      millis() - startTime < 20000
    ) {
      delay(250);
    }

    if (WiFi.status() == WL_CONNECTED) {

      ssidStore() = newSSID;
      passwordStore() = newPassword;

      if (!saveWiFiCredentials()) {

        ssidStore() = previousSSID;
        passwordStore() = previousPassword;

        server.send(
          500,
          "application/json",
          "{\"success\":false,\"message\":\"Could not save credentials\"}"
        );

        return;
      }

      // A new connection needs a fresh NTP synchronization.
      timeSynced() = false;
      lastTLSAttempt() = 0;

      Serial.println();
      Serial.println("Wi-Fi connected successfully!");

      Serial.print("ESP32 Wi-Fi IP: ");
      Serial.println(WiFi.localIP());

      // Respond immediately. TLS setup happens later in loop().
      server.send(
        200,
        "application/json",
        "{\"success\":true,\"message\":\"Wi-Fi connected successfully\"}"
      );

    } else {

      Serial.println();
      Serial.println("Wi-Fi connection failed.");
      Serial.println("Check SSID, password, and 2.4 GHz network.");

      ssidStore() = previousSSID;
      passwordStore() = previousPassword;

      WiFi.disconnect(false, false);

      if (previousSSID.length() > 0) {
        WiFi.begin(
          previousSSID.c_str(),
          previousPassword.c_str()
        );
      }

      server.send(
        401,
        "application/json",
        "{\"success\":false,\"message\":\"Incorrect Wi-Fi name or password, or network unavailable\"}"
      );
    }
  }

  // =====================================
  // START TEMPORARY SETUP HOTSPOT
  // =====================================

  inline void startProvisioningAP() {

    Serial.println();
    Serial.println("Starting VenTwin setup hotspot...");

    WiFi.mode(WIFI_AP_STA);
    WiFi.setAutoReconnect(true);

    bool apStarted = WiFi.softAP(
      "VenTwin-Setup",
      "VenTwin123"
    );

    if (!apStarted) {

      Serial.println("ERROR: Failed to start VenTwin-Setup!");
      return;
    }

    WebServer& server = provisioningServer();

    server.on(
      "/configure",
      HTTP_POST,
      handleWiFiConfiguration
    );

    server.on(
      "/status",
      HTTP_GET,
      []() {
        provisioningServer().send(
          200,
          "application/json",
          "{\"success\":true,\"device\":\"VenTwin ESP32\"}"
        );
      }
    );

    server.begin();

    provisioningServerStarted() = true;

    Serial.println("VenTwin setup hotspot started successfully!");
    Serial.print("Wi-Fi name: ");
    Serial.println("VenTwin-Setup");
    Serial.print("Wi-Fi password: ");
    Serial.println("VenTwin123");
    Serial.print("Hotspot IP: ");
    Serial.println(WiFi.softAPIP());
    Serial.println("HTTP server started on port 80.");
  }

  // =====================================
  // SETUP TLS CERTIFICATE AND CLOCK
  // =====================================

  inline bool setupSecureConnection() {

    Serial.println();
    Serial.println("Configuring TLS certificate...");

    secureClient().setCACert(ROOT_CA);

    Serial.println("Synchronizing time for TLS...");

    configTime(
      3600,
      0,
      "pool.ntp.org",
      "time.google.com"
    );

    unsigned long start = millis();

    while (
      time(nullptr) < 1700000000 &&
      millis() - start < WIFI_TIME_WAIT_MS
    ) {
      delay(500);
      Serial.print(".");
    }

    if (time(nullptr) < 1700000000) {

      Serial.println();
      Serial.println("NTP time synchronization failed!");

      timeSynced() = false;
      return false;
    }

    Serial.println();
    Serial.println("System time synchronized!");

    timeSynced() = true;

    return true;
  }

  // =====================================
  // WIFI AND MQTT SETUP
  // =====================================

  inline void begin() {

    Serial.begin(115200);
    delay(500);

    pinMode(RELAY_PIN, OUTPUT);
    digitalWrite(RELAY_PIN, RELAY_OFF);

    client().setCallback(mqttCallback);
    client().setBufferSize(256);
    client().setServer(MQTT_SERVER, MQTT_PORT);

    Serial.println();
    Serial.println("==================================");
    Serial.println("     VenTwin Cloud MQTT Setup");
    Serial.println("==================================");

    // Always start the setup hotspot.
    startProvisioningAP();

    // Load credentials saved from an earlier setup.
    if (loadWiFiCredentials()) {

      Serial.println("Saved Wi-Fi credentials found!");

      Serial.print("Connecting to: ");
      Serial.println(ssidStore());

      WiFi.begin(
        ssidStore().c_str(),
        passwordStore().c_str()
      );

      Serial.println("Wi-Fi connection will continue in background.");

    } else {

      Serial.println("No saved Wi-Fi credentials found.");
      Serial.println("Connect your phone to VenTwin-Setup.");
      Serial.println("Then configure Wi-Fi using the VenTwin app.");
    }
  }

  // =====================================
  // MAINTAIN WIFI CONNECTION
  // =====================================

  inline void maintainWiFiConnection() {

    if (WiFi.status() == WL_CONNECTED) {
      return;
    }

    if (ssidStore().length() == 0) {
      return;
    }

    if (
      millis() - lastWiFiReconnectAttempt() <
      WIFI_RECONNECT_INTERVAL
    ) {
      return;
    }

    lastWiFiReconnectAttempt() = millis();

    Serial.println("Wi-Fi disconnected!");
    Serial.println("Attempting automatic reconnection...");

    WiFi.begin(
      ssidStore().c_str(),
      passwordStore().c_str()
    );
  }

  // =====================================
  // MAINTAIN TLS TIME SYNCHRONIZATION
  // =====================================

  inline void maintainSecureConnection() {

    if (WiFi.status() != WL_CONNECTED) {
      return;
    }

    if (timeSynced()) {
      return;
    }

    if (
      millis() - lastTLSAttempt() <
      TLS_RETRY_INTERVAL &&
      lastTLSAttempt() != 0
    ) {
      return;
    }

    lastTLSAttempt() = millis();

    setupSecureConnection();
  }

  // =====================================
  // MQTT CONNECTION
  // =====================================

  inline void connectIfNeeded() {

    if (
      WiFi.status() != WL_CONNECTED ||
      client().connected() ||
      !timeSynced()
    ) {
      return;
    }

    if (
      millis() - lastReconnectAttempt() <
      MQTT_RECONNECT_INTERVAL
    ) {
      return;
    }

    lastReconnectAttempt() = millis();

    Serial.print("Connecting to mqtty cloud broker... ");

    String clientId = "ventwin-esp32";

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

      Serial.println("CONNECTED!");

      if (client().subscribe(MQTT_COMMAND_TOPIC)) {
        Serial.println("Subscribed to command topic!");
      } else {
        Serial.println("Command subscription failed!");
      }

    } else {

      Serial.print("Connection failed, MQTT state = ");
      Serial.println(client().state());
    }
  }

  // =====================================
  // MAIN MQTT AND PROVISIONING LOOP
  // =====================================

  inline void loop() {

    // Process HTTP requests from the Flutter app.
    if (provisioningServerStarted()) {
      provisioningServer().handleClient();
    }

    // Maintain Wi-Fi connection.
    maintainWiFiConnection();

    // Synchronize time before using secure MQTT.
    maintainSecureConnection();

    // Connect to MQTT when Wi-Fi and TLS are ready.
    connectIfNeeded();

    // Process incoming MQTT messages.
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
