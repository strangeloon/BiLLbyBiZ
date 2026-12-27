import 'dart:typed_data';

import 'package:credit_ledger_app/features/bills/data/bill_invoice_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

class BillPreviewScreen extends StatefulWidget {
  const BillPreviewScreen({
    required this.invoice,
    required this.pdfBytes,
    required this.filePath,
    super.key,
  });

  final BillInvoiceData invoice;
  final Uint8List pdfBytes;
  final String filePath;

  @override
  State<BillPreviewScreen> createState() => _BillPreviewScreenState();
}

class _BillPreviewScreenState extends State<BillPreviewScreen> {
  final _previewKey = GlobalKey();
  final _transformationController = TransformationController();
  bool _sharing = false;
  bool _printing = false;

  String get _fileName => '${widget.invoice.billNumber}.pdf';

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bill Preview')),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onDoubleTap: _toggleZoom,
                    child: InteractiveViewer(
                      key: _previewKey,
                      transformationController: _transformationController,
                      minScale: 1.0,
                      maxScale: 4.0,
                      child: PdfPreview(
                        build: (_) async => widget.pdfBytes,
                        initialPageFormat: PdfPageFormat.a4,
                        allowPrinting: false,
                        allowSharing: false,
                        canChangePageFormat: false,
                        canChangeOrientation: false,
                        canDebug: false,
                        pdfFileName: _fileName,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Zoom out',
                          onPressed: () => _changeZoom(-0.5),
                          icon: const Icon(Icons.zoom_out),
                        ),
                        IconButton(
                          tooltip: 'Reset zoom',
                          onPressed: () => _zoomTo(1),
                          icon: const Icon(Icons.fit_screen),
                        ),
                        IconButton(
                          tooltip: 'Zoom in',
                          onPressed: () => _changeZoom(0.5),
                          icon: const Icon(Icons.zoom_in),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _sharing || _printing ? null : _sharePdf,
                      icon: _sharing
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.share_outlined),
                      label: const Text(
                        'Share PDF\n(WhatsApp/Email)',
                        textAlign: TextAlign.center,
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _printing || _sharing ? null : _printPdf,
                      icon: _printing
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.print_outlined),
                      label: const Text('Print'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleZoom() {
    final currentScale = _transformationController.value.getMaxScaleOnAxis();
    _zoomTo(currentScale > 1.05 ? 1 : 2);
  }

  void _changeZoom(double amount) {
    final currentScale = _transformationController.value.getMaxScaleOnAxis();
    _zoomTo((currentScale + amount).clamp(1.0, 4.0).toDouble());
  }

  void _zoomTo(double scale) {
    final renderObject = _previewKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return;
    }
    final currentScale = _transformationController.value.getMaxScaleOnAxis();
    if (currentScale == scale) {
      return;
    }
    final viewportCenter = renderObject.size.center(Offset.zero);
    final sceneCenter = _transformationController.toScene(viewportCenter);
    final scaleFactor = scale / currentScale;
    _transformationController.value = _transformationController.value.clone()
      ..translateByDouble(sceneCenter.dx, sceneCenter.dy, 0, 1)
      ..scaleByDouble(scaleFactor, scaleFactor, scaleFactor, 1)
      ..translateByDouble(-sceneCenter.dx, -sceneCenter.dy, 0, 1);
  }

  Future<void> _sharePdf() async {
    setState(() => _sharing = true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          title: 'Share $_fileName',
          subject: 'Invoice ${widget.invoice.billNumber}',
          text: 'Invoice ${widget.invoice.billNumber}',
          files: [XFile(widget.filePath)],
        ),
      );
    } catch (error) {
      _showError('Could not share the PDF: $error');
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  Future<void> _printPdf() async {
    setState(() => _printing = true);
    try {
      await Printing.layoutPdf(
        name: _fileName,
        format: PdfPageFormat.a4,
        dynamicLayout: false,
        onLayout: (_) async => widget.pdfBytes,
      );
    } catch (error) {
      _showError('Could not print the PDF: $error');
    } finally {
      if (mounted) {
        setState(() => _printing = false);
      }
    }
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
