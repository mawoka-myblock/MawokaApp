import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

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
