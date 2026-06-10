#include <Wire.h>
#include <SPI.h>
#include <SD.h>
#include <Adafruit_INA219.h>
#include <RTClib.h>

Adafruit_INA219 ina219;
RTC_DS3231 rtc;

const int chipSelect = 10;
const unsigned long logInterval = 30000;

unsigned long lastLogTime = 0;

float totalEnergy_Wh = 0;
float totalCharge_mAh = 0;

void setup() {
  Serial.begin(9600);
  delay(1500);
  Wire.begin();

  Serial.println(F("SOLAR BATTERY LOGGER"));

  if (!ina219.begin()) {
    Serial.println(F("INA219 FAIL"));
    while (1);
  }
  Serial.println(F("INA219 OK"));

  if (!rtc.begin()) {
    Serial.println(F("RTC FAIL"));
    while (1);
  }
  Serial.println(F("RTC OK"));

  // Use once only if RTC time is wrong.
  // Upload once, then comment again and upload again.
  // rtc.adjust(DateTime(F(__DATE__), F(__TIME__)));

  if (!SD.begin(chipSelect)) {
    Serial.println(F("SD FAIL"));
    while (1);
  }
  Serial.println(F("SD OK"));

  if (!SD.exists("charge.csv")) {
    File file = SD.open("charge.csv", FILE_WRITE);
    if (file) {
      file.println(F("Date,Time,Voltage_V,Current_mA,Power_W,Energy_Interval_Wh,Total_Energy_Wh,Charge_Interval_mAh,Total_Charge_mAh,Solar_Output_Status"));
      file.close();
      Serial.println(F("CSV CREATED: charge.csv"));
    } else {
      Serial.println(F("CSV CREATE FAIL"));
    }
  }

  Serial.println(F("SYSTEM READY"));
}

void loop() {
  if (millis() - lastLogTime >= logInterval) {
    lastLogTime = millis();

    DateTime now = rtc.now();

    float voltage = ina219.getBusVoltage_V();
    float current_mA = ina219.getCurrent_mA();

    if (current_mA < 0) {
      current_mA = -current_mA;
    }

    float power_W = (voltage * current_mA) / 1000.0;

    float intervalHours = logInterval / 3600000.0;

    float energyInterval_Wh = power_W * intervalHours;
    totalEnergy_Wh += energyInterval_Wh;

    float chargeInterval_mAh = current_mA * intervalHours;
    totalCharge_mAh += chargeInterval_mAh;

    const char* solarOutputStatus;

    if (power_W < 0.001) {
      solarOutputStatus = "Very low solar output";
    } else if (power_W < 0.01) {
      solarOutputStatus = "Low solar output";
    } else if (power_W < 0.05) {
      solarOutputStatus = "Moderate solar output";
    } else {
      solarOutputStatus = "High solar output";
    }

    Serial.println(F("--------------------------------"));

    Serial.print(F("Time: "));
    printDateTime(now);
    Serial.println();

    Serial.print(F("Voltage: "));
    Serial.print(voltage, 2);
    Serial.println(F(" V"));

    Serial.print(F("Current: "));
    Serial.print(current_mA, 2);
    Serial.println(F(" mA"));

    Serial.print(F("Power: "));
    Serial.print(power_W, 4);
    Serial.println(F(" W"));

    Serial.print(F("Energy This Interval: "));
    Serial.print(energyInterval_Wh, 6);
    Serial.println(F(" Wh"));

    Serial.print(F("Total Energy Supplied: "));
    Serial.print(totalEnergy_Wh, 4);
    Serial.println(F(" Wh"));

    Serial.print(F("Charge This Interval: "));
    Serial.print(chargeInterval_mAh, 4);
    Serial.println(F(" mAh"));

    Serial.print(F("Total Charge Supplied: "));
    Serial.print(totalCharge_mAh, 2);
    Serial.println(F(" mAh"));

    Serial.print(F("Solar Output Status: "));
    Serial.println(solarOutputStatus);

    File file = SD.open("charge.csv", FILE_WRITE);

    if (file) {
      writeDate(file, now);
      file.print(',');

      writeTime(file, now);
      file.print(',');

      file.print(voltage, 2);
      file.print(',');

      file.print(current_mA, 2);
      file.print(',');

      file.print(power_W, 4);
      file.print(',');

      file.print(energyInterval_Wh, 6);
      file.print(',');

      file.print(totalEnergy_Wh, 4);
      file.print(',');

      file.print(chargeInterval_mAh, 4);
      file.print(',');

      file.print(totalCharge_mAh, 2);
      file.print(',');

      file.println(solarOutputStatus);

      file.close();

      Serial.println(F("Saved to SD: charge.csv"));
    } else {
      Serial.println(F("SD write failed"));
    }
  }
}

void printDateTime(DateTime dt) {
  Serial.print(dt.year());
  Serial.print('/');
  if (dt.month() < 10) Serial.print('0');
  Serial.print(dt.month());
  Serial.print('/');
  if (dt.day() < 10) Serial.print('0');
  Serial.print(dt.day());
  Serial.print(' ');
  if (dt.hour() < 10) Serial.print('0');
  Serial.print(dt.hour());
  Serial.print(':');
  if (dt.minute() < 10) Serial.print('0');
  Serial.print(dt.minute());
  Serial.print(':');
  if (dt.second() < 10) Serial.print('0');
  Serial.print(dt.second());
}

void writeDate(File &file, DateTime dt) {
  file.print(dt.year());
  file.print('-');
  if (dt.month() < 10) file.print('0');
  file.print(dt.month());
  file.print('-');
  if (dt.day() < 10) file.print('0');
  file.print(dt.day());
}

void writeTime(File &file, DateTime dt) {
  if (dt.hour() < 10) file.print('0');
  file.print(dt.hour());
  file.print(':');
  if (dt.minute() < 10) file.print('0');
  file.print(dt.minute());
  file.print(':');
  if (dt.second() < 10) file.print('0');
  file.print(dt.second());
}