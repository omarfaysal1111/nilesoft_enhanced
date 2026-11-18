import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Paper sizes supported by Xprinter mobile printers (e.g. XP-323B).
/// [dots] is the printable width at 203 dpi, [printableMm] the printable width.
enum ThermalPaper {
  mm80(label: '80 مم', dots: 576, printableMm: 72),
  mm58(label: '58 مم', dots: 384, printableMm: 48);

  const ThermalPaper(
      {required this.label, required this.dots, required this.printableMm});

  final String label;
  final int dots;
  final double printableMm;
}

class SavedPrinter {
  final String name;
  final String address;
  final ThermalPaper paper;

  const SavedPrinter(
      {required this.name, required this.address, required this.paper});
}

/// Prints documents on a Bluetooth ESC/POS thermal printer.
///
/// Arabic text is not supported by the printer's built-in code pages, so the
/// receipt is rendered to an image by Flutter and sent as a bitmap
/// (ESC/POS `GS v 0`).
class ThermalPrinterService {
  static const _kAddress = 'thermal_printer_address';
  static const _kName = 'thermal_printer_name';
  static const _kPaper = 'thermal_printer_paper';

  /// Max image bytes per bitmap command (band). The printer receives a whole
  /// band before printing it, so:
  ///  - too big overflows its receive buffer (no flow control over Bluetooth)
  ///    and bytes are dropped, which shows up as garbled/shifted rows;
  ///  - too small means many seams. At each seam the paper stops and restarts
  ///    (first rows print faint) and text crossing it looks cut apart.
  /// 10800 bytes = 150 rows on 80 mm (72 bytes/row), 225 rows on 58 mm
  /// (48 bytes/row); 150 rows on 80 mm was verified on an Xprinter.
  static const _bandBytes = 10800;

  /// A seam is moved up to the last blank row within this fraction of the
  /// band, so it falls between text lines instead of through them.
  static const _minBandFraction = 0.5;

  /// Time we allow the printer to burn one dot row before sending the next
  /// band. There is no way to ask the printer whether it is done, so this
  /// must cover its *slowest* speed: rated ~70 mm/s (1.8 ms/row), but on
  /// battery with dense rows (bold text, ledger borders) and a hot head it
  /// slows down a lot. If we wait less than the real print time, the
  /// leftover adds up band after band until the buffer overflows and the
  /// rest of a long receipt comes out garbled. 4 ms/row = ~31 mm/s.
  static const _msPerRow = 4.0;

  /// Extra wait per band, for the Bluetooth transfer and the printer
  /// stopping/starting between bands.
  static const _msPerBand = 60;

  static Future<SavedPrinter?> getSavedPrinter() async {
    final prefs = await SharedPreferences.getInstance();
    final address = prefs.getString(_kAddress);
    if (address == null || address.isEmpty) return null;
    return SavedPrinter(
      name: prefs.getString(_kName) ?? address,
      address: address,
      paper: ThermalPaper.values.firstWhere(
        (p) => p.name == prefs.getString(_kPaper),
        orElse: () => ThermalPaper.mm80,
      ),
    );
  }

  static Future<void> savePrinter(SavedPrinter printer) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAddress, printer.address);
    await prefs.setString(_kName, printer.name);
    await prefs.setString(_kPaper, printer.paper.name);
  }

  /// Requests the Android 12+ Bluetooth permissions. Returns false if denied.
  static Future<bool> ensurePermissions() async {
    if (!Platform.isAndroid) return true;
    final statuses = await [
      ph.Permission.bluetoothConnect,
      ph.Permission.bluetoothScan,
    ].request();
    return statuses.values.every((s) => s.isGranted || s.isLimited);
  }

  static Future<bool> isBluetoothEnabled() =>
      PrintBluetoothThermal.bluetoothEnabled;

  /// Android: paired devices. iOS: nearby BLE devices.
  static Future<List<BluetoothInfo>> pairedDevices() =>
      PrintBluetoothThermal.pairedBluetooths;

  static Future<bool> connect(String address) async {
    if (await PrintBluetoothThermal.connectionStatus) {
      await PrintBluetoothThermal.disconnect;
    }
    return PrintBluetoothThermal.connect(macPrinterAddress: address);
  }

  static Future<bool> isConnected() => PrintBluetoothThermal.connectionStatus;

  /// Prints [image], which must be at most [ThermalPaper.dots] pixels wide.
  /// For a receipt printed in several parts, set [first] to false on all but
  /// the first part and [feed] to false on all but the last, so the parts
  /// join up with no reset or paper feed between them.
  static Future<bool> printImage(ui.Image image, ThermalPaper paper,
      {bool first = true, bool feed = true}) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return false;

    // ESC @   : initialize.
    // FS .    : leave Chinese character mode (Xprinters start in it), so no
    //           stray byte is printed as a Chinese glyph.
    // ESC 3 0 : line spacing 0. print_bluetooth_thermal prepends a line feed
    //           to every writeBytes call; at normal spacing that feeds a blank
    //           line between bands and cuts the text into strips.
    //
    // Only for the first part: ESC @ also clears anything the printer has
    // received but not printed yet, which would damage the end of the
    // previous part.
    if (first &&
        !await PrintBluetoothThermal.writeBytes(
            [0x1B, 0x40, 0x1C, 0x2E, 0x1B, 0x33, 0x00])) {
      return false;
    }

    for (final band in _toEscPosBands(
        data.buffer.asUint8List(), image.width, image.height, paper.dots)) {
      if (!await PrintBluetoothThermal.writeBytes(band.bytes)) return false;
      await Future.delayed(Duration(
          milliseconds: (band.rows * _msPerRow).ceil() + _msPerBand));
    }

    if (!feed) return true;
    // ESC J n : feed n dots (exact, unlike ESC d which depends on the line
    // spacing) so the last line clears the tear bar: 2 x 200 dots = 50 mm.
    // Then ESC 2 : back to default line spacing for other apps.
    return PrintBluetoothThermal.writeBytes(
        [0x1B, 0x4A, 200, 0x1B, 0x4A, 200, 0x1B, 0x32]);
  }

  /// Converts RGBA pixels into `GS v 0` raster commands, one per band.
  static Iterable<({List<int> bytes, int rows})> _toEscPosBands(
      Uint8List rgba, int width, int height, int maxDots) sync* {
    final printWidth = width > maxDots ? maxDots : width;
    final widthBytes = (printWidth + 7) ~/ 8;
    final maxRows = _bandBytes ~/ widthBytes;
    final minRows = (maxRows * _minBandFraction).ceil();

    // Pack the image to 1 bit per dot and note which rows are blank.
    final packed = Uint8List(widthBytes * height);
    final blank = List.filled(height, true);
    for (var y = 0; y < height; y++) {
      for (var xb = 0; xb < widthBytes; xb++) {
        var byte = 0;
        for (var bit = 0; bit < 8; bit++) {
          final x = xb * 8 + bit;
          if (x < printWidth && _isDark(rgba, (y * width + x) * 4)) {
            byte |= 0x80 >> bit;
          }
        }
        if (byte != 0) {
          packed[y * widthBytes + xb] = byte;
          blank[y] = false;
        }
      }
    }

    var top = 0;
    while (top < height) {
      var rows = height - top;
      if (rows > maxRows) {
        // End the band on the last blank row in [minRows, maxRows], if any.
        rows = maxRows;
        for (var r = maxRows; r >= minRows; r--) {
          if (blank[top + r - 1]) {
            rows = r;
            break;
          }
        }
      }
      yield (
        bytes: [
          0x1D, 0x76, 0x30, 0x00, // GS v 0, normal density
          widthBytes & 0xFF, (widthBytes >> 8) & 0xFF,
          rows & 0xFF, (rows >> 8) & 0xFF,
          ...packed.sublist(top * widthBytes, (top + rows) * widthBytes),
        ],
        rows: rows,
      );
      top += rows;
    }
  }

  static bool _isDark(Uint8List rgba, int i) {
    if (rgba[i + 3] < 128) return false; // transparent = paper
    final luminance =
        (rgba[i] * 299 + rgba[i + 1] * 587 + rgba[i + 2] * 114) ~/ 1000;
    // A high threshold keeps anti-aliased glyph edges, so strokes print
    // thicker and darker.
    return luminance < 190;
  }
}
