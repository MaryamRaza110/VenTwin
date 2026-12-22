
#include <DHT.h>
#include "MqttCloud.h"

#define DHT_PIN     4
#define DHT_TYPE    DHT11
#define BUTTON_PIN  16
#define RELAY_PIN   27

#define BUTTON_PRESSED_LEVEL LOW

#define RELAY_ON    HIGH
#define RELAY_OFF   LOW

// No fixed temperature or humidity thresholds.
// All thresholds are received from MQTT through MqttCloud.h.

// 30-second pause before automatic fan resumes
const unsigned long FAN_RESUME_DELAY_MS = 30000;

DHT dht(DHT_PIN, DHT_TYPE);

// Current fan state
bool fanOn = false;

// Button variables
int lastButtonReading = HIGH;
int stableButtonState = HIGH;

unsigned long lastDebounceTime = 0;
const unsigned long DEBOUNCE_MS = 50;

// Sensor variables
unsigned long lastSensorRead = 0;
const unsigned long SENSOR_INTERVAL_MS = 2000;

// Manual control variables
bool manualOverride = false;

// Automatic control state
bool autoFanState = false;
bool autoStateInitialized = false;

// Resume timer
bool resumeTimerActive = false;
unsigned long resumeTimerStart = 0;


// =================================
// READ ACTUAL RELAY STATE
// =================================

bool getActualFanState() {
  return digitalRead(RELAY_PIN) == RELAY_ON;
}


// =================================
// FAN CONTROL
// =================================

void setFan(bool on) {

  digitalWrite(RELAY_PIN, on ? RELAY_ON : RELAY_OFF);

  // Synchronize software state with the relay.
  fanOn = getActualFanState();

  Serial.print("Actual Fan State: ");
  Serial.println(fanOn ? "ON" : "OFF");
}


// =================================
// BUTTON STATUS
// =================================

const char* buttonText() {

  return (stableButtonState == BUTTON_PRESSED_LEVEL)
         ? "PRESSED" : "NOT PRESSED";
}


// =================================
// SETUP
// =================================

void setup() {

  Serial.begin(115200);
  delay(1000);

  // Configure relay and button
  pinMode(RELAY_PIN, OUTPUT);
  digitalWrite(RELAY_PIN, RELAY_OFF);

  pinMode(BUTTON_PIN, INPUT_PULLUP);

  // Read initial relay state
  fanOn = getActualFanState();

  // Start Wi-Fi and MQTT
  VentTwinMQTT::begin();

  dht.begin();

  lastButtonReading = digitalRead(BUTTON_PIN);
  stableButtonState = lastButtonReading;

  Serial.println("Smart Ventilation Fan Started");

  Serial.print("Initial Fan Status: ");
  Serial.println(getActualFanState() ? "ON" : "OFF");

  Serial.println("Temperature and humidity thresholds will be received from MQTT.");

  Serial.print("Button Status: ");
  Serial.println(buttonText());
}


// =================================
// MAIN LOOP
// =================================

void loop() {

  VentTwinMQTT::loop();

  // ---------------------------------
  // 1. PHYSICAL SCHEDULE PRIORITY
  // ---------------------------------

  const bool scheduleControlsFan =
    VentTwinMQTT::physicalScheduleHasControl();

  // Ignore pending remote commands while the schedule is active.
  if (scheduleControlsFan &&
      VentTwinMQTT::remoteCommandReceived()) {

    VentTwinMQTT::remoteCommandReceived() = false;
  }


  // ---------------------------------
  // HANDLE COMMAND RECEIVED FROM HOME SCREEN
  // ---------------------------------

  if (!scheduleControlsFan &&
      VentTwinMQTT::remoteCommandReceived()) {

    bool requestedFanState =
      VentTwinMQTT::remoteFanState();

    Serial.println();
    Serial.println("REMOTE MQTT COMMAND RECEIVED");

    // Give manual control priority over normal automatic operation.
    manualOverride = true;

    // Cancel any previous pause timer.
    resumeTimerActive = false;

    // Apply the requested fan state.
    setFan(requestedFanState);

    Serial.print("Remote fan state applied: ");
    Serial.println(fanOn ? "ON" : "OFF");

    // Mark this command as handled.
    VentTwinMQTT::remoteCommandReceived() = false;
  }


  // ---------------------------------
  // PUSH BUTTON CONTROL
  // ---------------------------------

  int reading = digitalRead(BUTTON_PIN);

  if (reading != lastButtonReading) {
    lastDebounceTime = millis();
  }

  if (millis() - lastDebounceTime > DEBOUNCE_MS) {

    if (reading != stableButtonState) {

      stableButtonState = reading;

      Serial.print("BUTTON: ");
      Serial.println(buttonText());

      // Detect button press.
      if (stableButtonState == BUTTON_PRESSED_LEVEL &&
          !scheduleControlsFan) {

        manualOverride = true;

        if (getActualFanState() && autoFanState) {

          // Turn fan OFF and pause automatic operation.
          setFan(false);

          resumeTimerActive = true;
          resumeTimerStart = millis();

          Serial.println(
            "Manual OFF: fan will resume in 30 seconds"
          );
        }
        else {

          // Manual toggle.
          resumeTimerActive = false;

          setFan(!getActualFanState());

          Serial.println("Manual Control Activated");
        }
      }
    }
  }

  lastButtonReading = reading;


  // ---------------------------------
  // 2. 30-SECOND RESUME TIMER
  // ---------------------------------

  if (!scheduleControlsFan &&
      resumeTimerActive &&
      millis() - resumeTimerStart >= FAN_RESUME_DELAY_MS) {

    resumeTimerActive = false;
    manualOverride = false;

    if (autoStateInitialized && autoFanState) {

      Serial.println(
        "30 seconds elapsed, automatic condition is still active."
      );

      Serial.println("Automatic Control: Fan ON");

      setFan(true);
    }
    else {

      Serial.println(
        "30 seconds elapsed, fan stays OFF."
      );

      setFan(false);
    }
  }


  // ---------------------------------
  // 3. DHT11 SENSOR READINGS
  // ---------------------------------

  if (millis() - lastSensorRead >= SENSOR_INTERVAL_MS) {

    lastSensorRead = millis();

    float humidity = dht.readHumidity();
    float temperature = dht.readTemperature();

    Serial.println("-------------------------");

    Serial.print("Button Status: ");
    Serial.println(buttonText());

    Serial.print("Actual Fan Status: ");
    Serial.println(getActualFanState() ? "ON" : "OFF");

    if (isnan(humidity) || isnan(temperature)) {

      Serial.println("DHT11 sensor reading failed!");

    }
    else {

      Serial.print("Temperature: ");
      Serial.print(temperature);
      Serial.println(" C");

      Serial.print("Humidity: ");
      Serial.print(humidity);
      Serial.println(" %");


      // ---------------------------------
      // 4. AUTOMATIC CONTROL FROM MQTT
      // ---------------------------------

      // Check whether the ESP32 has received
      // valid temperature and humidity settings.
      if (!VentTwinMQTT::thresholdsAvailable()) {

        Serial.println();
        Serial.println("AUTOMATIC CONTROL WAITING FOR MQTT SETTINGS");

        Serial.println(
          "No temperature or humidity thresholds received yet."
        );

        Serial.println(
          "Please save System Setup in the VenTwin app."
        );

        // Do not use any default threshold values.
        // Do not run automatic fan control until
        // both MQTT thresholds are available.
      }

      else {

        // Read the latest thresholds received from MQTT.
        const float TEMP_ON =
          VentTwinMQTT::getTemperatureThreshold();

        const float HUMIDITY_ON =
          VentTwinMQTT::getHumidityThreshold();

        // Read OFF thresholds calculated by MqttCloud.h.
        const float TEMP_OFF =
          VentTwinMQTT::getTemperatureOffThreshold();

        const float HUMIDITY_OFF =
          VentTwinMQTT::getHumidityOffThreshold();

        Serial.println();
        Serial.println("========== MQTT SYSTEM THRESHOLDS ==========");

        Serial.print("Temperature ON threshold: ");
        Serial.print(TEMP_ON);
        Serial.println(" C");

        Serial.print("Humidity ON threshold: ");
        Serial.print(HUMIDITY_ON);
        Serial.println(" %");

        Serial.print("Temperature OFF threshold: ");
        Serial.print(TEMP_OFF);
        Serial.println(" C");

        Serial.print("Humidity OFF threshold: ");
        Serial.print(HUMIDITY_OFF);
        Serial.println(" %");

        Serial.println("=============================================");


        bool previousAutoState = autoFanState;

        // FAN ON:
        // Temperature exceeds its MQTT threshold
        // OR humidity exceeds its MQTT threshold.
        if (temperature > TEMP_ON ||
            humidity > HUMIDITY_ON) {

          autoFanState = true;
        }

        // FAN OFF:
        // Both temperature and humidity must fall
        // to their respective OFF thresholds.
        else if (temperature <= TEMP_OFF &&
                 humidity <= HUMIDITY_OFF) {

          autoFanState = false;
        }

        // Between ON and OFF thresholds:
        // Keep the previous automatic fan state.
        // This is hysteresis.


        // ---------------------------------
        // FIRST VALID AUTOMATIC READING
        // ---------------------------------

        if (!autoStateInitialized) {

          autoStateInitialized = true;

          Serial.println(
            "First valid MQTT-based automatic evaluation completed."
          );

          if (!manualOverride &&
              !scheduleControlsFan &&
              !resumeTimerActive) {

            Serial.println(
              autoFanState
                ? "Automatic Control: Fan ON"
                : "Automatic Control: Fan OFF"
            );

            setFan(autoFanState);
          }
        }

        // ---------------------------------
        // AUTOMATIC STATE CHANGED
        // ---------------------------------

        else if (autoFanState != previousAutoState &&
                 !scheduleControlsFan) {

          Serial.println("MQTT hysteresis threshold crossed!");

          manualOverride = false;
          resumeTimerActive = false;

          if (autoFanState) {

            Serial.println(
              "Temperature or humidity exceeded its MQTT ON threshold."
            );

            Serial.println("Automatic Control: Fan ON");
          }
          else {

            Serial.println(
              "Temperature and humidity reached their MQTT OFF thresholds."
            );

            Serial.println("Automatic Control: Fan OFF");
          }

          setFan(autoFanState);
        }

        // ---------------------------------
        // NORMAL AUTOMATIC OPERATION
        // ---------------------------------

        else if (!manualOverride &&
                 !scheduleControlsFan) {

          if (getActualFanState() != autoFanState) {

            Serial.println(
              autoFanState
                ? "Automatic Control: Fan ON"
                : "Automatic Control: Fan OFF"
            );

            setFan(autoFanState);
          }
        }
      }


      // ---------------------------------
      // 5. CONTROL MODE
      // ---------------------------------

      if (resumeTimerActive) {

        unsigned long elapsed =
          millis() - resumeTimerStart;

        unsigned long remaining =
          (elapsed < FAN_RESUME_DELAY_MS)
            ? (FAN_RESUME_DELAY_MS - elapsed) / 1000
            : 0;

        Serial.print("Fan paused, resumes in ~");
        Serial.print(remaining);
        Serial.println(" s");
      }
      else if (manualOverride) {

        Serial.println("Manual Override: ACTIVE");
      }
      else if (!VentTwinMQTT::thresholdsAvailable()) {

        Serial.println("Control Mode: WAITING_FOR_SETTINGS");
      }
      else {

        Serial.println("Control Mode: AUTOMATIC");
      }


      // ---------------------------------
      // 6. PUBLISH ACTUAL FAN STATE TO MQTT
      // ---------------------------------

      // Read the real relay output immediately
      // before publishing telemetry.
      bool actualFanOn = getActualFanState();

      // Keep software state synchronized.
      fanOn = actualFanOn;

      const char* modeText =
        resumeTimerActive ? "PAUSED" :
        manualOverride ? "MANUAL" :
        !VentTwinMQTT::thresholdsAvailable()
          ? "WAITING_FOR_SETTINGS"
          : "AUTOMATIC";

      Serial.println();
      Serial.println("========== MQTT TELEMETRY ==========");

      Serial.print("Fan state being published: ");
      Serial.println(actualFanOn ? "ON" : "OFF");

      VentTwinMQTT::publishTelemetry(
        temperature,
        humidity,
        actualFanOn,
        buttonText(),
        modeText
      );

      Serial.println("====================================");
    }
  }


  // =====================================
  // FINAL PHYSICAL SCHEDULE PRIORITY
  // =====================================

  const bool scheduleActiveNow =
    VentTwinMQTT::physicalScheduleHasControl();

  if (scheduleActiveNow) {

    resumeTimerActive = false;
    manualOverride = true;

    if (!getActualFanState()) {
      Serial.println("ROOM 1 SCHEDULE: FORCING FAN ON");
      setFan(true);
    }

    // Ignore commands received while the schedule controls the fan.
    VentTwinMQTT::remoteCommandReceived() = false;

  }
  else if (VentTwinMQTT::physicalScheduleJustStopped()) {

    resumeTimerActive = false;
    manualOverride = true;

    Serial.println("ROOM 1 SCHEDULE: FORCING FAN OFF");
    setFan(false);
  }
}
