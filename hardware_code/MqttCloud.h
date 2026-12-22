
#pragma once

#include <Arduino.h>
#include <Preferences.h>
#include <WebServer.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <PubSubClient.h>
#include <cstring>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <math.h>

// =====================================
// MQTT CLOUD SETTINGS
// =====================================

#define MQTT_SERVER "broker.mqtty.com"
#define MQTT_PORT 8883

// Enter your NEW rotated broker credentials here.
#define MQTT_USERNAME "mq-apfp64grfm"
#define MQTT_PASSWORD "VenTwin32"

#define MQTT_TELEMETRY_TOPIC "venttwin/device01/telemetry"
#define MQTT_COMMAND_TOPIC   "venttwin/device01/command"
#define MQTT_SCHEDULE_TOPIC  "venttwin/device01/physical_schedule"
#define MQTT_SETTINGS_TOPIC     "venttwin/device01/settings"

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

// =====================================
// SYSTEM TEMPERATURE AND HUMIDITY
// NO HARDCODED DEFAULT THRESHOLDS
// =====================================

inline float& temperatureThreshold() {
  static float value = NAN;
  return value;
}

inline float& humidityThreshold() {
  static float value = NAN;
  return value;
}

// Check threshold availability BEFORE using it.
inline bool thresholdsAvailable() {
  return isfinite(temperatureThreshold()) &&
         isfinite(humidityThreshold());
}

inline float getTemperatureThreshold() {
  return temperatureThreshold();
}

inline float getHumidityThreshold() {
  return humidityThreshold();
}

// Hysteresis OFF thresholds.
inline float getTemperatureOffThreshold() {
  if (!thresholdsAvailable()) return NAN;
  return temperatureThreshold() - 1.0f;
}

inline float getHumidityOffThreshold() {
  if (!thresholdsAvailable()) return NAN;
  return humidityThreshold() - 5.0f;
}

// Load only values previously received and saved from MQTT.
inline void loadSystemThresholds() {
  Preferences preferences;

  if (!preferences.begin("venttwin", true)) {
    Serial.println("Could not open threshold storage.");
    return;
  }

  temperatureThreshold() =
      preferences.getFloat("tempLimit", NAN);

  humidityThreshold() =
      preferences.getFloat("humLimit", NAN);

  preferences.end();

  if (thresholdsAvailable()) {
    Serial.println("Previously received MQTT thresholds loaded:");

    Serial.print("Temperature threshold: ");
    Serial.println(temperatureThreshold());

    Serial.print("Humidity threshold: ");
    Serial.println(humidityThreshold());
  } else {
    temperatureThreshold() = NAN;
    humidityThreshold() = NAN;

    Serial.println("No MQTT thresholds saved yet.");
    Serial.println("Waiting for temperature and humidity from MQTT.");
  }
}

// Save new MQTT-received thresholds permanently.
inline bool saveSystemThresholds(float temperature, float humidity) {
  if (!isfinite(temperature) ||
      !isfinite(humidity) ||
      temperature < 0 ||
      temperature > 80 ||
      humidity < 0 ||
      humidity > 100) {
    Serial.println("Invalid temperature or humidity threshold.");
    return false;
  }

  Preferences preferences;

  if (!preferences.begin("venttwin", false)) {
    Serial.println("Could not open threshold storage for saving.");
    return false;
  }

  size_t tempWritten =
      preferences.putFloat("tempLimit", temperature);

  size_t humidityWritten =
      preferences.putFloat("humLimit", humidity);

  preferences.end();

  if (tempWritten == 0 || humidityWritten == 0) {
    Serial.println("Failed to save thresholds in ESP32 memory.");
    return false;
  }

  temperatureThreshold() = temperature;
  humidityThreshold() = humidity;

  return true;
}

// =====================================
// READ NUMERIC VALUE FROM JSON
// =====================================

inline bool jsonFloatValue(
  const String& json,
  const char* key,
  float& output
) {
  const String token = String("\"") + key + "\"";

  int keyPosition = json.indexOf(token);
  if (keyPosition < 0) return false;

  int colonPosition =
      json.indexOf(':', keyPosition + token.length());

  if (colonPosition < 0) return false;

  int start = colonPosition + 1;

  while (start < json.length() &&
         (json[start] == ' ' || json[start] == '\t')) {
    start++;
  }

  int end = start;

  while (end < json.length()) {
    char c = json[end];

    if ((c >= '0' && c <= '9') ||
        c == '.' || c == '-' || c == '+') {
      end++;
    } else {
      break;
    }
  }

  if (end == start) return false;

  String numberText = json.substring(start, end);
  char* parsedEnd = nullptr;

  float value = strtof(numberText.c_str(), &parsedEnd);

  if (parsedEnd == numberText.c_str() ||
      *parsedEnd != '\0' ||
      !isfinite(value)) {
    return false;
  }

  output = value;
  return true;
}

// =====================================
// RECEIVE SYSTEM SETTINGS FROM FLUTTER
// =====================================

inline void receiveSystemThresholds(const String& json) {
  float temperature = NAN;
  float humidity = NAN;

  bool temperatureFound =
      jsonFloatValue(
        json,
        "temperature_threshold",
        temperature
      );

  bool humidityFound =
      jsonFloatValue(
        json,
        "humidity_threshold",
        humidity
      );

  // Support existing Flutter field names too.
  if (!temperatureFound) {
    temperatureFound =
        jsonFloatValue(json, "set_temperature", temperature);
  }

  if (!humidityFound) {
    humidityFound =
        jsonFloatValue(json, "set_humidity", humidity);
  }

  if (!temperatureFound || !humidityFound) {
    Serial.println("ERROR: MQTT settings are missing temperature or humidity.");
    Serial.print("Received payload: ");
    Serial.println(json);
    return;
  }

  if (!saveSystemThresholds(temperature, humidity)) {
    Serial.println("ERROR: Could not save received system thresholds.");
    return;
  }

  Serial.println();
  Serial.println("========== SYSTEM SETTINGS UPDATED ==========");

  Serial.print("Temperature threshold: ");
  Serial.print(temperatureThreshold());
  Serial.println(" C");

  Serial.print("Humidity threshold: ");
  Serial.print(humidityThreshold());
  Serial.println(" %");

  Serial.println("Settings saved successfully in ESP32 memory.");
  Serial.println("Automatic threshold control can now use these values.");
  Serial.println("=============================================");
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
// ONE-TIME PHYSICAL FAN SCHEDULE
// =====================================

inline bool& scheduleEnabled() {
  static bool value = false;
  return value;
}

inline String& scheduleDate() {
  static String value = "";
  return value;
}

inline String& scheduleStartTime() {
  static String value = "";
  return value;
}

inline String& scheduleStopTime() {
  static String value = "";
  return value;
}

inline bool& previousScheduleActive() {
  static bool value = false;
  return value;
}

inline bool& scheduleStoppedEvent() {
  static bool value = false;
  return value;
}

inline String jsonStringValue(const String& json, const char* key) {
  const String token = String("\"") + key + "\"";
  int keyPosition = json.indexOf(token);
  if (keyPosition < 0) return "";

  int colonPosition = json.indexOf(':', keyPosition + token.length());
  if (colonPosition < 0) return "";

  int quoteStart = json.indexOf('"', colonPosition + 1);
  if (quoteStart < 0) return "";

  int quoteEnd = json.indexOf('"', quoteStart + 1);
  if (quoteEnd < 0) return "";

  return json.substring(quoteStart + 1, quoteEnd);
}

inline bool jsonBooleanValue(const String& json, const char* key) {
  const String token = String("\"") + key + "\"";
  int keyPosition = json.indexOf(token);
  if (keyPosition < 0) return false;

  int colonPosition = json.indexOf(':', keyPosition + token.length());
  if (colonPosition < 0) return false;

  String value = json.substring(colonPosition + 1);
  value.trim();
  value.toLowerCase();

  return value.startsWith("true");
}

inline bool makeScheduleTime(
  const String& dateText,
  const String& timeText,
  bool nextDay,
  time_t& output
) {
  int year, month, day, hour, minute, second = 0;

  if (sscanf(dateText.c_str(), "%d-%d-%d", &year, &month, &day) != 3) {
    return false;
  }

  if (sscanf(timeText.c_str(), "%d:%d:%d", &hour, &minute, &second) < 2) {
    return false;
  }

  if (year < 2020 || month < 1 || month > 12 ||
      day < 1 || day > 31 || hour < 0 || hour > 23 ||
      minute < 0 || minute > 59 || second < 0 || second > 59) {
    return false;
  }

  struct tm target = {};
  target.tm_year = year - 1900;
  target.tm_mon = month - 1;
  target.tm_mday = day + (nextDay ? 1 : 0);
  target.tm_hour = hour;
  target.tm_min = minute;
  target.tm_sec = second;
  target.tm_isdst = -1;

  output = mktime(&target);
  return output != (time_t)-1;
}

inline bool physicalScheduleIsActive() {
  if (!scheduleEnabled()) return false;

  const time_t now = time(nullptr);
  if (now < 1700000000) return false;

  struct tm localNow = {};
  if (localtime_r(&now, &localNow) == nullptr) return false;

  char today[11];

  snprintf(
    today,
    sizeof(today),
    "%04d-%02d-%02d",
    localNow.tm_year + 1900,
    localNow.tm_mon + 1,
    localNow.tm_mday
  );

  int startHour = -1, startMinute = -1;
  int stopHour = -1, stopMinute = -1;

  if (sscanf(scheduleStartTime().c_str(), "%d:%d", &startHour, &startMinute) != 2 ||
      sscanf(scheduleStopTime().c_str(), "%d:%d", &stopHour, &stopMinute) != 2) {
    return false;
  }

  if (startHour < 0 || startHour > 23 || startMinute < 0 || startMinute > 59 ||
      stopHour < 0 || stopHour > 23 || stopMinute < 0 || stopMinute > 59) {
    return false;
  }

  const int startOfDay = startHour * 60 + startMinute;
  const int stopOfDay = stopHour * 60 + stopMinute;
  const int nowOfDay = localNow.tm_hour * 60 + localNow.tm_min;

  if (scheduleDate() == String(today)) {
    if (stopOfDay > startOfDay) {
      return nowOfDay >= startOfDay && nowOfDay < stopOfDay;
    }

    return nowOfDay >= startOfDay;
  }

  if (stopOfDay >= startOfDay) return false;

  int year = 0, month = 0, day = 0;

  if (sscanf(scheduleDate().c_str(), "%d-%d-%d", &year, &month, &day) != 3) {
    return false;
  }

  struct tm scheduledDay = {};
  scheduledDay.tm_year = year - 1900;
  scheduledDay.tm_mon = month - 1;
  scheduledDay.tm_mday = day;
  scheduledDay.tm_hour = 12;
  scheduledDay.tm_isdst = -1;

  const time_t scheduledEpoch = mktime(&scheduledDay);
  if (scheduledEpoch == (time_t)-1) return false;

  const time_t tomorrowEpoch = scheduledEpoch + 24 * 60 * 60;

  struct tm tomorrow = {};

  if (localtime_r(&tomorrowEpoch, &tomorrow) == nullptr) {
    return false;
  }

  if (localNow.tm_year != tomorrow.tm_year ||
      localNow.tm_yday != tomorrow.tm_yday) {
    return false;
  }

  return nowOfDay < stopOfDay;
}

inline bool physicalScheduleHasControl() {
  return physicalScheduleIsActive();
}

inline bool scheduledFanOn() {
  return physicalScheduleIsActive();
}

inline bool physicalScheduleJustStopped() {
  const bool stopped = scheduleStoppedEvent();
  scheduleStoppedEvent() = false;
  return stopped;
}

inline void updatePhysicalScheduleState() {
  const bool activeNow = physicalScheduleIsActive();

  if (!previousScheduleActive() && activeNow) {
    Serial.println("PHYSICAL SCHEDULE IS ACTIVE: FAN MUST BE ON.");
  }

  if (previousScheduleActive() && !activeNow) {
    scheduleStoppedEvent() = true;
    Serial.println("PHYSICAL SCHEDULE FINISHED: FAN MUST BE OFF.");
  }

  previousScheduleActive() = activeNow;
}

inline void receivePhysicalSchedule(const String& json) {
  const bool enabled = jsonBooleanValue(json, "enabled");

  if (!enabled) {
    if (previousScheduleActive()) {
      scheduleStoppedEvent() = true;
    }

    scheduleEnabled() = false;
    scheduleDate() = "";
    scheduleStartTime() = "";
    scheduleStopTime() = "";
    previousScheduleActive() = false;

    Serial.println("Physical fan schedule cleared.");
    return;
  }

  const String date = jsonStringValue(json, "schedule_date");
  const String start = jsonStringValue(json, "start_time");
  const String stop = jsonStringValue(json, "stop_time");

  if (date.length() != 10 || start.length() < 5 || stop.length() < 5) {
    Serial.println("Invalid physical schedule received.");
    return;
  }

  scheduleDate() = date;
  scheduleStartTime() = start;
  scheduleStopTime() = stop;
  scheduleEnabled() = true;
  previousScheduleActive() = false;
  scheduleStoppedEvent() = false;

  Serial.println("Physical fan schedule received:");

  Serial.print("Date: ");
  Serial.println(scheduleDate());

  Serial.print("Start: ");
  Serial.println(scheduleStartTime());

  Serial.print("Stop: ");
  Serial.println(scheduleStopTime());

  time_t now = time(nullptr);

  if (now >= 1700000000) {
    struct tm localNow = {};
    localtime_r(&now, &localNow);

    char clockText[24];

    strftime(clockText, sizeof(clockText), "%Y-%m-%d %H:%M:%S", &localNow);

    Serial.print("ESP32 local clock: ");
    Serial.println(clockText);
  } else {
    Serial.println("WARNING: ESP32 clock is not synchronized yet.");
  }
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

  Serial.println();
  Serial.println("========== MQTT MESSAGE ==========");
  Serial.print("Topic: ");
  Serial.println(receivedTopic);

  if (receivedTopic == MQTT_COMMAND_TOPIC) {
    String command = message;
    command.toUpperCase();

    Serial.print("Command: ");
    Serial.println(command);

    if (command == "ON") {
      digitalWrite(RELAY_PIN, RELAY_ON);
      remoteFanState() = true;
      remoteCommandReceived() = true;

      Serial.println("Remote command: FAN ON");

    } else if (command == "OFF") {
      digitalWrite(RELAY_PIN, RELAY_OFF);
      remoteFanState() = false;
      remoteCommandReceived() = true;

      Serial.println("Remote command: FAN OFF");

    } else {
      Serial.println("Unknown MQTT command!");
    }

  } else if (receivedTopic == MQTT_SCHEDULE_TOPIC) {
    Serial.print("Schedule payload: ");
    Serial.println(message);

    receivePhysicalSchedule(message);

  } else if (receivedTopic == MQTT_SETTINGS_TOPIC) {
    Serial.println("System setup settings received from Flutter.");
    Serial.print("Settings payload: ");
    Serial.println(message);

    receiveSystemThresholds(message);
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

    timeSynced() = false;
    lastTLSAttempt() = 0;

    Serial.println();
    Serial.println("Wi-Fi connected successfully!");

    Serial.print("ESP32 Wi-Fi IP: ");
    Serial.println(WiFi.localIP());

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
  Serial.println("Wi-Fi name: VenTwin-Setup");
  Serial.println("Wi-Fi password: VenTwin123");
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
    0,
    0,
    "pool.ntp.org",
    "time.google.com"
  );

  setenv("TZ", "CET-1CEST,M3.5.0,M10.5.0/3", 1);
  tzset();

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
  client().setBufferSize(512);
  client().setServer(MQTT_SERVER, MQTT_PORT);

  Serial.println();
  Serial.println("==================================");
  Serial.println("     VenTwin Cloud MQTT Setup");
  Serial.println("==================================");

  startProvisioningAP();

  // Load only previously received MQTT thresholds.
  // If none exist, the values remain NAN.
  loadSystemThresholds();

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

    if (client().subscribe(MQTT_SCHEDULE_TOPIC)) {
      Serial.println("Subscribed to physical schedule topic!");
    } else {
      Serial.println("Physical schedule subscription failed!");
    }

    // Subscribe to Flutter's system setup topic.
    if (client().subscribe(MQTT_SETTINGS_TOPIC, 1)) {
      Serial.println("Subscribed to system setup topic!");
      Serial.println("Waiting for MQTT temperature and humidity settings.");
    } else {
      Serial.println("System setup subscription failed!");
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
  if (provisioningServerStarted()) {
    provisioningServer().handleClient();
  }

  maintainWiFiConnection();

  maintainSecureConnection();

  connectIfNeeded();

  if (client().connected()) {
    client().loop();
  }

  updatePhysicalScheduleState();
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
