import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Lists the papers of a printer and prints a test page on them, to check
/// Printing.listPaperSizes and directPrintPdf(paper:) on real printers.
void main() {
  // Errors nobody awaits end up here; the error cases below must not log any.
  PlatformDispatcher.instance.onError = (error, stack) {
    _onUnhandledError?.call(error);
    return true;
  };
  runApp(const MaterialApp(home: ProbePage()));
}

void Function(Object error)? _onUnhandledError;

String _mm(double points) => (points / PdfPageFormat.mm).toStringAsFixed(1);

class ProbePage extends StatefulWidget {
  const ProbePage({super.key});

  @override
  State<ProbePage> createState() => _ProbePageState();
}

class _ProbePageState extends State<ProbePage> {
  List<Printer> _printers = [];
  Printer? _printer;
  List<PrinterPaper> _papers = [];
  PrinterPaper? _paper;
  bool _landscape = false;
  String _dialogFormat = 'A5';
  bool _modernDialog = false;

  static final Map<String, PdfPageFormat> _dialogFormats = {
    'A4': PdfPageFormat.a4,
    'A5': PdfPageFormat.a5,
    'A6': PdfPageFormat.a6,
    'Letter': PdfPageFormat.letter,
    '4x6 in': const PdfPageFormat(4 * PdfPageFormat.inch, 6 * PdfPageFormat.inch),
    '2x6 in': const PdfPageFormat(2 * PdfPageFormat.inch, 6 * PdfPageFormat.inch),
  };
  final List<String> _log = [];

  @override
  void initState() {
    super.initState();
    _onUnhandledError = (error) => _addLog('UNHANDLED: $error');
    _loadPrinters();
  }

  void _addLog(String line) => setState(() => _log.insert(0, '${TimeOfDay.now().format(context)}  $line'));

  Future<void> _loadPrinters() async {
    final printers = await Printing.listPrinters();
    setState(() => _printers = printers);
  }

  Future<void> _selectPrinter(Printer? printer) async {
    setState(() {
      _printer = printer;
      _papers = [];
      _paper = null;
    });
    if (printer == null) return;
    try {
      final papers = await Printing.listPaperSizes(printer);
      setState(() => _papers = papers);
      _addLog('${printer.name}: ${papers.length} papers');
    } catch (error) {
      _addLog('listPaperSizes failed: $error');
    }
  }

  Future<void> _printTest({required bool selectPaper}) async {
    final printer = _printer, paper = _paper;
    if (printer == null || paper == null) return;

    final format = _landscape ? paper.format.landscape : paper.format.portrait;
    final mode = selectPaper ? 'directPrintPdf(paper:)' : 'format match';
    try {
      final printed = await Printing.directPrintPdf(
        printer: printer,
        name: 'Paper probe: ${paper.name}',
        format: format,
        usePrinterSettings: false,
        paper: selectPaper ? paper : null,
        onLayout: (pageFormat) {
          _addLog(
            'onLayout: page ${_mm(pageFormat.width)} x ${_mm(pageFormat.height)} mm, margins '
            'L ${_mm(pageFormat.marginLeft)} T ${_mm(pageFormat.marginTop)} '
            'R ${_mm(pageFormat.marginRight)} B ${_mm(pageFormat.marginBottom)} mm',
          );
          return _testPage(pageFormat, printer, paper, mode);
        },
      );
      _addLog('$mode on ${paper.name}: printed = $printed');
    } catch (error) {
      _addLog('$mode on ${paper.name} failed: $error');
    }
  }

  /// Prints directly with a standard format and no paper, to check the plugin
  /// follows the format on platforms without a paper list.
  Future<void> _printFormat() async {
    final printer = _printer;
    if (printer == null) return;
    final requested = _dialogFormats[_dialogFormat]!;
    final format = _landscape ? requested.landscape : requested.portrait;
    final mode = 'directPrintPdf with format $_dialogFormat';
    final requestedPaper = PrinterPaper(id: '-', name: 'Requested $_dialogFormat', width: format.width, height: format.height);
    try {
      final printed = await Printing.directPrintPdf(
        printer: printer,
        name: 'Paper probe: $mode',
        format: format,
        usePrinterSettings: false,
        onLayout: (pageFormat) {
          _addLog(
            '$mode -> onLayout: page ${_mm(pageFormat.width)} x ${_mm(pageFormat.height)} mm, margins '
            'L ${_mm(pageFormat.marginLeft)} T ${_mm(pageFormat.marginTop)} '
            'R ${_mm(pageFormat.marginRight)} B ${_mm(pageFormat.marginBottom)} mm',
          );
          return _testPage(pageFormat, printer, requestedPaper, mode);
        },
      );
      _addLog('$mode on ${printer.name}: printed = $printed');
    } catch (error) {
      _addLog('$mode on ${printer.name} failed: $error');
    }
  }

  /// Opens the print dialog with a format, to check which paper it selects.
  Future<void> _printDialog({PrinterPaper? paper}) async {
    final requested = paper?.format ?? _dialogFormats[_dialogFormat]!;
    final format = _landscape ? requested.landscape : requested.portrait;
    final requestedName = paper == null ? _dialogFormat : '${paper.name} (${_mm(paper.width)} x ${_mm(paper.height)} mm)';
    final mode = 'layoutPdf ${_modernDialog ? 'modern' : 'classic'} dialog, requested $requestedName';
    final requestedPaper = PrinterPaper(id: '-', name: 'Requested $requestedName', width: format.width, height: format.height);
    try {
      final printed = await Printing.layoutPdf(
        name: 'Paper probe: $mode',
        format: format,
        usePrinterSettings: false,
        windowsModernDialog: _modernDialog,
        onLayout: (pageFormat) {
          _addLog(
            '$mode -> onLayout: page ${_mm(pageFormat.width)} x ${_mm(pageFormat.height)} mm, margins '
            'L ${_mm(pageFormat.marginLeft)} T ${_mm(pageFormat.marginTop)} '
            'R ${_mm(pageFormat.marginRight)} B ${_mm(pageFormat.marginBottom)} mm',
          );
          return _testPage(pageFormat, const Printer(url: 'dialog', name: 'Printer chosen in the dialog'), requestedPaper, mode);
        },
      );
      _addLog('$mode: printed = $printed');
    } catch (error) {
      _addLog('$mode failed: $error');
    }
  }

  /// Prints in a way that must fail, to check the job completes with an error.
  Future<void> _printError(String mode, Printer printer, PrinterPaper? paper) async {
    try {
      final printed = await Future.value(Printing.directPrintPdf(
        printer: printer,
        name: 'Paper probe: $mode',
        format: PdfPageFormat.a6,
        usePrinterSettings: false,
        paper: paper,
        onLayout: (pageFormat) => _testPage(pageFormat, printer, paper ?? _unknownPaper, mode),
      )).timeout(const Duration(seconds: 20));
      _addLog('$mode: printed = $printed (expected an error)');
    } catch (error) {
      _addLog('$mode failed as expected: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paper probe')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButton<Printer>(
                    isExpanded: true,
                    hint: const Text('Select a printer'),
                    value: _printer,
                    items: [for (final printer in _printers) DropdownMenuItem(value: printer, child: Text(printer.name))],
                    onChanged: _selectPrinter,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final paper in _papers)
                          ListTile(
                            dense: true,
                            selected: paper == _paper,
                            title: Text(paper.name),
                            subtitle: Text('id ${paper.id}: ${_mm(paper.width)} x ${_mm(paper.height)} mm'),
                            onTap: () => setState(() => _paper = paper),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_paper == null ? 'Select a paper' : 'Selected: ${_paper!.name} (id ${_paper!.id})'),
                  CheckboxListTile(
                    title: const Text('Landscape page'),
                    value: _landscape,
                    onChanged: (value) => setState(() => _landscape = value ?? false),
                  ),
                  FilledButton(
                    onPressed: _paper == null ? null : () => _printTest(selectPaper: true),
                    child: const Text('Print test page with paper:'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _paper == null ? null : () => _printTest(selectPaper: false),
                    child: const Text('Print test page via format match'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Standard format: the print dialog should open on it, direct printing should use it'),
                  Row(
                    children: [
                      DropdownButton<String>(
                        value: _dialogFormat,
                        items: [for (final name in _dialogFormats.keys) DropdownMenuItem(value: name, child: Text(name))],
                        onChanged: (value) => setState(() => _dialogFormat = value ?? _dialogFormat),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          title: const Text('Modern dialog'),
                          value: _modernDialog,
                          onChanged: (value) => setState(() => _modernDialog = value ?? false),
                        ),
                      ),
                    ],
                  ),
                  FilledButton(onPressed: _printDialog, child: const Text('Open print dialog')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _printer == null ? null : _printFormat,
                    child: const Text('Print directly on the selected printer with this format'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _paper == null ? null : () => _printDialog(paper: _paper),
                    child: Text(_paper == null ? 'Select a paper to open the dialog with its size' : 'Open print dialog with the size of ${_paper!.name}'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Error cases (each should log one error, nothing UNHANDLED)'),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _printer == null ? null : () => _printError('Unknown paper id', _printer!, _unknownPaper),
                    child: const Text('Print on a paper id the printer does not have'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => _printError('Missing printer with paper', _missingPrinter, _unknownPaper),
                    child: const Text('Print with paper: on a printer that does not exist'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => _printError('Missing printer via format match', _missingPrinter, null),
                    child: const Text('Print via format match on a printer that does not exist'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Log'),
                  Expanded(child: SelectableText(_log.join('\n'))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _unknownPaper = PrinterPaper(id: '9999', name: 'Unknown paper', width: 288, height: 432);

const _missingPrinter = Printer(url: 'Paper probe missing printer', name: 'Paper probe missing printer');

/// A page with a frame on the paper edge and a ruler from every edge, to read how much each side is cut off.
Future<Uint8List> _testPage(PdfPageFormat format, Printer printer, PrinterPaper paper, String mode) {
  const mm = PdfPageFormat.mm;
  const rulerLength = 15;
  final page = format.copyWith(marginLeft: 0, marginTop: 0, marginRight: 0, marginBottom: 0);
  final width = page.width, height = page.height;
  const labelStyle = pw.TextStyle(fontSize: 5);

  pw.Widget label(double left, double top, int value) =>
      pw.Positioned(left: left, top: top, child: pw.Text('$value', style: labelStyle));

  final doc = pw.Document()
    ..addPage(pw.Page(
      pageFormat: page,
      build: (_) => pw.Stack(
        fit: pw.StackFit.expand,
        children: [
          pw.Positioned.fill(
            child: pw.CustomPaint(
              painter: (canvas, size) {
                canvas
                  ..setStrokeColor(PdfColors.black)
                  ..setLineWidth(0.3)
                  ..drawRect(0, 0, size.x, size.y);
                for (int i = 0; i <= rulerLength; i++) {
                  final d = i * mm, tick = (i % 5 == 0 ? 4 : 2) * mm;
                  final cx = size.x / 2, cy = size.y / 2;
                  canvas
                    ..drawLine(d, cy, d, cy + tick)
                    ..drawLine(size.x - d, cy, size.x - d, cy + tick)
                    ..drawLine(cx, d, cx + tick, d)
                    ..drawLine(cx, size.y - d, cx + tick, size.y - d);
                }
                canvas.strokePath();
              },
            ),
          ),
          for (int value = 5; value <= rulerLength; value += 5) ...[
            label(value * mm - 2, height / 2 + 1, value),
            label(width - value * mm - 2, height / 2 + 1, value),
            label(width / 2 + 5 * mm, height - value * mm - 3, value),
            label(width / 2 + 5 * mm, value * mm - 3, value),
          ],
          pw.Center(
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(top: 25 * mm),
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(paper.name, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  pw.Text('id ${paper.id}, ${_mm(paper.width)} x ${_mm(paper.height)} mm', style: const pw.TextStyle(fontSize: 7)),
                  pw.Text(printer.name, style: const pw.TextStyle(fontSize: 7)),
                  pw.Text(mode, style: const pw.TextStyle(fontSize: 7)),
                  pw.Text(
                    'driver page ${_mm(format.width)} x ${_mm(format.height)} mm, margins L ${_mm(format.marginLeft)} '
                    'T ${_mm(format.marginTop)} R ${_mm(format.marginRight)} B ${_mm(format.marginBottom)} mm',
                    style: const pw.TextStyle(fontSize: 6),
                  ),
                  pw.Text(DateTime.now().toIso8601String(), style: const pw.TextStyle(fontSize: 6)),
                ],
              ),
            ),
          ),
        ],
      ),
    ));
  return doc.save();
}
