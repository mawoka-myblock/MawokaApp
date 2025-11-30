import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  bool _isBluetoothOn = false;
  bool _isScanning = false;
  List<ScanResult> _results = [];

  late StreamSubscription<BluetoothAdapterState> _btStateSub;
  late StreamSubscription<List<ScanResult>> _scanResultsSub;
  late StreamSubscription<bool> _scanStateSub;

  @override
  void initState() {
    super.initState();

    // Bluetooth on/off listener
    _btStateSub = FlutterBluePlus.adapterState.listen((state) {
      setState(() => _isBluetoothOn = (state == BluetoothAdapterState.on));
    });

    // Scan results listener
    _scanResultsSub = FlutterBluePlus.onScanResults.listen((results) {
      print("ScanResults Called");
      if (!mounted) return;

      setState(() => _results = results);
    });

    // Scanning state listener
    _scanStateSub = FlutterBluePlus.isScanning.listen((scanning) {
      if (mounted) {
        setState(() => _isScanning = scanning);
      }
    });
    FlutterBluePlus.adapterState.first.then((state) {
      if (state == BluetoothAdapterState.on) {
        _startScan();
      }
    });
  }

  @override
  void dispose() {
    _btStateSub.cancel();
    _scanResultsSub.cancel();
    _scanStateSub.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  /// Start scan (only if Bluetooth ON)
  Future<void> _startScan() async {
    if (!_isBluetoothOn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enable Bluetooth first")),
      );
      return;
    }

    setState(() => _results.clear());

    await FlutterBluePlus.startScan(
      timeout: const Duration(seconds: 5),
      withKeywords: ["Td-Free", "AmbientAir"],
      //   withServices: [Guid.fromString("1aba5096-5be2-4768-aef0-51c8667e1aa8")],
      webOptionalServices: [
        Guid.fromString("ad91b201-7347-4047-9e17-3bed82d75f9d"),
        Guid.fromString("1aba5096-5be2-4768-aef0-51c8667e1aa8"),
      ],
    );
  }

  /// Pull-to-refresh handler
  Future<void> _onRefresh() async {
    await _startScan();
    await Future.delayed(const Duration(milliseconds: 300));
  }

  void _onTapDevice(BluetoothDevice device) {
    FlutterBluePlus.stopScan();
    Navigator.pop(context, device);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Choose Device"),
        actions: [
          if (_isScanning)
            const Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            IconButton(icon: const Icon(Icons.refresh), onPressed: _startScan),
        ],
      ),

      body: !_isBluetoothOn
          ? const Center(
              child: Text(
                "Bluetooth is OFF\nPlease turn it on.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18),
              ),
            )
          : RefreshIndicator(
              onRefresh: _onRefresh,
              child: _results.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 20),
                        Padding(
                          padding: EdgeInsets.all(20.0),
                          child: Center(
                            child: Text(
                              "No device found? Try refreshing by pulling down and allow a bit of time for your device to boot up.",
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (context, index) {
                        final r = _results[index];
                        return ListTile(
                          title: Text(r.device.platformName),
                          subtitle: Text(r.device.remoteId.str),
                          onTap: () => _onTapDevice(r.device),
                        );
                      },
                    ),
            ),
    );
  }
}
