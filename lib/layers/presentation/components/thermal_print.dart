import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:nilesoft_erp/layers/presentation/components/thermal_receipts.dart';
import 'package:nilesoft_erp/services/thermal_printer_service.dart';

/// Prints a receipt on the saved Bluetooth printer, asking the user to pick
/// one first if none is saved or the saved one can't be reached.
/// [receipt] is laid out at the paper width, e.g. [InvoiceReceipt].
Future<void> printOnThermalPrinter(BuildContext context, Widget receipt) =>
    printPartsOnThermalPrinter(context, [receipt]);

/// Prints [parts] one after the other as one continuous receipt. Use this for
/// documents too long to render as a single image (e.g. a long ledger); each
/// part is rendered and sent only after the previous one has been sent.
Future<void> printPartsOnThermalPrinter(
    BuildContext context, List<Widget> parts) async {
  if (parts.isEmpty) return;
  final messenger = ScaffoldMessenger.of(context);
  final view = View.of(context);
  void show(String msg) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
        SnackBar(content: Text(msg, textDirection: TextDirection.rtl)));

  if (!await ThermalPrinterService.ensurePermissions()) {
    show("يرجى السماح بصلاحية البلوتوث لاستخدام الطابعة");
    return;
  }
  if (!await ThermalPrinterService.isBluetoothEnabled()) {
    show("يرجى تشغيل البلوتوث");
    return;
  }

  var printer = await ThermalPrinterService.getSavedPrinter();
  var connected = false;
  if (printer != null) {
    if (!context.mounted) return;
    connected = await _withProgress(
        context,
        "جاري الاتصال بالطابعة...",
        () async =>
            await ThermalPrinterService.isConnected() ||
            await ThermalPrinterService.connect(printer!.address));
  }

  if (!connected) {
    if (!context.mounted) return;
    printer = await showThermalPrinterPicker(context);
    if (printer == null || !context.mounted) return;
    connected = await _withProgress(context, "جاري الاتصال بالطابعة...",
        () => ThermalPrinterService.connect(printer!.address));
    if (!connected) {
      show("تعذر الاتصال بالطابعة ${printer.name}");
      return;
    }
  }

  if (!context.mounted) return;
  final status = ValueNotifier("جاري الطباعة...");
  var printed = 0;
  final ok = await _withProgress(context, "", status: status, () async {
    for (final part in parts) {
      if (parts.length > 1) {
        status.value = "جاري طباعة الجزء ${printed + 1} من ${parts.length}...";
      }
      final image = await renderReceipt(view, part, printer!.paper);
      try {
        final sent = await ThermalPrinterService.printImage(
            image, printer!.paper,
            first: printed == 0, feed: printed == parts.length - 1);
        if (!sent) return false;
      } finally {
        image.dispose();
      }
      printed++;
    }
    return true;
  });
  status.dispose();
  if (ok) {
    show("تمت الطباعة");
  } else if (printed > 0) {
    show("توقفت الطباعة بعد الجزء $printed من ${parts.length}، "
        "تأكد من تشغيل الطابعة");
  } else {
    show("فشلت الطباعة، تأكد من تشغيل الطابعة");
  }
}

/// Shows a blocking progress dialog while [task] runs. [status], if given,
/// replaces [message] and lets the task update the text as it goes.
Future<bool> _withProgress(
    BuildContext context, String message, Future<bool> Function() task,
    {ValueListenable<String>? status}) async {
  final text = status ?? ValueNotifier(message);
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          textDirection: TextDirection.rtl,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: text,
                builder: (_, value, __) => Text(value,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(fontFamily: 'Almarai')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  try {
    return await task();
  } catch (e) {
    debugPrint("Thermal printer error: $e");
    return false;
  } finally {
    navigator.pop();
  }
}

/// Lets the user choose a paired printer and paper width, and saves the choice.
Future<SavedPrinter?> showThermalPrinterPicker(BuildContext context) async {
  if (!await ThermalPrinterService.ensurePermissions()) return null;
  final saved = await ThermalPrinterService.getSavedPrinter();
  if (!context.mounted) return null;

  final selected = await showModalBottomSheet<SavedPrinter>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PrinterPickerSheet(initialPaper: saved?.paper),
  );
  if (selected != null) await ThermalPrinterService.savePrinter(selected);
  return selected;
}

class _PrinterPickerSheet extends StatefulWidget {
  final ThermalPaper? initialPaper;

  const _PrinterPickerSheet({this.initialPaper});

  @override
  State<_PrinterPickerSheet> createState() => _PrinterPickerSheetState();
}

class _PrinterPickerSheetState extends State<_PrinterPickerSheet> {
  late ThermalPaper _paper = widget.initialPaper ?? ThermalPaper.mm80;
  late Future<List<BluetoothInfo>> _devices =
      ThermalPrinterService.pairedDevices();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text("اختر الطابعة",
                          style: TextStyle(
                              fontFamily: 'Almarai',
                              fontWeight: FontWeight.bold,
                              fontSize: 18)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: () => setState(() =>
                          _devices = ThermalPrinterService.pairedDevices()),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThermalPaper>(
                  segments: ThermalPaper.values
                      .map((p) => ButtonSegment(value: p, label: Text(p.label)))
                      .toList(),
                  selected: {_paper},
                  onSelectionChanged: (s) => setState(() => _paper = s.first),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: FutureBuilder<List<BluetoothInfo>>(
                  future: _devices,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final devices = snapshot.data ?? [];
                    if (devices.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          "لا توجد طابعات. قم بإقران الطابعة من إعدادات البلوتوث في الهاتف ثم اضغط تحديث.",
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'Almarai'),
                        ),
                      );
                    }
                    return ListView(
                      shrinkWrap: true,
                      children: devices
                          .map((d) => ListTile(
                                leading: const Icon(Icons.print),
                                title: Text(d.name),
                                subtitle: Text(d.macAdress,
                                    textDirection: TextDirection.ltr),
                                onTap: () => Navigator.pop(
                                  context,
                                  SavedPrinter(
                                      name: d.name,
                                      address: d.macAdress,
                                      paper: _paper),
                                ),
                              ))
                          .toList(),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
