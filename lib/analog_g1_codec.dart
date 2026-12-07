import 'dart:convert';
import 'dart:typed_data';

import 'analog_g1_model.dart';

class AnalogActivityEntry {
  final int timeMinutes;
  final int activity;
  final int slot;
  final int crew;
  final int card;

  const AnalogActivityEntry({
    required this.timeMinutes,
    required this.activity,
    this.slot = 0,
    this.crew = 0,
    this.card = 0,
  });
}

class AnalogActivityDay {
  final DateTime date;
  final int km;
  final List<AnalogActivityEntry> activities;

  const AnalogActivityDay({
    required this.date,
    required this.km,
    required this.activities,
  });
}

class AnalogVehicleEntry {
  final String registration;
  final int startKm;
  final int endKm;
  final DateTime startTime;
  final DateTime endTime;

  const AnalogVehicleEntry({
    required this.registration,
    required this.startKm,
    required this.endKm,
    required this.startTime,
    required this.endTime,
  });
}

class AnalogPlaceEntry {
  final DateTime entryTime;
  final int entryType;
  final int country;
  final int region;
  final int odometer;

  const AnalogPlaceEntry({
    required this.entryTime,
    required this.entryType,
    required this.country,
    required this.region,
    required this.odometer,
  });
}

class AnalogG1Sections {
  final Uint8List identification;
  final Uint8List drivingLicenseInfo;
  final Uint8List driverActivityData;
  final Uint8List vehiclesUsed;
  final Uint8List places;

  const AnalogG1Sections({
    required this.identification,
    required this.drivingLicenseInfo,
    required this.driverActivityData,
    required this.vehiclesUsed,
    required this.places,
  });
}

class AnalogG1Codec {
  static const int _blankByte = 0x20;
  static const int identificationLength = 143;
  static const int drivingLicenseInfoLength = 53;
  static const int driverActivityDataLength = 13780;
  static const int vehiclesUsedLength = 6107;
  static const int placesLength = 2354;

  static AnalogG1Sections encode({
    required String surname,
    required String name,
    required DateTime birthday,
    required List<AnalogActivityDay> activityDays,
    required List<AnalogVehicleEntry> vehicles,
    required List<AnalogPlaceEntry> places,
  }) {
    return AnalogG1Sections(
      identification: _encodeIdentification(
        surname: surname,
        name: name,
        birthday: birthday,
      ),
      drivingLicenseInfo: _encodeDrivingLicenseInfo(),
      driverActivityData: _encodeActivities(activityDays),
      vehiclesUsed: _encodeVehicles(vehicles),
      places: _encodePlaces(places),
    );
  }

  static void validateSections(AnalogG1Database database) {
    _requireLength(
      database.identification,
      identificationLength,
      'EF.IDENTIFICATION',
    );
    _requireLength(
      database.drivingLicenseInfo,
      drivingLicenseInfoLength,
      'EF.DRIVING_LICENSE_INFO',
    );
    _requireLength(
      database.driverActivityData,
      driverActivityDataLength,
      'EF.DRIVER_ACTIVITY_DATA',
    );
    _requireLength(
      database.vehiclesUsed,
      vehiclesUsedLength,
      'EF.VEHICLES_USED',
    );
    _requireLength(database.places, placesLength, 'EF.PLACES');
    final maximumPlacePointer = (placesLength - 1) ~/ 10 - 1;
    if (database.places[0] > maximumPlacePointer) {
      throw const FormatException('EF.PLACES contains an invalid pointer.');
    }
    _validateActivityRing(database.driverActivityData);
  }

  static Uint8List _encodeIdentification({
    required String surname,
    required String name,
    required DateTime birthday,
  }) {
    if (birthday.year < 0 || birthday.year > 9999) {
      throw const FormatException('Birthday year must contain four digits.');
    }
    final data = Uint8List(identificationLength);
    _fillWithSpaces(data, 1, 16);
    _fillWithSpaces(data, 18, 35);
    _writeUint32(data, 53, 0);
    _writeUint32(data, 57, 0);
    _writeUint32(data, 61, 0);
    _writeText(data, 66, 35, surname, 'Surname');
    _writeText(data, 102, 35, name, 'Given name');
    final year = birthday.year.toString().padLeft(4, '0');
    data.setRange(137, 141, <int>[
      _bcd(int.parse(year.substring(0, 2))),
      _bcd(int.parse(year.substring(2, 4))),
      _bcd(birthday.month),
      _bcd(birthday.day),
    ]);
    _fillWithSpaces(data, 141, 2);
    return data;
  }

  static Uint8List _encodeDrivingLicenseInfo() {
    final data = Uint8List(drivingLicenseInfoLength);
    data.fillRange(0, data.length, _blankByte);
    return data;
  }

  static Uint8List _encodeActivities(List<AnalogActivityDay> days) {
    const ringSize = driverActivityDataLength - 4;
    final sortedDays = List<AnalogActivityDay>.of(days)
      ..sort((a, b) => _dayKey(a.date).compareTo(_dayKey(b.date)));
    final keys = <String>{};
    final recordLengths = <int>[];
    var requiredBytes = 0;

    for (final day in sortedDays) {
      final key = _dayKey(day.date);
      if (!keys.add(key)) {
        throw FormatException('Activity date $key is entered more than once.');
      }
      _checkUnsigned(day.km, 16, 'Daily kilometres');
      if (day.activities.length > 0xFFFF) {
        throw const FormatException('An activity day has too many entries.');
      }
      for (final activity in day.activities) {
        _checkUnsigned(activity.timeMinutes, 11, 'Activity time');
        if (activity.timeMinutes >= 1440) {
          throw const FormatException('Activity time must be within one day.');
        }
        _checkUnsigned(activity.activity, 2, 'Activity type');
        _checkUnsigned(activity.slot, 1, 'Card slot');
        _checkUnsigned(activity.crew, 1, 'Crew status');
        _checkUnsigned(activity.card, 1, 'Card status');
      }
      final length = 14 + day.activities.length * 2;
      recordLengths.add(length);
      requiredBytes += length;
    }

    if (requiredBytes >= ringSize) {
      throw const FormatException('Activity data exceeds the G1 storage capacity.');
    }

    final output = Uint8List(driverActivityDataLength);
    if (sortedDays.isEmpty) return output;

    final ring = Uint8List(ringSize);
    var offset = 0;
    final recordOffsets = <int>[];
    final data = ByteData.sublistView(ring);

    for (var i = 0; i < sortedDays.length; i++) {
      final day = sortedDays[i];
      final recordLength = recordLengths[i];
      final previousLength = i == 0 ? recordLength : recordLengths[i - 1];
      final sortedActivities = List<AnalogActivityEntry>.of(day.activities)
        ..sort((a, b) => a.timeMinutes.compareTo(b.timeMinutes));
      recordOffsets.add(offset);
      data.setUint16(offset, previousLength, Endian.big);
      data.setUint16(offset + 2, recordLength, Endian.big);
      data.setUint32(offset + 4, _epoch(day.date, 'Activity date'), Endian.big);
      data.setUint16(offset + 8, day.activities.length, Endian.big);
      data.setUint16(offset + 10, day.km, Endian.big);

      for (var j = 0; j < sortedActivities.length; j++) {
        final entry = sortedActivities[j];
        final packed = (entry.slot << 15) |
            (entry.crew << 14) |
            ((entry.card == 0 ? 1 : 0) << 13) |
            (entry.activity << 11) |
            entry.timeMinutes;
        data.setUint16(offset + 14 + j * 2, packed, Endian.big);
      }
      offset += recordLength;
    }

    final latestOffset = recordOffsets.last;
    final oldestSentinel = (recordOffsets.first - recordLengths.first + ringSize) %
        ringSize;
    final pointers = ByteData.sublistView(output);
    pointers.setUint16(0, oldestSentinel, Endian.big);
    pointers.setUint16(2, latestOffset, Endian.big);
    output.setRange(4, output.length, ring);
    return output;
  }

  static Uint8List _encodeVehicles(List<AnalogVehicleEntry> vehicles) {
    const recordLength = 31;
    final maxEntries = vehiclesUsedLength ~/ recordLength;
    if (vehicles.length > maxEntries) {
      throw FormatException('Vehicles exceed the G1 limit of $maxEntries records.');
    }

    final data = Uint8List(vehiclesUsedLength);
    final bytes = ByteData.sublistView(data);
    for (var i = 0; i < vehicles.length; i++) {
      final vehicle = vehicles[i];
      final offset = i * recordLength;
      _writeUint16(data, offset, i + 1);
      _writeUint24(data, offset + 2, vehicle.startKm, 'Start odometer');
      _writeUint24(data, offset + 5, vehicle.endKm, 'End odometer');
      _validateEpoch(vehicle.startTime, 'Vehicle start time');
      _validateEpoch(vehicle.endTime, 'Vehicle end time');
      bytes.setUint32(offset + 8, _epoch(vehicle.startTime, 'Vehicle start time'),
          Endian.big);
      bytes.setUint32(offset + 12, _epoch(vehicle.endTime, 'Vehicle end time'),
          Endian.big);
      _writeText(data, offset + 18, 13, vehicle.registration, 'Registration');
    }
    return data;
  }

  static Uint8List _encodePlaces(List<AnalogPlaceEntry> places) {
    const recordLength = 10;
    final maxEntries = (placesLength - 1) ~/ recordLength;
    if (places.length > maxEntries) {
      throw FormatException('Places exceed the G1 limit of $maxEntries records.');
    }

    final data = Uint8List(placesLength);
    final sortedPlaces = List<AnalogPlaceEntry>.of(places)
      ..sort((a, b) => a.entryTime.compareTo(b.entryTime));
    if (sortedPlaces.isNotEmpty) {
      data[0] = sortedPlaces.length - 1;
    }
    final bytes = ByteData.sublistView(data);
    for (var i = 0; i < sortedPlaces.length; i++) {
      final place = sortedPlaces[i];
      final offset = 1 + i * recordLength;
      bytes.setUint32(offset, _epoch(place.entryTime, 'Place date'), Endian.big);
      _writeUint8(data, offset + 4, place.entryType, 'Place type');
      _writeUint8(data, offset + 5, place.country, 'Country code');
      _writeUint8(data, offset + 6, place.region, 'Region code');
      _writeUint24(data, offset + 7, place.odometer, 'Place odometer');
    }
    return data;
  }

  static void _writeText(
    Uint8List output,
    int offset,
    int length,
    String value,
    String label,
  ) {
    List<int> encoded;
    try {
      encoded = latin1.encode(value);
    } on FormatException {
      throw FormatException('$label must contain Latin-1 characters only.');
    }
    if (encoded.length > length) {
      throw FormatException('$label is limited to $length characters.');
    }
    output.setRange(offset, offset + encoded.length, encoded);
  }

  static void _fillWithSpaces(Uint8List output, int offset, int length) {
    output.fillRange(offset, offset + length, _blankByte);
  }

  static void _writeUint8(
    Uint8List output,
    int offset,
    int value,
    String label,
  ) {
    _checkUnsigned(value, 8, label);
    output[offset] = value;
  }

  static void _writeUint16(Uint8List output, int offset, int value) {
    _checkUnsigned(value, 16, 'G1 16-bit value');
    ByteData.sublistView(output).setUint16(offset, value, Endian.big);
  }

  static void _writeUint24(
    Uint8List output,
    int offset,
    int value,
    String label,
  ) {
    _checkUnsigned(value, 24, label);
    output[offset] = (value >> 16) & 0xFF;
    output[offset + 1] = (value >> 8) & 0xFF;
    output[offset + 2] = value & 0xFF;
  }

  static void _writeUint32(Uint8List output, int offset, int value) {
    ByteData.sublistView(output).setUint32(offset, value, Endian.big);
  }

  static int _epoch(DateTime date, String label) {
    final seconds = date.toUtc().millisecondsSinceEpoch ~/ 1000;
    if (seconds == 0) {
      throw FormatException('$label must be after the Unix epoch.');
    }
    _checkUnsigned(seconds, 32, label);
    return seconds;
  }

  static void _validateEpoch(DateTime date, String label) {
    _epoch(date, label);
  }

  static String _dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static int _bcd(int value) => ((value ~/ 10) << 4) | (value % 10);

  static void _requireLength(Uint8List data, int length, String section) {
    if (data.length != length) {
      throw FormatException(
        '$section must be exactly $length bytes (found ${data.length}).',
      );
    }
  }

  static void _validateActivityRing(Uint8List data) {
    const ringSize = driverActivityDataLength - 4;
    final pointers = ByteData.sublistView(data);
    final oldestSentinel = pointers.getUint16(0, Endian.big);
    var currentOffset = pointers.getUint16(2, Endian.big);
    if (oldestSentinel >= ringSize || currentOffset >= ringSize) {
      throw const FormatException('Activity data contains an invalid pointer.');
    }

    final ring = data.sublist(4);
    int readUint16(int offset) =>
        (ring[offset % ringSize] << 8) | ring[(offset + 1) % ringSize];

    var recordsRead = 0;
    while (currentOffset != oldestSentinel) {
      if (++recordsRead > ringSize ~/ 14) {
        throw const FormatException('Activity data contains a circular pointer.');
      }

      final previousLength = readUint16(currentOffset);
      final currentLength = readUint16(currentOffset + 2);
      final activityCount = readUint16(currentOffset + 8);
      if (currentLength < 14 ||
          currentLength > ringSize ||
          currentLength != 14 + activityCount * 2 ||
          previousLength < 14 ||
          previousLength > ringSize) {
        throw const FormatException('Activity data contains an invalid record.');
      }

      currentOffset = (currentOffset - previousLength) % ringSize;
      if (currentOffset < 0) currentOffset += ringSize;
    }
  }

  static void _checkUnsigned(int value, int bits, String label) {
    if (value < 0 || value >= (1 << bits)) {
      throw FormatException('$label must be between 0 and ${(1 << bits) - 1}.');
    }
  }
}
