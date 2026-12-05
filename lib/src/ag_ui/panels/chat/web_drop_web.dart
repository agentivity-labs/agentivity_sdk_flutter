import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

bool _taken = false;

/// The drops of the page, taken from the drop package's own handler: a photo dragged from another page comes with its address and
/// its HTML beside the file, and that handler stops on them (no entry for a text) and loses the whole drop, the drop zone left
/// lit. Here the files only are given, the texts left aside, and a drop with no file still ends the drag. A folder is left aside
/// too: a message takes files. Given to the drop targets the same way the package gives them (its channel, same message).
void takeWebDrops() {
  if (_taken) return;
  _taken = true;
  final channel = MethodChannel('desktop_drop', const StandardMethodCodec(), webPluginRegistrar);
  web.window.ondrop = ((web.DragEvent event) {
    event.preventDefault();
    final files = <Map<String, Object?>>[];
    final items = event.dataTransfer?.items;
    for (var i = 0; i < (items?.length ?? 0); i++) {
      final item = items![i];
      if (item.kind != 'file') continue;
      if (item.webkitGetAsEntry()?.isDirectory ?? false) continue;
      final file = item.getAsFile();
      if (file == null) continue;
      files.add({
        'uri': web.URL.createObjectURL(file),
        'children': const <Object?>[],
        'data': null,
        'name': file.name,
        'type': file.type,
        'size': file.size,
        'relativePath': '/${file.name}',
        'lastModified': file.lastModified,
      });
    }
    channel.invokeMethod<void>('performOperation_web', files);
  }).toJS;
}
