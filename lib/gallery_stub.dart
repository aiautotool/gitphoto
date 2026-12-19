import 'package:flutter/widgets.dart';
import 'package:file_selector/file_selector.dart';

Widget gallery(Widget Function(XFile?) vault) => vault(null);
Widget protectApp(BuildContext context, Widget? child) => child!;
