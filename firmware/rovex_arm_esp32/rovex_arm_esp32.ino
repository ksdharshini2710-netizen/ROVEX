/**
 * ROVEX Intelligent Robotic Control System - ESP32 5-DOF Robotic Arm Firmware
 *
 * Transport:
 *   - Local Wi-Fi Access Point: SSID "ROVEX-ARM", IP 192.168.4.1 (optional STA mode)
 *   - WebSocket Server: port 81
 *   - HTTP Status Endpoint: port 80, GET /status
 *
 * Required Arduino Libraries:
 *   - WiFi (ESP32 Arduino Core built-in)
 *   - WebServer (ESP32 Arduino Core built-in)
 *   - WebSockets by Markus Sattler (Links2004)
 *   - ArduinoJson by Benoit Blanchon (v6 or v7)
 *   - ESP32Servo by Kevin Harrington
 */

#include <Arduino.h>
#include <WiFi.h>
#include <WebServer.h>
#include <WebSocketsServer.h>
#include <ArduinoJson.h>
#include <ESP32Servo.h>

// -----------------------------------------------------------------------------
// Wi-Fi Configuration
// -----------------------------------------------------------------------------
static const char* AP_SSID = "ROVEX-ARM";
static const char* AP_PASSWORD = ""; // Open AP; set >=8 chars for WPA2 if desired

static const IPAddress AP_IP(192, 168, 4, 1);
static const IPAddress AP_GATEWAY(192, 168, 4, 1);
static const IPAddress AP_SUBNET(255, 255, 255, 0);

// Optional Station (STA) mode alongside the ROVEX-ARM Access Point
#define ENABLE_STA_MODE false
static const char* STA_SSID = "YOUR_HOME_WIFI_SSID";
static const char* STA_PASSWORD = "YOUR_HOME_WIFI_PASSWORD";

static const uint16_t HTTP_PORT = 80;
static const uint16_t WS_PORT = 81;

// -----------------------------------------------------------------------------
// GPIO Pin Assignments (ESP32 PWM-capable pins)
// -----------------------------------------------------------------------------
static const int PIN_BASE     = 13; // MG995/MG996R
static const int PIN_SHOULDER = 12; // MG995/MG996R
static const int PIN_ELBOW    = 14; // MG995/MG996R
static const int PIN_WRIST    = 27; // SG90
static const int PIN_GRIPPER  = 26; // SG90

// -----------------------------------------------------------------------------
// Hardware PWM & Mechanical Limits
// -----------------------------------------------------------------------------
static const int SERVO_FREQ_HZ = 50;

// MG995 / MG996R pulse range (500 - 2500 us)
static const int MG_MIN_US = 500;
static const int MG_MAX_US = 2500;

// SG90 pulse range (500 - 2400 us)
static const int SG_MIN_US = 500;
static const int SG_MAX_US = 2400;

// Safe mechanical bounds for logical angles
static const float BASE_MIN_DEG     = -180.0f;
static const float BASE_MAX_DEG     =  180.0f;
static const float SHOULDER_MIN_DEG =  -90.0f;
static const float SHOULDER_MAX_DEG =   90.0f;
static const float ELBOW_MIN_DEG    =  -90.0f;
static const float ELBOW_MAX_DEG    =   90.0f;
static const float WRIST_MIN_DEG    = -180.0f;
static const float WRIST_MAX_DEG    =  180.0f;

// Safe physical SG90 angles (0..180 servo scale) for Gripper states
static const float GRIPPER_PHYSICAL_MIN_DEG = 0.0f;
static const float GRIPPER_PHYSICAL_MAX_DEG = 180.0f;
static const float GRIPPER_OPEN_DEG         = 28.0f;
static const float GRIPPER_CLOSE_DEG        = 118.0f;

// Non-blocking motion stepper timing (50 Hz synchronized with servo frame)
static const unsigned long STEP_INTERVAL_MS = 20UL;

// -----------------------------------------------------------------------------
// Joint Abstraction
// -----------------------------------------------------------------------------
struct ServoJoint {
  const char* name;
  int pin;
  float logicalMin;
  float logicalMax;
  int minUs;
  int maxUs;
  float currentDeg;
  float targetDeg;
  int lastPulseUs;
  Servo servo;
};

static ServoJoint joints[4] = {
  {"base",     PIN_BASE,     BASE_MIN_DEG,     BASE_MAX_DEG,     MG_MIN_US, MG_MAX_US, 0.0f, 0.0f, 1500, Servo()},
  {"shoulder", PIN_SHOULDER, SHOULDER_MIN_DEG, SHOULDER_MAX_DEG, MG_MIN_US, MG_MAX_US, 0.0f, 0.0f, 1500, Servo()},
  {"elbow",    PIN_ELBOW,    ELBOW_MIN_DEG,    ELBOW_MAX_DEG,    MG_MIN_US, MG_MAX_US, 0.0f, 0.0f, 1500, Servo()},
  {"wrist",    PIN_WRIST,    WRIST_MIN_DEG,    WRIST_MAX_DEG,    SG_MIN_US, SG_MAX_US, 0.0f, 0.0f, 1450, Servo()},
};

enum JointIndex {
  IDX_BASE = 0,
  IDX_SHOULDER = 1,
  IDX_ELBOW = 2,
  IDX_WRIST = 3
};

static Servo gripperServo;
static bool isGripperOpen = true;
static int gripperLastPulseUs = SG_MIN_US;

static int speedPercent = 50;
static bool isEstopActive = false;
static unsigned long lastStepMs = 0;

static WebServer httpServer(HTTP_PORT);
static WebSocketsServer webSocket(WS_PORT);

// -----------------------------------------------------------------------------
// Clamping & Servo Output Helpers
// -----------------------------------------------------------------------------
static float clampFloat(float value, float minVal, float maxVal) {
  if (value < minVal) return minVal;
  if (value > maxVal) return maxVal;
  return value;
}

static int clampInt(int value, int minVal, int maxVal) {
  if (value < minVal) return minVal;
  if (value > maxVal) return maxVal;
  return value;
}

static int mapLogicalToMicroseconds(const ServoJoint& joint, float logicalDeg) {
  const float clampedDeg = clampFloat(logicalDeg, joint.logicalMin, joint.logicalMax);
  const float span = joint.logicalMax - joint.logicalMin;
  const float normalized = (span > 0.0f) ? ((clampedDeg - joint.logicalMin) / span) : 0.5f;
  const int pulseUs = static_cast<int>(
      joint.minUs + normalized * static_cast<float>(joint.maxUs - joint.minUs) + 0.5f);
  return clampInt(pulseUs, joint.minUs, joint.maxUs);
}

static void writeJointServo(ServoJoint& joint, float logicalDeg) {
  joint.currentDeg = clampFloat(logicalDeg, joint.logicalMin, joint.logicalMax);
  const int pulseUs = mapLogicalToMicroseconds(joint, joint.currentDeg);
  joint.lastPulseUs = pulseUs;
  joint.servo.writeMicroseconds(pulseUs);
}

static void writeGripperState(bool openState) {
  isGripperOpen = openState;
  const float targetGripDeg = clampFloat(
      openState ? GRIPPER_OPEN_DEG : GRIPPER_CLOSE_DEG,
      GRIPPER_PHYSICAL_MIN_DEG,
      GRIPPER_PHYSICAL_MAX_DEG);
  const float normalized = targetGripDeg / 180.0f;
  const int pulseUs = clampInt(
      static_cast<int>(SG_MIN_US + normalized * static_cast<float>(SG_MAX_US - SG_MIN_US) + 0.5f),
      SG_MIN_US,
      SG_MAX_US);
  gripperLastPulseUs = pulseUs;
  gripperServo.writeMicroseconds(pulseUs);
}

static float stepToward(float current, float target, float maxStep) {
  const float delta = target - current;
  if (fabsf(delta) <= maxStep) {
    return target;
  }
  return current + ((delta > 0.0f) ? maxStep : -maxStep);
}

// -----------------------------------------------------------------------------
// Safety & Motion Control Actions
// -----------------------------------------------------------------------------
static void activateEmergencyStop() {
  isEstopActive = true;
  // Freeze stepping immediately by snapping targets to current clamped angles.
  for (int i = 0; i < 4; ++i) {
    joints[i].targetDeg = joints[i].currentDeg;
  }
  webSocket.broadcastTXT("{\"estop\":true}");
}

static void clearEmergencyStop() {
  isEstopActive = false;
  webSocket.broadcastTXT("{\"estop\":false}");
}

static void performHomeReset() {
  // Only return to home pose when not in Emergency Stop.
  if (isEstopActive) {
    webSocket.broadcastTXT("{\"estop\":true}");
    return;
  }

  for (int i = 0; i < 4; ++i) {
    joints[i].targetDeg = 0.0f;
    writeJointServo(joints[i], 0.0f);
  }
  writeGripperState(true); // OPEN
}

// -----------------------------------------------------------------------------
// WebSocket JSON Handling
// -----------------------------------------------------------------------------
static void handleWebSocketJson(uint8_t clientNum, const uint8_t* payload, size_t length) {
#if ARDUINOJSON_VERSION_MAJOR >= 7
  JsonDocument doc;
#else
  StaticJsonDocument<256> doc;
#endif

  const DeserializationError err = deserializeJson(doc, payload, length);
  if (err) {
    webSocket.sendTXT(clientNum, "{\"error\":\"invalid_json\"}");
    return;
  }

  const char* msgType = doc["type"] | "";

  if (strcmp(msgType, "estop") == 0) {
    const bool active = doc["active"] | true;
    if (active) {
      activateEmergencyStop();
    } else {
      clearEmergencyStop();
    }
    return;
  }

  if (strcmp(msgType, "reset") == 0) {
    performHomeReset();
    return;
  }

  if (strcmp(msgType, "control") == 0) {
    // Movement is locked while Emergency Stop is active.
    if (isEstopActive) {
      webSocket.sendTXT(clientNum, "{\"estop\":true}");
      return;
    }

    if (!doc["base"].isNull()) {
      joints[IDX_BASE].targetDeg = clampFloat(
          doc["base"].as<float>(), BASE_MIN_DEG, BASE_MAX_DEG);
    }
    if (!doc["shoulder"].isNull()) {
      joints[IDX_SHOULDER].targetDeg = clampFloat(
          doc["shoulder"].as<float>(), SHOULDER_MIN_DEG, SHOULDER_MAX_DEG);
    }
    if (!doc["elbow"].isNull()) {
      joints[IDX_ELBOW].targetDeg = clampFloat(
          doc["elbow"].as<float>(), ELBOW_MIN_DEG, ELBOW_MAX_DEG);
    }
    if (!doc["wrist"].isNull()) {
      joints[IDX_WRIST].targetDeg = clampFloat(
          doc["wrist"].as<float>(), WRIST_MIN_DEG, WRIST_MAX_DEG);
    }
    if (!doc["speed"].isNull()) {
      speedPercent = clampInt(doc["speed"].as<int>(), 0, 100);
    }
    if (!doc["gripper"].isNull()) {
      const char* gripperStr = doc["gripper"] | "OPEN";
      if (strcmp(gripperStr, "CLOSE") == 0) {
        writeGripperState(false);
      } else if (strcmp(gripperStr, "OPEN") == 0) {
        writeGripperState(true);
      }
    }
    return;
  }

  webSocket.sendTXT(clientNum, "{\"error\":\"unknown_type\"}");
}

static void onWebSocketEvent(uint8_t num, WStype_t type, uint8_t* payload, size_t length) {
  switch (type) {
    case WStype_CONNECTED: {
      if (isEstopActive) {
        webSocket.sendTXT(num, "{\"estop\":true}");
      }
      break;
    }
    case WStype_TEXT:
      handleWebSocketJson(num, payload, length);
      break;
    case WStype_DISCONNECTED:
    case WStype_BIN:
    case WStype_ERROR:
    case WStype_FRAGMENT_TEXT_START:
    case WStype_FRAGMENT_BIN_START:
    case WStype_FRAGMENT:
    case WStype_FRAGMENT_FIN:
    case WStype_PING:
    case WStype_PONG:
      break;
  }
}

// -----------------------------------------------------------------------------
// HTTP /status Endpoint
// -----------------------------------------------------------------------------
static void handleHttpStatus() {
#if ARDUINOJSON_VERSION_MAJOR >= 7
  JsonDocument doc;
#else
  StaticJsonDocument<512> doc;
#endif

  doc["device"] = AP_SSID;
  doc["ap_ip"] = WiFi.softAPIP().toString();
  doc["sta_connected"] = (WiFi.status() == WL_CONNECTED);
  doc["sta_ip"] = (WiFi.status() == WL_CONNECTED) ? WiFi.localIP().toString() : "";
  doc["ws_port"] = WS_PORT;
  doc["ws_clients"] = webSocket.connectedClients();
  doc["estop"] = isEstopActive;
  doc["speed"] = speedPercent;
  doc["gripper"] = isGripperOpen ? "OPEN" : "CLOSE";
  doc["uptime_ms"] = millis();

#if ARDUINOJSON_VERSION_MAJOR >= 7
  JsonObject angles = doc["angles"].to<JsonObject>();
#else
  JsonObject angles = doc.createNestedObject("angles");
#endif
  angles["base"] = joints[IDX_BASE].currentDeg;
  angles["shoulder"] = joints[IDX_SHOULDER].currentDeg;
  angles["elbow"] = joints[IDX_ELBOW].currentDeg;
  angles["wrist"] = joints[IDX_WRIST].currentDeg;

#if ARDUINOJSON_VERSION_MAJOR >= 7
  JsonObject targets = doc["targets"].to<JsonObject>();
#else
  JsonObject targets = doc.createNestedObject("targets");
#endif
  targets["base"] = joints[IDX_BASE].targetDeg;
  targets["shoulder"] = joints[IDX_SHOULDER].targetDeg;
  targets["elbow"] = joints[IDX_ELBOW].targetDeg;
  targets["wrist"] = joints[IDX_WRIST].targetDeg;

#if ARDUINOJSON_VERSION_MAJOR >= 7
  JsonObject pulseUs = doc["pulse_us"].to<JsonObject>();
#else
  JsonObject pulseUs = doc.createNestedObject("pulse_us");
#endif
  pulseUs["base"] = joints[IDX_BASE].lastPulseUs;
  pulseUs["shoulder"] = joints[IDX_SHOULDER].lastPulseUs;
  pulseUs["elbow"] = joints[IDX_ELBOW].lastPulseUs;
  pulseUs["wrist"] = joints[IDX_WRIST].lastPulseUs;
  pulseUs["gripper"] = gripperLastPulseUs;

  String response;
  serializeJson(doc, response);
  httpServer.send(200, "application/json", response);
}

// -----------------------------------------------------------------------------
// Non-Blocking Motion Stepper
// -----------------------------------------------------------------------------
static void updateMotionStepper() {
  const unsigned long now = millis();
  if ((now - lastStepMs) < STEP_INTERVAL_MS) {
    return;
  }
  lastStepMs = now;

  if (isEstopActive || speedPercent <= 0) {
    return;
  }

  // Scale angular step per 20 ms tick smoothly by speed (1..100).
  const float speedFactor = static_cast<float>(speedPercent) / 100.0f;
  const float step360Deg = 0.4f + speedFactor * 9.6f; // ~20 deg/s to ~500 deg/s
  const float step180Deg = 0.2f + speedFactor * 4.8f; // ~10 deg/s to ~250 deg/s

  for (int i = 0; i < 4; ++i) {
    const float span = joints[i].logicalMax - joints[i].logicalMin;
    const float maxStep = (span > 200.0f) ? step360Deg : step180Deg;
    if (fabsf(joints[i].targetDeg - joints[i].currentDeg) > 0.001f) {
      const float nextDeg = stepToward(joints[i].currentDeg, joints[i].targetDeg, maxStep);
      writeJointServo(joints[i], nextDeg);
    }
  }
}

// -----------------------------------------------------------------------------
// Setup & Main Loop
// -----------------------------------------------------------------------------
void setup() {
  Serial.begin(115200);

  // Allocate hardware timers for 50 Hz servo PWM channels.
  ESP32PWM::allocateTimer(0);
  ESP32PWM::allocateTimer(1);
  ESP32PWM::allocateTimer(2);
  ESP32PWM::allocateTimer(3);

  // Attach all 4 arm joints and initialize safely at 0 degrees.
  for (int i = 0; i < 4; ++i) {
    joints[i].servo.setPeriodHertz(SERVO_FREQ_HZ);
    joints[i].servo.attach(joints[i].pin, joints[i].minUs, joints[i].maxUs);
    writeJointServo(joints[i], 0.0f);
  }

  // Attach SG90 gripper and initialize to OPEN.
  gripperServo.setPeriodHertz(SERVO_FREQ_HZ);
  gripperServo.attach(PIN_GRIPPER, SG_MIN_US, SG_MAX_US);
  writeGripperState(true);

  // Configure Access Point (192.168.4.1) with optional Station mode.
  if (ENABLE_STA_MODE) {                                                  
    WiFi.mode(WIFI_AP_STA);                                                                             
    WiFi.begin(STA_SSID, STA_PASSWORD);                                                                       
  } else {
    WiFi.mode(WIFI_AP);
  }

  WiFi.softAPConfig(AP_IP, AP_GATEWAY, AP_SUBNET);
  if (strlen(AP_PASSWORD) >= 8) {
    WiFi.softAP(AP_SSID, AP_PASSWORD);
  } else {
    WiFi.softAP(AP_SSID);
  }

  httpServer.on("/status", HTTP_GET, handleHttpStatus);
  httpServer.begin();

  webSocket.begin();
  webSocket.onEvent(onWebSocketEvent);

  lastStepMs = millis();
  Serial.print("ROVEX-ARM AP started at ");
  Serial.println(WiFi.softAPIP());
}

void loop() {
  httpServer.handleClient();
  webSocket.loop();
  updateMotionStepper();
}
