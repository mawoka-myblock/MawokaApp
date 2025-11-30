import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

enum ScreenType { landing, notSupported, connected }

class TdFreeScreen extends StatefulWidget {
  final BluetoothDevice device;

  const TdFreeScreen({super.key, required this.device});

  @override
  State<TdFreeScreen> createState() => _TdFreeScreenState();
}

class _TdFreeScreenState extends State<TdFreeScreen> {
  ScreenType screenType = ScreenType.landing;

  // Reading data
  String td = '';
  String? color;
  String? confidence;

  BluetoothCharacteristic? readingChar;
  BluetoothService? tdService;

  StreamSubscription<List<int>>? _readingSub;
  StreamSubscription<BluetoothConnectionState>? _stateSub;

  @override
  void initState() {
    super.initState();
    connect();
  }

  Future<void> connect() async {
    // inits connection and sets listener to disconnect
    try {
      await widget.device.connect(autoConnect: false, license: License.free);
      setState(() => screenType = ScreenType.connected);

      td = 'Loading...';
      await _subscribeToReadings();
    } catch (e) {
      print('Connection failed: $e');
      // Optional: show dialog
    }
    _stateSub = widget.device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        // Device disconnected: go back to main screen
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text("Device disconnected")));
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    });
  }

  Future<void> _subscribeToReadings() async {
    // is called after connection
    const serviceUuid = "ad91b201-7347-4047-9e17-3bed82d75f9d";
    const charUuid = "503de214-8682-46c4-828f-d59144da41bf";

    tdService = await widget.device.discoverServices().then(
      (services) =>
          services.firstWhere((s) => s.uuid.toString() == serviceUuid),
    );

    readingChar = tdService!.characteristics.firstWhere(
      (c) => c.uuid.toString() == charUuid,
    );

    await readingChar!.setNotifyValue(true);

    _readingSub = readingChar!.lastValueStream.listen((value) {
      final d = utf8.decode(value);
      if (d == 'no_filament') {
        setState(() {
          td = 'No Filament';
          color = null;
          confidence = null;
        });
      } else {
        final parts = d.split(',');
        setState(() {
          td = parts[0];
          color = parts.length > 1 ? parts[1] : null;
          confidence = parts.length > 2 ? parts[2] : null;
        });
      }
    });
  }

  Future<Map<String, dynamic>> readVersion() async {
    if (tdService == null) return {};
    const versionUuid = "22b04805-d0aa-42f1-8db3-de7f6d201df1";
    final versionChar = tdService!.characteristics.firstWhere(
      (c) => c.uuid.toString() == versionUuid,
    );

    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final val = await versionChar.read();
        return json.decode(utf8.decode(val)) as Map<String, dynamic>;
      } catch (e) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }
    return {};
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _readingSub?.cancel();
    widget.device.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content;

    switch (screenType) {
      case ScreenType.landing:
        content = Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const Text(
              "Connecting...",
              style: TextStyle(fontSize: 28),
              textAlign: TextAlign.center,
            ),
          ],
        );
        break;

      case ScreenType.notSupported:
        content = Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Text(
              "Your platform doesn't support Bluetooth Web APIs",
              textAlign: TextAlign.center,
            ),
            Text("Supported on Android, MacOS, Windows, Chrome OS"),
          ],
        );
        break;

      case ScreenType.connected:
        content = Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text("Connected!", style: TextStyle(fontSize: 32)),
            const SizedBox(height: 16),
            Text(td, style: const TextStyle(fontSize: 24)),
            if (color != null)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                width: 100,
                height: 24,
                color: Color(int.parse("0xff${color!.replaceFirst('#', '')}")),
              ),
            if (color != null) Text(color!),
            if (confidence != null) Text("Confidence: $confidence%"),
            const SizedBox(height: 24),
            FutureBuilder<Map<String, dynamic>>(
              future: readVersion(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const SizedBox.shrink();
                final data = snapshot.data!;
                return Text(
                  "Version: ${data['version'] ?? ''}, color: ${data['color_available'] ?? ''}",
                );
              },
            ),
            ElevatedButton(
              onPressed: color == null
                  ? null
                  : () {
                      if (readingChar != null && tdService != null) {
                        final commandChar = tdService!.characteristics
                            .firstWhere(
                              (c) =>
                                  c.uuid.toString() ==
                                  "7901fbd6-e7fe-421d-9a75-b91004c94654",
                            );
                        final multiplierChar = tdService!.characteristics
                            .firstWhere(
                              (c) =>
                                  c.uuid.toString() ==
                                  "11223344-5566-7788-9900-d123b56dd1ff",
                            );
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CalibrationScreen(
                              device: widget.device,
                              notifyChar: readingChar!,
                              commandChar: commandChar,
                              multiplierChar: multiplierChar,
                            ),
                          ),
                        );
                      }
                    },
              child: const Text("Open Calibration"),
            ),
          ],
        );
        break;
    }

    return Scaffold(
      body: Center(
        child: Padding(padding: const EdgeInsets.all(16.0), child: content),
      ),
    );
  }
}

class CalibrationScreen extends StatefulWidget {
  final BluetoothDevice device;
  final BluetoothCharacteristic notifyChar;
  final BluetoothCharacteristic multiplierChar;
  final BluetoothCharacteristic commandChar;

  const CalibrationScreen({
    super.key,
    required this.device,
    required this.notifyChar,
    required this.commandChar,
    required this.multiplierChar,
  });

  @override
  State createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  Map<String, double> rgbMult = {
    'red': 1.0,
    'green': 1.0,
    'blue': 1.0,
    'brightness': 1.0,
  };
  Map<String, int> referenceRGB = {'r': 127, 'g': 127, 'b': 127};

  bool isCalibrating = false;
  StreamSubscription<List>? _notifySub;

  @override
  void initState() {
    super.initState();
    _loadMultipliers();
    _subscribeToNotify();
  }

  Future _loadMultipliers() async {
    try {
      final value = await widget.multiplierChar.read();
      final jsonStr = utf8.decode(value);
      final data = json.decode(jsonStr);

      setState(() {
        rgbMult['red'] = (data['red'] ?? 1.0).toDouble();
        rgbMult['green'] = (data['green'] ?? 1.0).toDouble();
        rgbMult['blue'] = (data['blue'] ?? 1.0).toDouble();
        rgbMult['brightness'] = (data['brightness'] ?? 1.0).toDouble();
        referenceRGB['r'] = data['reference_r'] ?? 127;
        referenceRGB['g'] = data['reference_g'] ?? 127;
        referenceRGB['b'] = data['reference_b'] ?? 127;
      });
    } catch (e) {
      debugPrint("Failed to load multipliers: $e");
    }
  }

  void _subscribeToNotify() {
    _notifySub = widget.notifyChar.lastValueStream.listen((value) {
      final str = utf8.decode(value);
      if (str.startsWith('S')) {
        // Auto-calibration response
        try {
          final data = json.decode(str.substring(1));
          setState(() {
            rgbMult['red'] = (data['red'] ?? rgbMult['red'])?.toDouble() ?? 1.0;
            rgbMult['green'] =
                (data['green'] ?? rgbMult['green'])?.toDouble() ?? 1.0;
            rgbMult['blue'] =
                (data['blue'] ?? rgbMult['blue'])?.toDouble() ?? 1.0;
            rgbMult['brightness'] =
                (data['brightness'] ?? rgbMult['brightness'])?.toDouble() ??
                1.0;
          });
        } catch (e) {
          debugPrint("Failed parsing auto-calibration response: $e");
        } finally {
          setState(() => isCalibrating = false);
        }
      }
    });
  }

  Future _saveMultipliers() async {
    final data = {
      'red': rgbMult['red'],
      'green': rgbMult['green'],
      'blue': rgbMult['blue'],
      'brightness': rgbMult['brightness'],
      'reference_r': referenceRGB['r'],
      'reference_g': referenceRGB['g'],
      'reference_b': referenceRGB['b'],
    };
    final jsonStr = json.encode(data);
    await widget.multiplierChar.write(utf8.encode(jsonStr));
  }

  Future _autoCalibrate() async {
    setState(() => isCalibrating = true);
    final data = {
      'reference_r': referenceRGB['r'],
      'reference_g': referenceRGB['g'],
      'reference_b': referenceRGB['b'],
    };
    await widget.commandChar.write(
      utf8.encode('auto_calibrate:${json.encode(data)}\n'),
      withoutResponse: false,
      allowLongWrite: true,
    );
    await Future.delayed(const Duration(milliseconds: 500));
    await _loadMultipliers();
    setState(() => isCalibrating = false);

    // Response will be handled by _notifySub
  }

  @override
  void dispose() {
    _notifySub?.cancel();
    super.dispose();
  }

  Widget buildSlider(
    String label,
    String key,
    double min,
    double max,
    double step,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("$label: ${rgbMult[key]?.toStringAsFixed(2)}"),
        Slider(
          value: rgbMult[key]!,
          min: min,
          max: max,
          divisions: ((max - min) / step).round(),
          onChanged: (val) {
            setState(() => rgbMult[key] = val);
          },
          onChangeEnd: (double _) => _saveMultipliers(),
        ),
      ],
    );
  }

  Widget _buildReferencePicker() {
    return Row(
      children: [
        const Text("Target Color: "),
        GestureDetector(
          onTap: _pickReferenceColor,
          child: Container(
            width: 40,
            height: 40,
            color: Color.fromARGB(
              255,
              referenceRGB['r']!,
              referenceRGB['g']!,
              referenceRGB['b']!,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          "#${referenceRGB['r']!.toRadixString(16).padLeft(2, '0')}${referenceRGB['g']!.toRadixString(16).padLeft(2, '0')}${referenceRGB['b']!.toRadixString(16).padLeft(2, '0')}"
              .toUpperCase(),
        ),
      ],
    );
  }

  Future<void> _pickReferenceColor() async {
    Color pickerColor = Color.fromARGB(
      255,
      referenceRGB['r']!,
      referenceRGB['g']!,
      referenceRGB['b']!,
    );

    // Callback for when the color is changed in the picker
    void changeColor(Color color) {
      pickerColor = color;
    }

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Pick a color!'),
          content: SingleChildScrollView(
            child: ColorPicker(
              pickerColor: pickerColor,
              onColorChanged: changeColor,
              labelTypes: [ColorLabelType.hex],
              pickerAreaHeightPercent: 0.8,
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                // Update referenceRGB with the selected color
                setState(() {
                  referenceRGB['r'] = (pickerColor.r * 255.0).round().clamp(
                    0,
                    255,
                  );
                  referenceRGB['g'] = (pickerColor.g * 255.0).round().clamp(
                    0,
                    255,
                  );
                  referenceRGB['b'] = (pickerColor.b * 255.0).round().clamp(
                    0,
                    255,
                  );
                });
                _saveMultipliers();
                Navigator.of(context).pop();
              },
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Calibration")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildReferencePicker(),
            const SizedBox(height: 16),
            buildSlider("Red Multiplier", "red", 0.5, 2.0, 0.01),
            buildSlider("Green Multiplier", "green", 0.5, 2.0, 0.01),
            buildSlider("Blue Multiplier", "blue", 0.5, 2.0, 0.01),
            buildSlider("Brightness", "brightness", 0.1, 3.0, 0.01),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: isCalibrating ? null : _autoCalibrate,
              child: Text(isCalibrating ? "Calibrating..." : "Auto-Calibrate"),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  rgbMult = {
                    'red': 1.0,
                    'green': 1.0,
                    'blue': 1.0,
                    'brightness': 1.0,
                  };
                  referenceRGB = {'r': 127, 'g': 127, 'b': 127};
                });
                _saveMultipliers();
              },
              child: const Text("Reset sliders to default (not calibrated)"),
            ),
            const Text(
              """To calibrate, insert a filament (preferrably a grey one with a td higher than 2 or so). Then, select the color your filament has by tapping the "Target Color" wher you choose your""" +
                  """filament's color. After that, press the "Auto Calibrate" button and wait for it to become available again. You should see the sliders have moved slightly.""" +
                  """Additionally, the sliders save automatically when you adjust them.""",
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
