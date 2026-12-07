// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'analog_g1_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class AnalogG1DatabaseAdapter extends TypeAdapter<AnalogG1Database> {
  @override
  final int typeId = 2;

  @override
  AnalogG1Database read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return AnalogG1Database(
      id: fields[0] as String,
      name: fields[1] as String,
      createdAt: fields[2] as DateTime,
      identification: fields[3] as Uint8List,
      drivingLicenseInfo: fields[4] as Uint8List,
      driverActivityData: fields[5] as Uint8List,
      vehiclesUsed: fields[6] as Uint8List,
      places: fields[7] as Uint8List,
    );
  }

  @override
  void write(BinaryWriter writer, AnalogG1Database obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.createdAt)
      ..writeByte(3)
      ..write(obj.identification)
      ..writeByte(4)
      ..write(obj.drivingLicenseInfo)
      ..writeByte(5)
      ..write(obj.driverActivityData)
      ..writeByte(6)
      ..write(obj.vehiclesUsed)
      ..writeByte(7)
      ..write(obj.places);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AnalogG1DatabaseAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
