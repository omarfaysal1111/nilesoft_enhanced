import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart' as intl;
import 'package:nilesoft_erp/layers/domain/models/cashin_model.dart';
import 'package:nilesoft_erp/layers/domain/models/invoice_model.dart';
import 'package:nilesoft_erp/layers/domain/models/ledger_model.dart';
import 'package:nilesoft_erp/layers/presentation/components/ledger_info_card.dart';
import 'package:nilesoft_erp/services/thermal_printer_service.dart';

/// Logical pixels per printer dot; receipts are laid out at half the dot
/// width (288 for 80mm, 192 for 58mm) and rendered at 2x.
const double _pixelRatio = 2;

/// Renders [receipt] offscreen to an image exactly [paper.dots] wide.
Future<ui.Image> renderReceipt(
    ui.FlutterView view, Widget receipt, ThermalPaper paper) async {
  final width = paper.dots / _pixelRatio;
  final boundary = RenderRepaintBoundary();
  final renderView = RenderView(
    view: view,
    child: RenderPositionedBox(alignment: Alignment.topCenter, child: boundary),
    configuration: ViewConfiguration(
      logicalConstraints: BoxConstraints.tightFor(width: width, height: 20000),
      physicalConstraints:
          BoxConstraints.tightFor(width: width * _pixelRatio, height: 40000),
      devicePixelRatio: _pixelRatio,
    ),
  );
  final pipelineOwner = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();

  final buildOwner = BuildOwner(focusManager: FocusManager());
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: MediaQuery(
      data: const MediaQueryData(),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle(
          style: const TextStyle(
              fontFamily: 'Almarai',
              fontSize: 11,
              // Thermal heads print thin strokes faintly; bold body text stays
              // legible, and headings use ExtraBold (w800) to stand out.
              fontWeight: FontWeight.w700,
              color: Colors.black),
          child: Container(
            width: width,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
            child: receipt,
          ),
        ),
      ),
    ),
  ).attachToRenderTree(buildOwner);

  buildOwner
    ..buildScope(root)
    ..finalizeTree();
  pipelineOwner
    ..flushLayout()
    ..flushCompositingBits()
    ..flushPaint();

  return boundary.toImage(pixelRatio: _pixelRatio);
}

String _dateTime(String? docDate) =>
    "${docDate ?? intl.DateFormat('yyyy-MM-dd').format(DateTime.now())}  ${intl.DateFormat('HH:mm:ss').format(DateTime.now())}";

String _fmt(num? value) {
  final v = value ?? 0;
  return v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}

const _bold = TextStyle(fontWeight: FontWeight.w800);

class InvoiceReceipt extends StatelessWidget {
  final SalesHeadModel head;
  final List<SalesDtlModel> lines;
  final double? balanceBefore;
  final double? balanceAfter;

  const InvoiceReceipt(
      {super.key,
      required this.head,
      required this.lines,
      this.balanceBefore,
      this.balanceAfter});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title("فاتورة مبيعات"),
        _Field("رقم الفاتورة", head.invoiceno, ltr: true),
        _Field("العميل", head.clientName),
        _Field("التاريخ", _dateTime(head.docDate), ltr: true),
        const _ReceiptDivider(),
        Table(
          columnWidths: const {
            0: FlexColumnWidth(3),
            1: FlexColumnWidth(1.2),
            2: FlexColumnWidth(1.5),
            3: FlexColumnWidth(1.8),
          },
          children: [
            const TableRow(
              decoration:
                  BoxDecoration(border: Border(bottom: BorderSide(width: 1))),
              children: [
                _Cell('الصنف', style: _bold, align: TextAlign.right),
                _Cell('الكمية', style: _bold),
                _Cell('السعر', style: _bold),
                _Cell('الاجمالي', style: _bold),
              ],
            ),
            ...lines.map((item) {
              final qty = item.qty ?? 0;
              final price = item.price ?? 0;
              return TableRow(children: [
                _Cell(item.itemName ?? '', align: TextAlign.right),
                _Cell(_fmt(qty)),
                _Cell(_fmt(price)),
                _Cell(_fmt(price * qty)),
              ]);
            }),
          ],
        ),
        const _ReceiptDivider(),
        _SummaryRow("الاجمالي", head.total),
        _SummaryRow("الضريبة", head.tax),
        _SummaryRow("الخصم", head.dis1),
        _SummaryRow("الخصم علي الفاتورة", head.disam),
        const _ReceiptDivider(),
        _SummaryRow("الصافي", head.net,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        if (balanceBefore != null && balanceAfter != null) ...[
          const _ReceiptDivider(),
          _SummaryRow("الرصيد قبل الفاتورة", balanceBefore),
          _SummaryRow("الرصيد بعد الفاتورة", balanceAfter, style: _bold),
        ],
      ],
    );
  }
}

class CashinReceipt extends StatelessWidget {
  final CashinModel head;

  const CashinReceipt({super.key, required this.head});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title("سند قبض نقدي"),
        if ((head.docNo ?? '').isNotEmpty)
          _Field("رقم السند", head.docNo, ltr: true),
        _Field("العميل", head.clint),
        _Field("رقم الحساب", head.accId, ltr: true),
        _Field("التاريخ", _dateTime(head.docDate), ltr: true),
        const _ReceiptDivider(),
        _SummaryRow("المبلغ", head.total,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        if ((head.descr ?? '').isNotEmpty) _Field("البيان", head.descr),
        const _ReceiptDivider(),
        const SizedBox(height: 16),
        const Text("توقيع المستلم: ....................."),
      ],
    );
  }
}

/// Ledger cards per printed part. The offscreen render is capped at 20000
/// logical pixels tall and each card takes about 200 (more when the
/// description wraps), so 60 leaves headroom.
const int ledgerRowsPerPart = 60;

/// Splits a ledger into receipt parts of [ledgerRowsPerPart] rows, to be
/// printed one after the other with [printPartsOnThermalPrinter].
List<LedgerReceipt> buildLedgerReceiptParts({
  required List<LedgerModel> ledgers,
  required String customerName,
  required String fromDate,
  required String toDate,
  required String openbal,
  required String debit,
  required String credit,
  required String currentbal,
}) {
  final count =
      ledgers.isEmpty ? 1 : (ledgers.length / ledgerRowsPerPart).ceil();
  return List.generate(count, (i) {
    final start = i * ledgerRowsPerPart;
    final end = (start + ledgerRowsPerPart).clamp(0, ledgers.length);
    return LedgerReceipt(
      rows: ledgers.sublist(start, end),
      part: i + 1,
      parts: count,
      customerName: customerName,
      fromDate: fromDate,
      toDate: toDate,
      openbal: openbal,
      debit: debit,
      credit: credit,
      currentbal: currentbal,
    );
  });
}

/// One part of a printed ledger; see [buildLedgerReceiptParts].
class LedgerReceipt extends StatelessWidget {
  final List<LedgerModel> rows;
  final int part;
  final int parts;
  final String customerName;
  final String fromDate;
  final String toDate;
  final String openbal;
  final String debit;
  final String credit;
  final String currentbal;

  const LedgerReceipt({
    super.key,
    required this.rows,
    this.part = 1,
    this.parts = 1,
    required this.customerName,
    required this.fromDate,
    required this.toDate,
    required this.openbal,
    required this.debit,
    required this.credit,
    required this.currentbal,
  });

  bool get _isFirst => part == 1;
  bool get _isLast => part == parts;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isFirst) ...[
          const _Title("كشف حساب عميل"),
          _Field("العميل", customerName),
          _Field("من", fromDate, ltr: true),
          _Field("إلى", toDate, ltr: true),
          _Field("تاريخ الطباعة", _dateTime(null), ltr: true),
          const _ReceiptDivider(),
        ],
        if (parts > 1)
          Text("الجزء $part من $parts${_isFirst ? '' : ' - $customerName'}",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10.5)),
        // The same cards as the ledger screen, which lays them out
        // left-to-right (value left, label right). Text is scaled down a bit
        // to fit the narrow paper.
        MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(0.82)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    const Divider(
                        height: 2, thickness: 1.5, color: Colors.black),
                  LedgerInfoCard(
                    date: rows[i].docdate.toString(),
                    docNumber: rows[i].docno.toString(),
                    description: rows[i].descr.toString(),
                    debit: rows[i].debit.toString(),
                    credit: rows[i].cridet.toString(),
                    balance: rows[i].balance.toString(),
                    rowSeparator: const _DottedLine(),
                  ),
                ],
                if (_isLast) ...[
                  const SizedBox(height: 4),
                  _LedgerSummaryCard(
                    openbal: openbal,
                    debit: debit,
                    credit: credit,
                    currentbal: currentbal,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A light separator for thermal paper, which has no grey: a dotted line
/// one printer dot thick.
class _DottedLine extends StatelessWidget {
  const _DottedLine();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: SizedBox(
            height: 1 / _pixelRatio,
            width: double.infinity,
            child: CustomPaint(painter: _DotsPainter())),
      );
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // 1 dot on, 3 dots off; no anti-aliasing so each dot is solid black.
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    const dot = 1 / _pixelRatio;
    for (var x = 0.0; x < size.width; x += 4 * dot) {
      canvas.drawRect(Rect.fromLTWH(x, 0, dot, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) => false;
}

/// The ledger screen's summary card ([SummaryLedgCard]) in black on white:
/// its solid teal fill would print as a large black block, which is slow
/// and drains a battery printer.
class _LedgerSummaryCard extends StatelessWidget {
  final String openbal;
  final String debit;
  final String credit;
  final String currentbal;

  const _LedgerSummaryCard({
    required this.openbal,
    required this.debit,
    required this.credit,
    required this.currentbal,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        decoration: BoxDecoration(
          border: Border.all(width: 2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row("الرصيد الافتتاحي", openbal),
            _row("اجمالي المدين", debit),
            _row("اجمالي الدائن", credit),
            _row("الرصيد الحالي", currentbal),
          ],
        ),
      );

  Widget _row(String label, String value) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(value,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          Text(label,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
              textAlign: TextAlign.right),
        ],
      );
}

class _Title extends StatelessWidget {
  final String text;

  const _Title(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      );
}

/// Label and value; [ltr] keeps dates and codes from being reordered by RTL.
class _Field extends StatelessWidget {
  final String label;
  final String? value;
  final bool ltr;

  const _Field(this.label, this.value, {this.ltr = false});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("$label: "),
          Flexible(
            child: Text(value ?? '',
                textDirection: ltr ? TextDirection.ltr : null),
          ),
        ],
      );
}

class _Cell extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign align;

  const _Cell(this.text, {this.style, this.align = TextAlign.center});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
        child: Text(text, style: style, textAlign: align),
      );
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final num? value;
  final TextStyle? style;

  const _SummaryRow(this.label, this.value, {this.style});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: style),
            Text(_fmt(value), style: style),
          ],
        ),
      );
}

class _ReceiptDivider extends StatelessWidget {
  const _ReceiptDivider();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 12, thickness: 1, color: Colors.black);
}
