import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taho_reader/analog_g1_codec.dart';
import 'package:taho_reader/analog_g1_model.dart';
import 'package:taho_reader/taho_parser.dart';

void main() {
  test('encodes the five fixed-size G1 sections for the existing parser', () {
    final sections = AnalogG1Codec.encode(
      surname: 'Driver',
      name: 'Test',
      birthday: DateTime(1990, 2, 3),
      activityDays: [
        AnalogActivityDay(
          date: DateTime.utc(2024, 1, 1),
          km: 100,
          activities: const [
            AnalogActivityEntry(
              timeMinutes: 420,
              activity: 3,
              slot: 1,
              crew: 1,
            ),
            AnalogActivityEntry(timeMinutes: 0, activity: 0),
          ],
        ),
        AnalogActivityDay(
          date: DateTime.utc(2024, 1, 2),
          km: 120,
          activities: const [
            AnalogActivityEntry(timeMinutes: 30, activity: 2, card: 1),
          ],
        ),
      ],
      vehicles: [
        AnalogVehicleEntry(
          registration: 'AB-123-CD',
          startKm: 12000,
          endKm: 12100,
          startTime: DateTime.utc(2024, 1, 1, 8),
          endTime: DateTime.utc(2024, 1, 1, 16),
        ),
      ],
      places: [
        AnalogPlaceEntry(
          entryTime: DateTime.utc(2024, 1, 1, 8),
          entryType: 1,
          country: 42,
          region: 7,
          odometer: 12000,
        ),
      ],
    );

    expect(sections.identification.length, 143);
    expect(sections.drivingLicenseInfo.length, 53);
    expect(sections.driverActivityData.length, 13780);
    expect(sections.vehiclesUsed.length, 6107);
    expect(sections.places.length, 2354);

    final database = AnalogG1Database(
      id: 'test',
      name: 'Test analog data',
      createdAt: DateTime.utc(2024),
      identification: sections.identification,
      drivingLicenseInfo: sections.drivingLicenseInfo,
      driverActivityData: sections.driverActivityData,
      vehiclesUsed: sections.vehiclesUsed,
      places: sections.places,
    );
    AnalogG1Codec.validateSections(database);

    final parser = TahoParser();
    final identity = parser.parseCardId(sections.identification);
    expect(identity.cardNumber, '');
    expect(identity.issuer, '');
    expect(identity.country, '');
    expect(identity.dateIssued, DateTime.utc(1970, 1, 1));
    expect(identity.startDate, DateTime.utc(1970, 1, 1));
    expect(identity.expiryDate, DateTime.utc(1970, 1, 1));
    expect(identity.surname, 'Driver');
    expect(identity.name, 'Test');
    expect(identity.birthdayRaw, [0x19, 0x90, 0x02, 0x03]);
    expect(sections.identification.sublist(1, 17), everyElement(0x20));
    expect(sections.identification.sublist(18, 53), everyElement(0x20));
    expect(sections.identification.sublist(53, 65), everyElement(0));
    expect(sections.identification.sublist(141, 143), everyElement(0x20));
    expect(sections.drivingLicenseInfo, everyElement(0x20));
    final license = parser.parseDriverLicense(sections.drivingLicenseInfo);
    expect(license.issuingAuthority, '');
    expect(license.issuingNation, '');
    expect(license.licenseNumber, '');

    final activities = parser.parseActivities(sections.driverActivityData);
    expect(activities, hasLength(2));
    final janFirst = activities.firstWhere((day) => day.date.toUtc().day == 1);
    expect(janFirst.header.km, 100);
    expect(janFirst.activities.map((entry) => entry.activity), [0, 3]);
    expect(janFirst.activities[1].time, 420);
    expect(janFirst.activities[1].slot, 1);
    expect(janFirst.activities[1].crew, 1);

    final parsedVehicles = parser.parseVehicles(sections.vehiclesUsed);
    expect(parsedVehicles, hasLength(1));
    expect(parsedVehicles.single.vehicles.single.registration, 'AB-123-CD');
    expect(parsedVehicles.single.vehicles.single.endKm, 12100);

    final parsedPlaces = parser.parsePlaces(sections.places);
    expect(parsedPlaces, hasLength(1));
    expect(parsedPlaces.single.dailyWorkPeriodCountry, 42);
    expect(parsedPlaces.single.vehicleOdometerValue, 12000);
  });

  test('rejects invalid activity values and malformed section lengths', () {
    expect(
      () => AnalogG1Codec.encode(
        surname: '',
        name: '',
        birthday: DateTime(1990, 1, 1),
        activityDays: [
          AnalogActivityDay(
            date: DateTime.utc(2024),
            km: 0,
            activities: const [
              AnalogActivityEntry(timeMinutes: 0, activity: 4),
            ],
          ),
        ],
        vehicles: const [],
        places: const [],
      ),
      throwsFormatException,
    );

    final database = AnalogG1Database(
      id: 'test',
      name: 'Test',
      createdAt: DateTime.utc(2024),
      identification: Uint8List(142),
      drivingLicenseInfo: Uint8List(53),
      driverActivityData: Uint8List(13780),
      vehiclesUsed: Uint8List(6107),
      places: Uint8List(2354),
    );
    expect(
      () => AnalogG1Codec.validateSections(database),
      throwsFormatException,
    );

    final malformedActivities = Uint8List(13780)
      ..[0] = 0
      ..[1] = 1;
    final malformedDatabase = AnalogG1Database(
      id: 'malformed',
      name: 'Malformed',
      createdAt: DateTime.utc(2024),
      identification: Uint8List(143),
      drivingLicenseInfo: Uint8List(53),
      driverActivityData: malformedActivities,
      vehiclesUsed: Uint8List(6107),
      places: Uint8List(2354),
    );
    expect(
      () => AnalogG1Codec.validateSections(malformedDatabase),
      throwsFormatException,
    );
  });
}
