import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:mawoka_app/ambient_air.dart';
import 'package:mawoka_app/connect_screen.dart';
import 'package:mawoka_app/td_free.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mawoka App',
      theme: ThemeData(
        colorScheme: .fromSeed(
          seedColor: Theme.of(context).primaryColor,
          brightness: MediaQuery.of(context).platformBrightness,
        ),
      ),
      home: const MyHomePage(title: 'Flutter Demo Home Page'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});
  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        // Center is a layout widget. It takes a single child and positions it
        // in the middle of the parent.
        child: Column(
          mainAxisAlignment: .spaceAround,
          children: [
            const Text('Welcome!', style: TextStyle(fontSize: 25)),
            // const SizedBox(height: 16,),
            const Text("Please tap on \"Connect\" and choose your device."),
            FutureBuilder<bool>(
              future: FlutterBluePlus.isSupported,
              builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
                if (snapshot.hasData) {
                  return TextButton(
                    onPressed: snapshot.data!
                        ? () {
                            Navigator.of(context)
                                .push(
                                  MaterialPageRoute(
                                    builder: (_) => const ConnectScreen(),
                                  ),
                                )
                                .then((device) {
                                  if (device is BluetoothDevice) {
                                    switch (device.platformName) {
                                      case "Td-Free":
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                TdFreeScreen(device: device),
                                          ),
                                        );
                                      case "AmbientAir":
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                AmbientAirScreen(device: device),
                                          ),
                                        );
                                      default:
                                        () {};
                                    }
                                  }
                                });
                          }
                        : null,
                    style: ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll<Color>(
                        Theme.of(context).secondaryHeaderColor,
                      ),
                    ),
                    child: const Text(
                      "Connect!",
                      style: TextStyle(fontSize: 25),
                    ),
                  );
                }
                return Center(
                  child: const Text("Error checking for BT support"),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
