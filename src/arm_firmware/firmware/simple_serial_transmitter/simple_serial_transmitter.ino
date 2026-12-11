int counter = 0;

void setup() {
  Serial.begin(115200);
  Serial.setTimeout(1);
}

void loop() {
  Serial.println(counter);
  counter++;
  delay(100);
}
