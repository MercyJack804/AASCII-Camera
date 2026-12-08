import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

Future<String> savePng(Uint8List bytes, String name) async {
  final documents = await getApplicationDocumentsDirectory();
  final folder = Directory('${documents.path}/Portraits');
  await folder.create(recursive: true);
  final file = File('${folder.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  debugPrint('Saved portrait: ${file.path}');
  return 'Saved to Documents/Portraits/$name';
}
