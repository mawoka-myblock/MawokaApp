import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

enum ScreenType { landing, notSupported, connected }

class AmbientAirScreen extends StatefulWidget {
  final BluetoothDevice device;

  const AmbientAirScreen({super.key, required this.device});

  @override
  State<AmbientAirScreen> createState() => _AmbientAirScreenState();
}

class _AmbientAirScreenState extends State<AmbientAirScreen> {
  ScreenType screenType = ScreenType.landing;
  StreamSubscription<BluetoothConnectionState>? _stateSub;
  List<BluetoothService>? _services;

  @override
  void initState() {
    super.initState();
    connect();
  }

  Future<void> connect() async {
    // inits connection and sets listener to disconnect
    try {
      await widget.device.connect(autoConnect: false, license: License.free);
      _services = await widget.device.discoverServices();
      setState(() => screenType = ScreenType.connected);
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

  Future<void> _refreshCharacteristics() async {
  if (widget.device == null) return;

  try {
    setState(() {
      // This will force FutureBuilders to re-run their futures
    });
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Refresh failed: $e')),
    );
  }
}

  @override
  void dispose() {
    _stateSub?.cancel();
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
        content = RefreshIndicator(
          onRefresh: _refreshCharacteristics,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text("Connected!", style: TextStyle(fontSize: 32)),
              const SizedBox(height: 16),
              PropertyFuture(
                service: Guid.fromString("125ef8ff-f538-468f-9f40-2380a102895b"),
                characteristic: Guid.fromString(
                  "561be71a-359d-4964-b64f-7b1c949b092e",
                ),
                services: _services!,
                builder: (BuildContext ctx, List<int>? data) {
                  final byteData = ByteData.sublistView(
                    Uint8List.fromList(data!),
                  );
                  final floatData = byteData
                      .getFloat32(0, Endian.little)
                      .toStringAsFixed(1);
                  return Text("Temperature: $floatData°C");
                },
              ),
              PropertyFuture(
                service: Guid.fromString("125ef8ff-f538-468f-9f40-2380a102895b"),
                characteristic: Guid.fromString(
                  "13881d03-54b9-4b8c-be9f-8a0eeec6893b",
                ),
                services: _services!,
                builder: (BuildContext ctx, List<int>? data) {
                  final byteData = ByteData.sublistView(
                    Uint8List.fromList(data!),
                  );
                  final floatData = byteData
                      .getFloat32(0, Endian.little)
                      .toStringAsFixed(1);
                  return Text("Humidity: $floatData%");
                },
              ),
              PropertyFuture(
                service: Guid.fromString("5f78b426-c2dd-4c3f-864f-1b2ccdf1e63e"),
                characteristic: Guid.fromString(
                  "7c4b9d53-cbce-409e-bb3d-06d7f9f263d8",
                ),
                services: _services!,
                builder: (BuildContext ctx, List<int>? data) {
                  final byteData = ByteData.sublistView(
                    Uint8List.fromList(data!),
                  );
                  final floatData = byteData
                      .getFloat32(0, Endian.little)
                      .toStringAsFixed(1);
                  return Text("Pressure: $floatData PA");
                },
              ),
                          PropertyFuture(
                service: Guid.fromString("a6689992-6e99-4903-85ce-5750b7c4d995"),
                characteristic: Guid.fromString(
                  "cfb04cf1-8d5b-4223-9ae5-c9e32b2940ab",
                ),
                services: _services!,
                builder: (BuildContext ctx, List<int>? data) {
                  final byteData = ByteData.sublistView(
                    Uint8List.fromList(data!),
                  );
                  final floatData = byteData
                      .getInt16(0, Endian.little)
                      .toString();
                  return Text("CO2: $floatData PPM");
                },
              ),
            ],
          ),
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

class PropertyFuture extends StatelessWidget {
  final Guid service;
  final Guid characteristic;
  final List<BluetoothService> services;
  final Widget Function(BuildContext context, List<int>? data) builder;
  final Widget? loading;
  final Widget? error;

  const PropertyFuture({
    super.key,
    required this.service,
    required this.characteristic,
    required this.services,
    required this.builder,
    this.loading,
    this.error,
  });

  Future<List<int>> _readCharacteristic() async {
    // Find the service
    final svc = services.firstWhere(
      (s) => s.uuid == service,
      orElse: () => throw Exception("Service not found"),
    );
    // Find the characteristic
    final char = svc.characteristics.firstWhere(
      (c) => c.uuid == characteristic,
      orElse: () => throw Exception("Characteristic not found"),
    );

    // Retry read 3 times
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await char.read();
      } catch (_) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }
    throw Exception("Unable to read characteristic");
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<int>?>(
      future: _readCharacteristic(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return loading ?? const CircularProgressIndicator();
        }
        if (snapshot.hasError) {
          return error ??
              Text(
                "Error: ${snapshot.error}",
                style: const TextStyle(color: Colors.red),
              );
        }
        return builder(context, snapshot.data);
      },
    );
  }
}
