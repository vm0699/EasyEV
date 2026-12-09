import 'package:flutter/material.dart';

final navKey = GlobalKey<NavigatorState>();

Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

Future<T?> replace<T>(BuildContext context, Widget page) => Navigator.of(context).pushReplacement<T, dynamic>(MaterialPageRoute(builder: (_) => page));

void resetTo(BuildContext context, Widget page) => Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);
