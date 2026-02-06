#include <Arduino.h>
#include <WiFi.h>
#include <WebServer.h>

// ================= GPIO Pins Output to DE10 =================
// NOTE: 0, 2, 15 are boot-strapping pins on ESP32.
// If you see boot issues, consider changing these to safer GPIOs.
#define PIN_F 16  // Forward
#define PIN_B 17   // Backward
#define PIN_L 18   // Left
#define PIN_R 19   // Right

// ================= WiFi AP settings =================
const char* ssid     = "DE10-CAR";
const char* password = "12345678";

WebServer server(80);
volatile uint8_t cmd = 0;

// ================= HTML control page =================
const char HTML_PAGE[] PROGMEM = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
  <title>DE10 Car Control</title>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <style>
    body { font-family: sans-serif; text-align:center; margin-top:30px; }
    .grid { display:inline-grid; grid-template-columns:100px 100px 100px; gap:10px; }
    button { width:100px; height:100px; font-size:32px; border-radius:12px; }
    .small { font-size:14px; margin-top:15px; color:#444; }
  </style>
</head>
<body>
  <h2>DE10-Lite GPIO Controller</h2>
  <div class="grid">
    <div></div>
    <button ontouchstart="press('W')" ontouchend="release('W')"
            onmousedown="press('W')" onmouseup="release('W')">W</button>
    <div></div>

    <button ontouchstart="press('A')" ontouchend="release('A')"
            onmousedown="press('A')" onmouseup="release('A')">A</button>
    <button onclick="stopAll()">STOP</button>
    <button ontouchstart="press('D')" ontouchend="release('D')"
            onmousedown="press('D')" onmouseup="release('D')">D</button>

    <div></div>
    <button ontouchstart="press('S')" ontouchend="release('S')"
            onmousedown="press('S')" onmouseup="release('S')">S</button>
    <div></div>
  </div>

  <div class="small">
    You can also use keyboard WASD on your laptop.
  </div>

<script>
let state = {W:false, A:false, S:false, D:false};

function buildCmd(){
  let c = 0;
  if(state.W) c |= 0x01;
  if(state.S) c |= 0x02;
  if(state.A) c |= 0x04;
  if(state.D) c |= 0x08;
  return c;
}

function sendCmd(){
  const c = buildCmd();
  fetch(`/cmd?c=${c}`);
}

function press(k){ state[k]=true; sendCmd(); }
function release(k){ state[k]=false; sendCmd(); }
function stopAll(){ state={W:false,A:false,S:false,D:false}; sendCmd(); }

document.addEventListener('keydown', e=>{
  if(e.repeat) return;
  const k = e.key.toUpperCase();
  if(state[k] === false){
    state[k] = true;
    sendCmd();
  }
});
document.addEventListener('keyup', e=>{
  const k = e.key.toUpperCase();
  if(state[k] === true){
    state[k] = false;
    sendCmd();
  }
});
</script>
</body>
</html>
)rawliteral";

// ================= HTTP handlers =================
void handleRoot() {
  server.send(200, "text/html", HTML_PAGE);
}

void handleCmd() {
  if (!server.hasArg("c")) {
    server.send(400, "text/plain", "missing c");
    return;
  }
  cmd = (uint8_t) server.arg("c").toInt();
  server.send(200, "text/plain", "ok");
}

// ================= apply GPIO =================
void updateGPIO(uint8_t c) {
  digitalWrite(PIN_F, (c & 0x01) ? HIGH : LOW);
  digitalWrite(PIN_B, (c & 0x02) ? HIGH : LOW);
  digitalWrite(PIN_L, (c & 0x04) ? HIGH : LOW);
  digitalWrite(PIN_R, (c & 0x08) ? HIGH : LOW);
}

void setup() {
  // Serial debug
  Serial.begin(115200);
  delay(1000);
  Serial.println();
  Serial.println("[SETUP] Booting...");

  // Setup GPIO
  pinMode(PIN_F, OUTPUT);
  pinMode(PIN_B, OUTPUT);
  pinMode(PIN_L, OUTPUT);
  pinMode(PIN_R, OUTPUT);

  digitalWrite(PIN_F, LOW);
  digitalWrite(PIN_B, LOW);
  digitalWrite(PIN_L, LOW);
  digitalWrite(PIN_R, LOW);

  // WiFi AP setup
  WiFi.mode(WIFI_AP);
  bool ap_ok = WiFi.softAP(ssid, password, 1, 0); // channel 1, not hidden

  Serial.print("[WIFI] AP start: ");
  Serial.println(ap_ok ? "OK" : "FAILED");

  Serial.print("[WIFI] AP IP: ");
  Serial.println(WiFi.softAPIP());

  // HTTP server
  server.on("/", handleRoot);
  server.on("/cmd", handleCmd);
  server.begin();
  Serial.println("[HTTP] Server started");
}

void loop() {
  server.handleClient();
  updateGPIO(cmd);
  delay(20);  // ~50 Hz update
}
