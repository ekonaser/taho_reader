import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'analog_g1_codec.dart';
import 'analog_g1_model.dart';
import 'taho_parser.dart';
import 'tachograph_country_codes.dart';

class AnalogG1EditorScreen extends StatefulWidget {
  final AnalogG1Database? database;

  const AnalogG1EditorScreen({super.key, this.database});

  @override
  State<AnalogG1EditorScreen> createState() => _AnalogG1EditorScreenState();
}

class _AnalogG1EditorScreenState extends State<AnalogG1EditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _databaseNameController;
  late final TextEditingController _surnameController;
  late final TextEditingController _givenNameController;

  DateTime? _birthday;
  final List<_ActivityDayDraft> _activityDays = [];
  final List<_VehicleDraft> _vehicles = [];
  final List<_PlaceDraft> _places = [];
  final Map<String, String> _invalidNumericValues = {};
  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    final database = widget.database;
    _databaseNameController = TextEditingController(
      text: database?.name ?? 'Analog Data',
    );

    if (database == null) {
      _surnameController = TextEditingController();
      _givenNameController = TextEditingController();
      return;
    }

    final parser = TahoParser();
    final identity = parser.parseCardId(database.identification);
    _surnameController = TextEditingController(text: identity.surname);
    _givenNameController = TextEditingController(text: identity.name);
    _birthday = _decodeBirthday(identity.birthdayRaw);

    for (final day in parser.parseActivities(database.driverActivityData)) {
      _activityDays.add(
        _ActivityDayDraft(
          id: _id(),
          date: _dateOnly(day.date.toLocal()),
          km: day.header.km,
          activities: day.activities
              .map(
                (activity) => _ActivityEntryDraft(
                  id: _id(),
                  timeMinutes: activity.time,
                  activity: activity.activity,
                  slot: activity.slot,
                  crew: activity.crew,
                  card: activity.card,
                ),
              )
              .toList(),
        ),
      );
    }

    for (final day in parser.parseVehicles(database.vehiclesUsed)) {
      for (final vehicle in day.vehicles) {
        _vehicles.add(
          _VehicleDraft(
            id: _id(),
            registration: vehicle.registration,
            startKm: vehicle.startKm,
            endKm: vehicle.endKm,
            startTime: vehicle.startTime.toLocal(),
            endTime: vehicle.endTime.toLocal(),
          ),
        );
      }
    }

    for (final place in parser.parsePlaces(database.places)) {
      _places.add(
        _PlaceDraft(
          id: _id(),
          entryTime: place.entryTime.toLocal(),
          entryType: place.entryTypeDailyWorkPeriod,
          country: place.dailyWorkPeriodCountry,
          region: place.dailyWorkPeriodRegion,
          odometer: place.vehicleOdometerValue,
        ),
      );
    }
  }

  @override
  void dispose() {
    _databaseNameController.dispose();
    _surnameController.dispose();
    _givenNameController.dispose();
    super.dispose();
  }

  int _id() => _nextId++;

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 30, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() => _birthday = _dateOnly(picked));
    }
  }

  Future<DateTime?> _pickDateTime(
    DateTime? current, {
    bool allowBefore2001 = false,
  }) async {
    final now = DateTime.now();
    final initial = current ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: allowBefore2001 ? DateTime(1970, 1, 2) : DateTime(2001),
      lastDate: DateTime(2099, 12, 31),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _pickActivityDate(_ActivityDayDraft day) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: day.date,
      firstDate: DateTime(1970, 1, 2),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => day.date = _dateOnly(picked));
    }
  }

  Future<void> _pickActivityTime(_ActivityEntryDraft entry) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: entry.timeMinutes ~/ 60,
        minute: entry.timeMinutes % 60,
      ),
    );
    if (picked != null && mounted) {
      setState(() => entry.timeMinutes = picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _pickVehicleTime(_VehicleDraft vehicle, bool start) async {
    final picked = await _pickDateTime(
      start ? vehicle.startTime : vehicle.endTime,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        vehicle.startTime = picked;
      } else {
        vehicle.endTime = picked;
      }
    });
  }

  Future<void> _pickPlaceTime(_PlaceDraft place) async {
    final picked = await _pickDateTime(place.entryTime, allowBefore2001: true);
    if (picked != null && mounted) {
      setState(() => place.entryTime = picked);
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_invalidNumericValues.isNotEmpty) {
      _showMessage('Correct the invalid numeric fields before saving.');
      return;
    }
    if (_birthday == null) {
      _showMessage('Choose a birthday before saving.');
      return;
    }
    if (_activityDays.any((day) => day.activities.isEmpty)) {
      _showMessage('Add at least one activity entry to each activity day.');
      return;
    }
    if (_vehicles.any(
      (vehicle) => vehicle.startTime == null || vehicle.endTime == null,
    )) {
      _showMessage('Choose start and end times for every vehicle record.');
      return;
    }
    if (_vehicles.any((vehicle) => vehicle.registration.trim().isEmpty)) {
      _showMessage('Enter a registration number for every vehicle record.');
      return;
    }

    _formKey.currentState!.save();
    try {
      final sections = AnalogG1Codec.encode(
        surname: _surnameController.text.trim(),
        name: _givenNameController.text.trim(),
        birthday: _birthday!,
        activityDays: _activityDays
            .map(
              (day) => AnalogActivityDay(
                date: day.date,
                km: day.km,
                activities: day.activities
                    .map(
                      (entry) => AnalogActivityEntry(
                        timeMinutes: entry.timeMinutes,
                        activity: entry.activity,
                        slot: entry.slot,
                        crew: entry.crew,
                        card: entry.card,
                      ),
                    )
                    .toList(),
              ),
            )
            .toList(),
        vehicles: _vehicles
            .map(
              (vehicle) => AnalogVehicleEntry(
                registration: vehicle.registration,
                startKm: vehicle.startKm,
                endKm: vehicle.endKm,
                startTime: vehicle.startTime!,
                endTime: vehicle.endTime!,
              ),
            )
            .toList(),
        places: _places
            .map(
              (place) => AnalogPlaceEntry(
                entryTime: place.entryTime,
                entryType: place.entryType,
                country: place.country,
                region: place.region,
                odometer: place.odometer,
              ),
            )
            .toList(),
      );
      final existing = widget.database;
      Navigator.of(context).pop(
        AnalogG1Database(
          id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
          name: _databaseNameController.text.trim(),
          createdAt: existing?.createdAt ?? DateTime.now(),
          identification: sections.identification,
          drivingLicenseInfo: sections.drivingLicenseInfo,
          driverActivityData: sections.driverActivityData,
          vehiclesUsed: sections.vehiclesUsed,
          places: sections.places,
        ),
      );
    } on FormatException catch (error) {
      _showMessage(error.message);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.database == null
              ? 'Create Analog Database'
              : 'Edit Analog Database',
        ),
        actions: [
          IconButton(
            tooltip: 'Save analog database',
            onPressed: _save,
            icon: const Icon(Icons.save_outlined),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _buildIdentitySection(),
            _buildActivitySection(),
            _buildVehiclesSection(),
            _buildPlacesSection(),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Save Analog Data'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIdentitySection() {
    return _section(
      title: 'Driver identity',
      children: [
        _textField(
          controller: _databaseNameController,
          label: 'Database name',
          required: true,
        ),
        _textField(
          controller: _surnameController,
          label: 'Surname',
          maxLength: 35,
        ),
        _textField(
          controller: _givenNameController,
          label: 'Given name',
          maxLength: 35,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Birthday'),
          subtitle: Text(
            _birthday == null ? 'Required' : _formatDate(_birthday!),
          ),
          trailing: const Icon(Icons.calendar_month),
          onTap: _pickBirthday,
        ),
      ],
    );
  }

  Widget _buildActivitySection() {
    return _section(
      title: 'Activity data',
      trailing: IconButton(
        tooltip: 'Add activity day',
        onPressed: () {
          setState(() {
            _activityDays.add(
              _ActivityDayDraft(
                id: _id(),
                date: _dateOnly(DateTime.now()),
                km: 0,
              ),
            );
          });
        },
        icon: const Icon(Icons.add_circle_outline),
      ),
      children: [
        if (_activityDays.isEmpty) const Text('No activity days added.'),
        for (final day in _activityDays) _buildActivityDay(day),
      ],
    );
  }

  Widget _buildActivityDay(_ActivityDayDraft day) {
    return Card(
      key: ValueKey('activity-day-${day.id}'),
      child: ExpansionTile(
        maintainState: true,
        initiallyExpanded: true,
        title: Text(_formatDate(day.date)),
        subtitle: Text('${day.activities.length} entries'),
        trailing: IconButton(
          tooltip: 'Remove activity day',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => setState(() {
            _activityDays.remove(day);
          }),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Activity date'),
            subtitle: Text(_formatDate(day.date)),
            trailing: const Icon(Icons.calendar_month),
            onTap: () => _pickActivityDate(day),
          ),
          for (final entry in day.activities) _buildActivityEntry(day, entry),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() {
                day.activities.add(
                  _ActivityEntryDraft(id: _id(), timeMinutes: 0, activity: 0),
                );
              }),
              icon: const Icon(Icons.add),
              label: const Text('Add activity entry'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityEntry(_ActivityDayDraft day, _ActivityEntryDraft entry) {
    const activityNames = ['Rest', 'Availability', 'Work', 'Driving'];
    return Card(
      key: ValueKey('activity-entry-${entry.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () => _pickActivityTime(entry),
                  icon: const Icon(Icons.schedule),
                  label: Text(_formatMinutes(entry.timeMinutes)),
                ),
                IconButton(
                  tooltip: 'Remove activity entry',
                  onPressed: () => setState(() => day.activities.remove(entry)),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            DropdownButtonFormField<int>(
              initialValue: entry.activity,
              decoration: const InputDecoration(labelText: 'Activity'),
              items: List.generate(
                activityNames.length,
                (index) => DropdownMenuItem(
                  value: index,
                  child: Text(activityNames[index]),
                ),
              ),
              onChanged: (value) {
                if (value != null) {
                  setState(() => entry.activity = value);
                }
              },
            ),
            DropdownButtonFormField<int>(
              initialValue: entry.slot,
              decoration: const InputDecoration(labelText: 'Card slot'),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Slot 1')),
                DropdownMenuItem(value: 1, child: Text('Slot 2')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => entry.slot = value);
              },
            ),
            CheckboxListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              title: const Text('Crew'),
              value: entry.crew == 1,
              onChanged: (value) =>
                  setState(() => entry.crew = value == true ? 1 : 0),
            ),
            CheckboxListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              title: const Text('Card'),
              value: entry.card == 1,
              onChanged: (value) =>
                  setState(() => entry.card = value == true ? 1 : 0),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVehiclesSection() {
    return _section(
      title: 'Vehicles used',
      trailing: IconButton(
        tooltip: 'Add vehicle',
        onPressed: () {
          final now = DateTime.now();
          setState(() {
            _vehicles.add(
              _VehicleDraft(
                id: _id(),
                startTime: now,
                endTime: now.add(const Duration(hours: 1)),
              ),
            );
          });
        },
        icon: const Icon(Icons.add_circle_outline),
      ),
      children: [
        if (_vehicles.isEmpty) const Text('No vehicle records added.'),
        for (final vehicle in _vehicles) _buildVehicle(vehicle),
      ],
    );
  }

  Widget _buildVehicle(_VehicleDraft vehicle) {
    return Card(
      key: ValueKey('vehicle-${vehicle.id}'),
      child: ExpansionTile(
        maintainState: true,
        title: Text(
          vehicle.registration.isEmpty
              ? 'Vehicle record'
              : vehicle.registration,
        ),
        subtitle: Text(
          '${_formatDateTime(vehicle.startTime)} – ${_formatDateTime(vehicle.endTime)}',
        ),
        trailing: IconButton(
          tooltip: 'Remove vehicle record',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => setState(() {
            _vehicles.remove(vehicle);
            _removeInvalidNumericFields('vehicle-${vehicle.id}-');
          }),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          _textField(
            label: 'Registration number',
            initialValue: vehicle.registration,
            maxLength: 13,
            required: true,
            onSaved: (value) => vehicle.registration = value,
          ),
          Row(
            children: [
              Expanded(
                child: _integerField(
                  key: ValueKey('vehicle-start-km-${vehicle.id}'),
                  label: 'Start odometer',
                  initialValue: vehicle.startKm,
                  maxValue: 0xFFFFFF,
                  fieldId: 'vehicle-${vehicle.id}-start-km',
                  onSaved: (value) => vehicle.startKm = value,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _integerField(
                  key: ValueKey('vehicle-end-km-${vehicle.id}'),
                  label: 'End odometer',
                  initialValue: vehicle.endKm,
                  maxValue: 0xFFFFFF,
                  fieldId: 'vehicle-${vehicle.id}-end-km',
                  onSaved: (value) => vehicle.endKm = value,
                ),
              ),
            ],
          ),
          _dateTimeTile('Start time', vehicle.startTime, () {
            _pickVehicleTime(vehicle, true);
          }),
          _dateTimeTile('End time', vehicle.endTime, () {
            _pickVehicleTime(vehicle, false);
          }),
        ],
      ),
    );
  }

  Widget _buildPlacesSection() {
    return _section(
      title: 'Places',
      trailing: IconButton(
        tooltip: 'Add place',
        onPressed: () {
          setState(() {
            _places.add(_PlaceDraft(id: _id(), entryTime: DateTime.now()));
          });
        },
        icon: const Icon(Icons.add_circle_outline),
      ),
      children: [
        if (_places.isEmpty) const Text('No place records added.'),
        for (final place in _places) _buildPlace(place),
      ],
    );
  }

  Widget _buildPlace(_PlaceDraft place) {
    return Card(
      key: ValueKey('place-${place.id}'),
      child: ExpansionTile(
        maintainState: true,
        title: Text(_formatDateTime(place.entryTime)),
        subtitle: Text(
          'Type ${place.entryType} · Odometer ${place.odometer} km',
        ),
        trailing: IconButton(
          tooltip: 'Remove place record',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => setState(() {
            _places.remove(place);
            _removeInvalidNumericFields('place-${place.id}-');
          }),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          _dateTimeTile('Place date and time', place.entryTime, () {
            _pickPlaceTime(place);
          }),
          Row(
            children: [
              Expanded(
                child: _integerField(
                  key: ValueKey('place-type-${place.id}'),
                  label: 'Card Insertion/Withdrawal',
                  initialValue: place.entryType,
                  maxValue: 255,
                  fieldId: 'place-${place.id}-type',
                  onSaved: (value) => place.entryType = value,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _integerField(
                  key: ValueKey('place-region-${place.id}'),
                  label: 'Region code',
                  initialValue: place.region,
                  maxValue: 255,
                  fieldId: 'place-${place.id}-region',
                  onSaved: (value) => place.region = value,
                ),
              ),
            ],
          ),
          DropdownButtonFormField<int>(
            key: ValueKey('place-country-${place.id}'),
            initialValue: place.country,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Country code'),
            items: [
              if (!tachographCountryCodes.containsKey(place.country))
                DropdownMenuItem(
                  value: place.country,
                  child: Text('Unknown (${place.country})'),
                ),
              for (final entry in tachographCountryCodes.entries)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text('${entry.value.name}, ${entry.key}'),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => place.country = value);
            },
            onSaved: (value) {
              if (value != null) place.country = value;
            },
          ),
          _integerField(
            key: ValueKey('place-odometer-${place.id}'),
            label: 'Odometer',
            initialValue: place.odometer,
            maxValue: 0xFFFFFF,
            fieldId: 'place-${place.id}-odometer',
            onSaved: (value) => place.odometer = value,
          ),
        ],
      ),
    );
  }

  Widget _section({
    required String title,
    required List<Widget> children,
    Widget? trailing,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ?trailing,
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _textField({
    TextEditingController? controller,
    String? initialValue,
    required String label,
    int? maxLength,
    bool required = false,
    ValueChanged<String>? onSaved,
  }) {
    return TextFormField(
      controller: controller,
      initialValue: controller == null ? initialValue : null,
      decoration: InputDecoration(labelText: label),
      maxLength: maxLength,
      validator: (value) {
        if (required && (value == null || value.trim().isEmpty)) {
          return '$label is required.';
        }
        return null;
      },
      onChanged: onSaved == null ? null : (value) => onSaved(value.trim()),
      onSaved: onSaved == null ? null : (value) => onSaved(value?.trim() ?? ''),
    );
  }

  Widget _integerField({
    required Key key,
    required String label,
    required int initialValue,
    required int maxValue,
    required String fieldId,
    required ValueChanged<int> onSaved,
  }) {
    return TextFormField(
      key: key,
      initialValue: initialValue.toString(),
      decoration: InputDecoration(labelText: label),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      validator: (value) {
        final parsed = int.tryParse(value ?? '');
        if (parsed == null || parsed > maxValue) {
          return 'Enter a value from 0 to $maxValue.';
        }
        return null;
      },
      onChanged: (value) {
        final parsed = int.tryParse(value);
        if (parsed == null || parsed > maxValue) {
          _invalidNumericValues[fieldId] = value;
          return;
        }
        _invalidNumericValues.remove(fieldId);
        onSaved(parsed);
      },
      onSaved: (value) => onSaved(int.parse(value!)),
    );
  }

  void _removeInvalidNumericFields(String prefix) {
    _invalidNumericValues.removeWhere((key, _) => key.startsWith(prefix));
  }

  Widget _dateTimeTile(String label, DateTime? value, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(value == null ? 'Required' : _formatDateTime(value)),
      trailing: const Icon(Icons.schedule),
      onTap: onTap,
    );
  }

  DateTime? _decodeBirthday(List<int> raw) {
    if (raw.length < 4) return null;
    final century = _fromBcd(raw[0]);
    final year = _fromBcd(raw[1]);
    final month = _fromBcd(raw[2]);
    final day = _fromBcd(raw[3]);
    if (century == null || year == null || month == null || day == null) {
      return null;
    }
    try {
      final result = DateTime(century * 100 + year, month, day);
      if (result.month != month || result.day != day) return null;
      return result;
    } on ArgumentError {
      return null;
    }
  }

  int? _fromBcd(int value) {
    final high = (value >> 4) & 0xF;
    final low = value & 0xF;
    if (high > 9 || low > 9) return null;
    return high * 10 + low;
  }

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  static String _formatDateTime(DateTime? date) {
    if (date == null) return 'Required';
    return '${_formatDate(date)} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  static String _formatMinutes(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}

class _ActivityDayDraft {
  final int id;
  DateTime date;
  int km;
  final List<_ActivityEntryDraft> activities;

  _ActivityDayDraft({
    required this.id,
    required this.date,
    required this.km,
    List<_ActivityEntryDraft>? activities,
  }) : activities = activities ?? [];
}

class _ActivityEntryDraft {
  final int id;
  int timeMinutes;
  int activity;
  int slot;
  int crew;
  int card;

  _ActivityEntryDraft({
    required this.id,
    required this.timeMinutes,
    required this.activity,
    this.slot = 0,
    this.crew = 0,
    this.card = 0,
  });
}

class _VehicleDraft {
  final int id;
  String registration;
  int startKm;
  int endKm;
  DateTime? startTime;
  DateTime? endTime;

  _VehicleDraft({
    required this.id,
    this.registration = '',
    this.startKm = 0,
    this.endKm = 0,
    this.startTime,
    this.endTime,
  });
}

class _PlaceDraft {
  final int id;
  DateTime entryTime;
  int entryType;
  int country;
  int region;
  int odometer;

  _PlaceDraft({
    required this.id,
    required this.entryTime,
    this.entryType = 0,
    this.country = 0,
    this.region = 0,
    this.odometer = 0,
  });
}
