import 'package:data/data.dart';
import 'package:fetchbox/app/app.dart';
import 'package:fetchbox/features/import/incoming.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final data = await DataLayer.open();
  runApp(FetchboxApp(data: data, incoming: Incoming(data.settings)));
}
