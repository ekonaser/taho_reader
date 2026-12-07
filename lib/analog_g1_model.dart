import 'dart:typed_data';

import 'package:hive/hive.dart';

part 'analog_g1_model.g.dart';

@HiveType(typeId: 2)
class AnalogG1Database extends HiveObject {
  @HiveField(0)
  late String id;

  @HiveField(1)
  late String name;

  @HiveField(2)
  late DateTime createdAt;

  @HiveField(3)
  late Uint8List identification;

  @HiveField(4)
  late Uint8List drivingLicenseInfo;

  @HiveField(5)
  late Uint8List driverActivityData;

  @HiveField(6)
  late Uint8List vehiclesUsed;

  @HiveField(7)
  late Uint8List places;

  AnalogG1Database({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.identification,
    required this.drivingLicenseInfo,
    required this.driverActivityData,
    required this.vehiclesUsed,
    required this.places,
  });
}
