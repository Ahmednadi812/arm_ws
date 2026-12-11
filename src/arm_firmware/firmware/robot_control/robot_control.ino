#include <Servo.h>

// Declare Arduino Servo pins
#define SERVO_BASE_PIN 8
#define SERVO_SHOULDER_PIN 9
#define SERVO_ELBOW_PIN 10
#define SERVO_GRIPPER_PIN 11

// Initial resting angles (degrees)
#define BASE_START 90
#define SHOULDER_START 90
#define ELBOW_START 90
#define GRIPPER_START 0

Servo base;
Servo shoulder;
Servo elbow;
Servo gripper;

uint8_t idx = 0;
uint8_t val_idx = 0;
char value[4] = "000";
char chr = ' ';

void reachGoal(Servo &motor, int goal) {
  goal = constrain(goal, 0, 180);
  int current = motor.read();
  if (goal >= current) {
    for (int pos = current; pos <= goal; pos += 1) {
      motor.write(pos);
      delay(5);
    }
  } else {
    for (int pos = current; pos >= goal; pos -= 1) {
      motor.write(pos);
      delay(5);
    }
  }
}

void setup() {
  base.attach(SERVO_BASE_PIN);
  shoulder.attach(SERVO_SHOULDER_PIN);
  elbow.attach(SERVO_ELBOW_PIN);
  gripper.attach(SERVO_GRIPPER_PIN);

  base.write(BASE_START);
  shoulder.write(SHOULDER_START);
  elbow.write(ELBOW_START);
  gripper.write(GRIPPER_START);

  Serial.begin(115200);
  Serial.setTimeout(1);
}

void loop() {
  if (Serial.available()) {
    chr = Serial.read();

    if (chr == 'b') {
      idx = 0;
      val_idx = 0;
    } else if (chr == 's') {
      idx = 1;
      val_idx = 0;
    } else if (chr == 'e') {
      idx = 2;
      val_idx = 0;
    } else if (chr == 'g') {
      idx = 3;
      val_idx = 0;
    } else if (chr == ',') {
      value[val_idx] = '\0';
      int val = constrain(atoi(value), 0, 180);
      if (idx == 0) {
        reachGoal(base, val);
      } else if (idx == 1) {
        reachGoal(shoulder, val);
      } else if (idx == 2) {
        reachGoal(elbow, val);
      } else if (idx == 3) {
        reachGoal(gripper, val);
      }
      val_idx = 0;
      value[0] = '0';
      value[1] = '0';
      value[2] = '0';
      value[3] = '\0';
    } else if (chr >= '0' && chr <= '9' && val_idx < 3) {
      value[val_idx++] = chr;
    }
  }
}
