/// Native device capabilities: Website-Exact Full-Bleed Vector PDF engine,
/// Android printing, local notifications, gallery & camera passport photos,
/// and runtime Android permissions.
///
/// Every PDF matches the exact visual geometry of `fee-ledger-2026-11-29.pdf`
/// and `src/lib/pdf/{kit,tabular-report,report-card,fee-statement,id-card,timetable}.ts`:
///  * Full-bleed 112pt Deep Navy `#0A2F6C` letterhead across full A4 width
///  * Full-bleed 6pt 62% / 38% Cobalt `#1256C4` & Ocean `#0A73A4` accent stripe
///  * Exact vector Shield + Open Book + Gold Torch + `SA` + Motto Ribbon crest
///  * 44pt left/right body margin (`507.28pt` content grid)
///  * `REPORT PARAMETERS` 3-column metadata grid + 3pt-accent KPI cards
///  * Compact 15pt Navy-header zebra tables (`#F7F7F7` odd rows, no heavy grid)
///  * Full-bleed 34pt `#F7F7F7` footer bar with page numbers & Altraware credit
///  * Strictly branded **Shule Altra** (zero purple, zero legacy school names).
library;

import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:permission_handler/permission_handler.dart';
import 'package:printing/printing.dart';

import '../data/demo_school_store.dart';
import '../data/learner.dart';
import '../data/sample_timetable.dart';
import '../data/school_repository.dart';
import '../format.dart';

bool get _isMobilePlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

abstract final class ShulePdfService {
  /// Synchronised automatically by [SchoolWorkspace] so printed PDFs reflect
  /// either the live Firestore school identity or the 5-Min White-Label Pitch
  /// Studio name/motto/location/logo.
  static SchoolIdentity activeIdentity = SchoolIdentity.fallback;
  static Uint8List? activeLogoBytes;

  // Exact RGB values verified from website's `fee-ledger-2026-11-29.pdf`
  static final PdfColor _navy = PdfColor.fromHex('#0A2F6C'); // (0.039, 0.186, 0.423)
  static final PdfColor _primary = PdfColor.fromHex('#1256C4'); // (0.071, 0.339, 0.769)
  static final PdfColor _accent = PdfColor.fromHex('#0A73A4'); // (0.037, 0.451, 0.643)
  static final PdfColor _gold = PdfColor.fromHex('#D4B04F'); // (0.83, 0.69, 0.31)
  static final PdfColor _ink = PdfColor.fromHex('#1F1F1F'); // (0.12, 0.12, 0.12)
  static final PdfColor _muted = PdfColor.fromHex('#666666'); // (0.40, 0.40, 0.40)
  static final PdfColor _line = PdfColor.fromHex('#DEDEDE'); // (0.87, 0.87, 0.87)
  static final PdfColor _soft = PdfColor.fromHex('#F7F7F7'); // (0.97, 0.97, 0.97)
  static final PdfColor _success = PdfColor.fromHex('#179966');
  static final PdfColor _danger = PdfColor.fromHex('#CC383D');
  static final PdfColor _warning = PdfColor.fromHex('#D98C1A');

  static const double _pageMarginH = 44.0;

  static String _ascii(String text) => text
      .replaceAll('·', '|')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('−', '-')
      .replaceAll('‘', "'")
      .replaceAll('’', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"')
      .replaceAll(RegExp(r'[^\x20-\x7E]'), '');

  static String _issuedDate() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')} ${months[now.month - 1]} ${now.year}';
  }

  static String _shortDate() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
  }

  static String _docStamp() {
    final now = DateTime.now();
    final ymd =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return 'SA-$ymd-${(now.millisecondsSinceEpoch % 8999 + 1000)}';
  }

  /// Exact vector school crest matching `drawCrest` in `fee-ledger-2026-11-29.pdf`:
  /// White shield with gold rim, navy open book, gold spine, gold torch flame,
  /// `SA` monogram, and white motto ribbon underneath.
  static pw.Widget _vectorCrest({double width = 42, double height = 48}) {
    return pw.Stack(
      alignment: pw.Alignment.center,
      children: [
        pw.CustomPaint(
          size: PdfPoint(width, height),
          painter: (PdfGraphics canvas, PdfPoint size) {
            final sx = size.x / 100.0;
            final sy = size.y / 116.0;
            // PDF graphics origin is bottom-left; flip y from SVG/top-down 0..116
            double x(double vx) => vx * sx;
            double y(double vy) => (116.0 - vy) * sy;

            // 1. White shield with gold rim
            canvas
              ..setFillColor(PdfColors.white)
              ..setStrokeColor(_gold)
              ..setLineWidth(1.2)
              ..moveTo(x(50), y(2))
              ..lineTo(x(95), y(16))
              ..lineTo(x(95), y(58))
              ..curveTo(x(95), y(88), x(72), y(106), x(50), y(115))
              ..curveTo(x(28), y(106), x(5), y(88), x(5), y(58))
              ..lineTo(x(5), y(16))
              ..closePath()
              ..fillAndStrokePath();

            // 2. Navy open book
            canvas
              ..setFillColor(_navy)
              ..moveTo(x(22), y(56))
              ..lineTo(x(50), y(49))
              ..lineTo(x(78), y(56))
              ..lineTo(x(78), y(77))
              ..lineTo(x(50), y(70))
              ..lineTo(x(22), y(77))
              ..closePath()
              ..fillPath();

            // 3. Gold book spine
            canvas
              ..setStrokeColor(_gold)
              ..setLineWidth(0.8)
              ..moveTo(x(50), y(49))
              ..lineTo(x(50), y(70))
              ..strokePath();

            // 4. Gold torch flame
            canvas
              ..setFillColor(_gold)
              ..moveTo(x(50), y(20))
              ..curveTo(x(58), y(30), x(60), y(38), x(56), y(45))
              ..curveTo(x(52), y(38), x(46), y(41), x(48), y(47))
              ..curveTo(x(42), y(42), x(43), y(29), x(50), y(20))
              ..closePath()
              ..fillPath();

            // 5. White motto ribbon at base
            canvas
              ..setFillColor(PdfColors.white)
              ..moveTo(x(20), y(100))
              ..lineTo(x(80), y(100))
              ..lineTo(x(74), y(108))
              ..lineTo(x(26), y(108))
              ..closePath()
              ..fillPath();
          },
        ),
        pw.Positioned(
          top: height * 0.49,
          child: pw.Text(
            'SA',
            style: pw.TextStyle(
              color: _gold,
              fontSize: (width * 0.145).clamp(5.2, 7.5),
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  /// Full-bleed 112pt Deep Navy letterhead + 6pt 62%/38% split cobalt/ocean bar.
  static pw.Widget _fullBleedLetterhead({
    required String title,
    required String reference,
    required String subtitle,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          height: 112,
          color: _navy,
          padding: const pw.EdgeInsets.fromLTRB(_pageMarginH, 16, _pageMarginH, 14),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (activeLogoBytes != null && activeLogoBytes!.isNotEmpty)
                pw.Container(
                  width: 46,
                  height: 46,
                  padding: const pw.EdgeInsets.all(2),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.ClipRRect(
                    horizontalRadius: 6,
                    verticalRadius: 6,
                    child: pw.Image(
                      pw.MemoryImage(activeLogoBytes!),
                      fit: pw.BoxFit.cover,
                    ),
                  ),
                )
              else
                _vectorCrest(width: 42, height: 48),
              pw.SizedBox(width: 16),
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _ascii(activeIdentity.name.toUpperCase()),
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 13.5,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      _ascii('${activeIdentity.address}, ${activeIdentity.locationLabel}'),
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 7.5),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _ascii('${activeIdentity.contactEmail} | ${activeIdentity.contactPhone}'),
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 7.5),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _ascii('NECTA Centre ${activeIdentity.centerId}'),
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 6.8),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      _ascii(title.toUpperCase()),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 5),
                    pw.Text(
                      _ascii('Ref $reference'),
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 7),
                    ),
                    pw.SizedBox(height: 2.5),
                    pw.Text(
                      _ascii('Issued ${_issuedDate()}'),
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 7),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Full-bleed 6pt split accent bar (62% Cobalt, 38% Ocean — zero purple)
        pw.Row(
          children: [
            pw.Expanded(flex: 62, child: pw.Container(height: 6, color: _primary)),
            pw.Expanded(flex: 38, child: pw.Container(height: 6, color: _accent)),
          ],
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(_pageMarginH, 8, _pageMarginH, 4),
          child: pw.Text(
            _ascii(subtitle),
            style: pw.TextStyle(color: _muted, fontSize: 8.5),
          ),
        ),
      ],
    );
  }

  /// Continuation page header on pages 2+ matching `fee-ledger-2026-11-29.pdf`.
  static pw.Widget _continuationHeader({required String title}) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          height: 26,
          color: _navy,
          padding: const pw.EdgeInsets.symmetric(horizontal: _pageMarginH),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'SHULE ALTRA',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                _ascii(title.toUpperCase()),
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 7.5),
              ),
            ],
          ),
        ),
        pw.Row(
          children: [
            pw.Expanded(flex: 62, child: pw.Container(height: 3, color: _primary)),
            pw.Expanded(flex: 38, child: pw.Container(height: 3, color: _accent)),
          ],
        ),
        pw.SizedBox(height: 14),
      ],
    );
  }

  /// Full-bleed 34pt soft footer bar matching `fee-ledger-2026-11-29.pdf`.
  static pw.Widget _fullBleedFooter(pw.Context ctx, String docStamp) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      height: 34,
      decoration: pw.BoxDecoration(
        color: _soft,
        border: pw.Border(top: pw.BorderSide(color: _line, width: 0.7)),
      ),
      padding: const pw.EdgeInsets.symmetric(horizontal: _pageMarginH, vertical: 6),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text(
                _ascii('Computer-generated report | vector PDF | official institutional copy'),
                style: pw.TextStyle(color: _muted, fontSize: 6.5),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                _ascii('Doc $docStamp | Page ${ctx.pageNumber} of ${ctx.pagesCount}'),
                style: pw.TextStyle(color: _muted, fontSize: 6.5),
              ),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text(
                _ascii('SHULE ALTRA | Elimu Kwanza'),
                style: pw.TextStyle(
                  color: _navy,
                  fontSize: 6.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                _ascii('Shule Altra by Altraware Technology | +255 792 867 427'),
                style: pw.TextStyle(color: _muted, fontSize: 6.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Section title: 3×14pt cobalt bar + bold uppercase navy label + hairline.
  static pw.Widget _sectionTitle(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 12, bottom: 8),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Container(width: 3, height: 14, color: _primary),
              pw.SizedBox(width: 6),
              pw.Text(
                _ascii(text.toUpperCase()),
                style: pw.TextStyle(
                  color: _navy,
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Container(height: 0.7, color: _line),
        ],
      ),
    );
  }

  /// Clean 3-column metadata key/value grid matching `REPORT PARAMETERS`.
  static pw.Widget _keyValueGrid(List<({String label, String value})> items) {
    final rows = <pw.Widget>[];
    for (var i = 0; i < items.length; i += 3) {
      final slice = items.sublist(i, (i + 3).clamp(0, items.length));
      rows.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < 3; c++) ...[
                if (c > 0)
                  pw.Container(
                    width: 0.6,
                    height: 24,
                    margin: const pw.EdgeInsets.symmetric(horizontal: 10),
                    color: _line,
                  ),
                pw.Expanded(
                  child: c < slice.length
                      ? pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              _ascii(slice[c].label.toUpperCase()),
                              style: pw.TextStyle(
                                color: _muted,
                                fontSize: 6.6,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 2.5),
                            pw.Text(
                              _ascii(slice[c].value),
                              style: pw.TextStyle(
                                color: _ink,
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        )
                      : pw.SizedBox(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return pw.Column(children: rows);
  }

  /// 3pt left-accent KPI summary card matching `fee-ledger-2026-11-29.pdf`.
  static pw.Widget _kpiCard({
    required String label,
    required String value,
    required PdfColor accent,
    String? caption,
  }) {
    return pw.Expanded(
      child: pw.Container(
        decoration: pw.BoxDecoration(
          color: _soft,
          border: pw.Border(
            left: pw.BorderSide(color: accent, width: 3),
            top: pw.BorderSide(color: _line, width: 0.6),
            right: pw.BorderSide(color: _line, width: 0.6),
            bottom: pw.BorderSide(color: _line, width: 0.6),
          ),
        ),
        padding: const pw.EdgeInsets.fromLTRB(9, 8, 8, 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Text(
              _ascii(label.toUpperCase()),
              style: pw.TextStyle(
                color: _muted,
                fontSize: 6.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              _ascii(value),
              style: pw.TextStyle(
                color: _navy,
                fontSize: 11.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if (caption != null) ...[
              pw.SizedBox(height: 2),
              pw.Text(
                _ascii(caption),
                style: pw.TextStyle(color: _muted, fontSize: 6.5),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Wraps a non-spanning single block with the exact 44pt website body margin
  /// while keeping `MultiPage(margin: zero)` full-bleed for headers & footers.
  static pw.Widget _padded(pw.Widget child) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: _pageMarginH),
        child: child,
      );

  /// Crisp 15pt Navy-header Zebra table matching `fee-ledger-2026-11-29.pdf`.
  /// Emits a direct `SpanningWidget` (`pw.Table`) with 44pt transparent outer
  /// columns so `MultiPage` paginates seamlessly across pages and repeats the
  /// deep navy header row on every continuation page (`repeat: true`).
  static pw.Widget _zebraTable({
    required List<String> headers,
    required List<List<String>> rows,
    Map<int, pw.TableColumnWidth>? columnWidths,
    Set<int> rightAlignColumns = const {},
  }) {
    final shiftedWidths = <int, pw.TableColumnWidth>{
      0: const pw.FixedColumnWidth(_pageMarginH),
      for (var c = 0; c < headers.length; c++)
        c + 1: columnWidths?[c] ?? const pw.FlexColumnWidth(1),
      headers.length + 1: const pw.FixedColumnWidth(_pageMarginH),
    };

    return pw.Table(
      columnWidths: shiftedWidths,
      children: [
        pw.TableRow(
          repeat: true,
          children: [
            pw.SizedBox(),
            for (var c = 0; c < headers.length; c++)
              pw.Container(
                color: _navy,
                padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4.5),
                child: pw.Text(
                  _ascii(headers[c].toUpperCase()),
                  textAlign: rightAlignColumns.contains(c)
                      ? pw.TextAlign.right
                      : pw.TextAlign.left,
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            pw.SizedBox(),
          ],
        ),
        for (var r = 0; r < rows.length; r++)
          pw.TableRow(
            children: [
              pw.SizedBox(),
              for (var c = 0; c < rows[r].length; c++)
                pw.Container(
                  decoration: pw.BoxDecoration(
                    color: r.isOdd ? _soft : PdfColors.white,
                    border: r == rows.length - 1
                        ? pw.Border(bottom: pw.BorderSide(color: _line, width: 0.7))
                        : null,
                  ),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                  child: pw.Text(
                    _ascii(rows[r][c]),
                    textAlign: rightAlignColumns.contains(c)
                        ? pw.TextAlign.right
                        : pw.TextAlign.left,
                    style: pw.TextStyle(
                      color: _ink,
                      fontSize: 7.6,
                    ),
                  ),
                ),
              pw.SizedBox(),
            ],
          ),
      ],
    );
  }

  static pw.Widget _signatureRow(List<String> roles) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 22),
      child: pw.Row(
        children: [
          for (var i = 0; i < roles.length; i++) ...[
            if (i > 0) pw.SizedBox(width: 24),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(height: 0.7, color: _muted),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    _ascii(roles[i]),
                    style: pw.TextStyle(
                      color: _navy,
                      fontSize: 7.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Date & Stamp',
                    style: pw.TextStyle(color: _muted, fontSize: 6.5),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 1. Official Fee Collection Ledger PDF — matches attached `fee-ledger-2026-11-29.pdf`.
  static Future<Uint8List> buildFeeLedgerPdf({
    required List<FeeTransaction> transactions,
    required int cohortSize,
  }) async {
    final doc = pw.Document();
    final stamp = _docStamp();
    final ref = 'RPT-FEELEDGER-${DateTime.now().year}${DateTime.now().month.toString().padLeft(2, '0')}${DateTime.now().day.toString().padLeft(2, '0')}';

    final verifiedTotal = transactions
        .where((t) => t.status == 'Verified')
        .fold<double>(0, (s, t) => s + t.amount);
    final awaitingTotal = transactions
        .where((t) => t.status != 'Verified')
        .fold<double>(0, (s, t) => s + t.amount);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 60,
        margin: pw.EdgeInsets.zero,
        header: (ctx) => ctx.pageNumber == 1
            ? _fullBleedLetterhead(
                title: 'Fee Collection Ledger',
                reference: ref,
                subtitle: 'Every captured payment | ${SchoolProfile.termLabel}',
              )
            : _continuationHeader(title: 'Fee Collection Ledger'),
        footer: (ctx) => _fullBleedFooter(ctx, stamp),
        build: (ctx) => [
          _padded(_sectionTitle('Report Parameters')),
          _padded(
            _keyValueGrid([
              (label: 'Institution', value: SchoolProfile.schoolName),
              (label: 'Cohort', value: '$cohortSize learners'),
              (label: 'Term', value: SchoolProfile.termLabel),
              (label: 'Generated', value: _shortDate()),
              (label: 'Prepared By', value: 'Institutional Registry'),
              (label: 'Currency', value: 'TZS'),
            ]),
          ),
          pw.SizedBox(height: 6),
          _padded(
            pw.Row(
              children: [
                _kpiCard(
                  label: 'Verified Value',
                  value: formatTzs(verifiedTotal),
                  accent: _success,
                ),
                pw.SizedBox(width: 10),
                _kpiCard(
                  label: 'Awaiting Verification',
                  value: formatTzs(awaitingTotal),
                  accent: _warning,
                ),
                pw.SizedBox(width: 10),
                _kpiCard(
                  label: 'Receipts In Window',
                  value: '${transactions.length}',
                  accent: _primary,
                ),
              ],
            ),
          ),
          _padded(_sectionTitle('Ledger Entries')),
          _zebraTable(
            headers: const ['Date', 'Reference', 'Learner', 'Class', 'Method', 'Status', 'Amount'],
            columnWidths: const {
              0: pw.FlexColumnWidth(1.2),
              1: pw.FlexColumnWidth(1.9),
              2: pw.FlexColumnWidth(2.6),
              3: pw.FlexColumnWidth(1.0),
              4: pw.FlexColumnWidth(1.4),
              5: pw.FlexColumnWidth(1.1),
              6: pw.FlexColumnWidth(1.5),
            },
            rightAlignColumns: const {6},
            rows: [
              for (final tx in transactions)
                [
                  tx.dateLabel,
                  tx.controlNumber,
                  tx.studentName,
                  tx.className,
                  tx.paymentMethod,
                  tx.status,
                  formatTzs(tx.amount),
                ],
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  /// 2. Official NECTA Academic Report Card PDF — full-bleed website format.
  static Future<Uint8List> buildReportCardPdf({
    required Learner learner,
    required Map<String, int> scores,
    required NectaDivisionResult result,
  }) async {
    final doc = pw.Document();
    final stamp = _docStamp();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 60,
        margin: pw.EdgeInsets.zero,
        header: (ctx) => ctx.pageNumber == 1
            ? _fullBleedLetterhead(
                title: 'Academic Progress Report',
                reference: 'RC-${learner.id}',
                subtitle: 'NECTA CSEE Assessment | ${SchoolProfile.termLabel}',
              )
            : _continuationHeader(title: 'Academic Progress Report'),
        footer: (ctx) => _fullBleedFooter(ctx, stamp),
        build: (ctx) => [
          _padded(_sectionTitle('Candidate Particulars')),
          _padded(
            _keyValueGrid([
              (label: 'Learner Name', value: learner.name),
              (label: 'Admission No', value: learner.id),
              (label: 'Class & Stream', value: '${learner.className} ${learner.stream}'),
              (label: 'Residence', value: learner.type),
              (label: 'Guardian', value: learner.guardianName),
              (label: 'Academic Term', value: SchoolProfile.termLabel),
            ]),
          ),
          pw.SizedBox(height: 6),
          _padded(
            pw.Row(
              children: [
                _kpiCard(
                  label: 'Mean Score',
                  value: '${result.average.toStringAsFixed(1)}%',
                  accent: _primary,
                ),
                pw.SizedBox(width: 10),
                _kpiCard(
                  label: 'NECTA Division',
                  value: result.division,
                  accent: _success,
                ),
                pw.SizedBox(width: 10),
                _kpiCard(
                  label: 'Best 7 Points',
                  value: '${result.points} PTS',
                  accent: _accent,
                ),
              ],
            ),
          ),
          _padded(_sectionTitle('Subject Performance')),
          _zebraTable(
            headers: const ['Subject', 'Score (%)', 'Grade', 'Points', 'Remarks'],
            columnWidths: const {
              0: pw.FlexColumnWidth(2.8),
              1: pw.FlexColumnWidth(1.1),
              2: pw.FlexColumnWidth(0.9),
              3: pw.FlexColumnWidth(0.9),
              4: pw.FlexColumnWidth(1.8),
            },
            rightAlignColumns: const {1, 3},
            rows: [
              for (final entry in scores.entries)
                [
                  entry.key,
                  '${entry.value}',
                  NectaGrading.gradeLetter(entry.value),
                  '${NectaGrading.gradePoints(entry.value)}',
                  entry.value >= 75
                      ? 'Excellent'
                      : entry.value >= 65
                          ? 'Very Good'
                          : entry.value >= 45
                              ? 'Good'
                              : entry.value >= 30
                                  ? 'Satisfactory'
                                  : 'Needs Support',
                ],
            ],
          ),
          pw.SizedBox(height: 12),
          _padded(
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: _soft,
                border: pw.Border.all(color: _line, width: 0.7),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'CLASS MASTER REMARKS',
                    style: pw.TextStyle(
                      color: _navy,
                      fontSize: 7.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    _ascii(
                      '${learner.name} achieved ${result.division} (${result.average.toStringAsFixed(1)}% average, ${result.points} points). Continue consistent revision ahead of NECTA CSEE.',
                    ),
                    style: pw.TextStyle(color: _ink, fontSize: 8.2),
                  ),
                ],
              ),
            ),
          ),
          _padded(_signatureRow(const ['Class Teacher', 'Academic Master', 'Head Master'])),
        ],
      ),
    );
    return doc.save();
  }

  /// "M-Pesa Lipa Namba · 5512345 · SHULE ALTRA" — or the merchant id when the
  /// channel has no account number. Same order as `describePaymentChannel` on
  /// web, so both statements read alike.
  static String _paymentChannelLine(PaymentChannel channel) {
    final parts = <String>[channel.label];
    if (channel.number.isNotEmpty) {
      parts.add(channel.number);
    } else if (channel.merchantId.isNotEmpty) {
      parts.add('merchant ${channel.merchantId}');
    }
    if (channel.accountName.isNotEmpty) parts.add(channel.accountName);
    return parts.join(' · ');
  }

  /// 3. Official Fee Statement PDF — full-bleed website format.
  static Future<Uint8List> buildFeeStatementPdf({
    required Learner learner,
    required double annualFee,
    required double paid,
    required List<FeeTransaction> transactions,
  }) async {
    final doc = pw.Document();
    final stamp = _docStamp();
    final studentTx = transactions.where((t) => t.studentId == learner.id).toList();
    final balance = learner.balance ?? 0;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 60,
        margin: pw.EdgeInsets.zero,
        header: (ctx) => ctx.pageNumber == 1
            ? _fullBleedLetterhead(
                title: 'Student Fee Statement',
                reference: 'FS-${learner.id}',
                subtitle: 'Official Accounts Statement | ${SchoolProfile.termLabel}',
              )
            : _continuationHeader(title: 'Student Fee Statement'),
        footer: (ctx) => _fullBleedFooter(ctx, stamp),
        build: (ctx) => [
          _padded(_sectionTitle('Account Particulars')),
          _padded(
            _keyValueGrid([
              (label: 'Learner Name', value: learner.name),
              (label: 'Admission No', value: learner.id),
              (label: 'Class & Residence', value: '${learner.className} | ${learner.type}'),
              (label: 'Guardian', value: learner.guardianName),
              (label: 'Guardian Phone', value: learner.guardianPhone),
              (label: 'Currency', value: 'TZS'),
            ]),
          ),
          pw.SizedBox(height: 6),
          _padded(
            pw.Row(
              children: [
                _kpiCard(
                  label: 'Annual Billed',
                  value: formatTzs(annualFee),
                  accent: _navy,
                ),
                pw.SizedBox(width: 10),
                _kpiCard(
                  label: 'Total Paid',
                  value: formatTzs(paid),
                  accent: _success,
                ),
                pw.SizedBox(width: 10),
                _kpiCard(
                  label: 'Balance Due',
                  value: balance == 0 ? 'CLEARED' : formatTzs(balance),
                  accent: balance == 0 ? _success : _danger,
                ),
              ],
            ),
          ),
          _padded(_sectionTitle('Payment Receipts')),
          if (studentTx.isEmpty)
            _padded(
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                color: _soft,
                child: pw.Text(
                  'No payments recorded for this learner in the current window.',
                  style: pw.TextStyle(color: _muted, fontSize: 8),
                ),
              ),
            )
          else
            _zebraTable(
              headers: const ['Date', 'Control / Ref', 'Category', 'Method', 'Status', 'Amount'],
              rightAlignColumns: const {5},
              rows: [
                for (final tx in studentTx)
                  [
                    tx.dateLabel,
                    tx.controlNumber,
                    tx.feeType,
                    tx.paymentMethod,
                    tx.status,
                    formatTzs(tx.amount),
                  ],
              ],
            ),
          // The school's own collection accounts, when it has configured them
          // in Settings. Printed after the receipts so "pay here" is the last
          // thing a guardian reads on the page.
          if (activeIdentity.paymentChannels.isNotEmpty)
            _padded(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _sectionTitle('Where to Pay'),
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(
                      color: _soft,
                      border: pw.Border.all(color: _line, width: 0.5),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        for (final channel in activeIdentity.paymentChannels)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(bottom: 3),
                            child: pw.Text(
                              _paymentChannelLine(channel),
                              style: pw.TextStyle(
                                color: _ink,
                                fontSize: 8.5,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          _padded(_signatureRow(const ['School Bursar', 'Accounts Officer', 'Head Master'])),
        ],
      ),
    );
    return doc.save();
  }

  /// 4. Official ISO ID-1 Student ID Card PDF (85.6 × 54mm card on A4 sheet).
  static Future<Uint8List> buildStudentIdCardPdf({
    required Learner learner,
    Uint8List? photoBytes,
  }) async {
    final doc = pw.Document();
    final photo = photoBytes != null ? pw.MemoryImage(photoBytes) : null;
    final stamp = _docStamp();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _fullBleedLetterhead(
              title: 'Student Identity Card',
              reference: 'ID-${learner.id}',
              subtitle: 'ISO/IEC 7810 ID-1 Print Sheet | ${SchoolProfile.termLabel}',
            ),
            pw.Expanded(
              child: pw.Center(
                child: pw.Container(
                  width: 242.65,
                  height: 153.07,
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    border: pw.Border.all(color: _navy, width: 1.1),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      pw.Container(
                        color: _navy,
                        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: pw.Row(
                          children: [
                            _vectorCrest(width: 22, height: 26),
                            pw.SizedBox(width: 7),
                            pw.Expanded(
                              child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text(
                                    'SHULE ALTRA',
                                    style: pw.TextStyle(
                                      color: PdfColors.white,
                                      fontSize: 8.5,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                  pw.Text(
                                    'OFFICIAL STUDENT ID CARD',
                                    style: const pw.TextStyle(
                                      color: PdfColors.white,
                                      fontSize: 5.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            pw.Text(
                              '2026',
                              style: pw.TextStyle(
                                color: _gold,
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.Row(
                        children: [
                          pw.Expanded(flex: 62, child: pw.Container(height: 3, color: _primary)),
                          pw.Expanded(flex: 38, child: pw.Container(height: 3, color: _accent)),
                        ],
                      ),
                      pw.Expanded(
                        child: pw.Padding(
                          padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 6),
                          child: pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.center,
                            children: [
                              pw.Container(
                                width: 52,
                                height: 64,
                                decoration: pw.BoxDecoration(
                                  color: _soft,
                                  border: pw.Border.all(color: _line, width: 0.8),
                                  borderRadius: pw.BorderRadius.circular(4),
                                ),
                                alignment: pw.Alignment.center,
                                child: photo != null
                                    ? pw.Image(photo, fit: pw.BoxFit.cover)
                                    : pw.Text(
                                        learner.initials,
                                        style: pw.TextStyle(
                                          color: _navy,
                                          fontSize: 16,
                                          fontWeight: pw.FontWeight.bold,
                                        ),
                                      ),
                              ),
                              pw.SizedBox(width: 10),
                              pw.Expanded(
                                child: pw.Column(
                                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                                  mainAxisAlignment: pw.MainAxisAlignment.center,
                                  children: [
                                    pw.Text(
                                      _ascii(learner.name),
                                      maxLines: 2,
                                      style: pw.TextStyle(
                                        color: _navy,
                                        fontSize: 8.5,
                                        fontWeight: pw.FontWeight.bold,
                                      ),
                                    ),
                                    pw.SizedBox(height: 3),
                                    pw.Text(
                                      _ascii('ID: ${learner.id}'),
                                      style: pw.TextStyle(color: _ink, fontSize: 7.2),
                                    ),
                                    pw.Text(
                                      _ascii('${learner.className} ${learner.stream} | ${learner.type}'),
                                      style: pw.TextStyle(color: _muted, fontSize: 6.8),
                                    ),
                                    pw.SizedBox(height: 4),
                                    pw.Text(
                                      _ascii('Emergency: ${learner.guardianPhone}'),
                                      style: pw.TextStyle(color: _muted, fontSize: 6.3),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      pw.Container(
                        color: _soft,
                        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              'Valid Academic Year 2026',
                              style: pw.TextStyle(color: _muted, fontSize: 5.8),
                            ),
                            pw.Text(
                              'Elimu Kwanza',
                              style: pw.TextStyle(
                                color: _navy,
                                fontSize: 5.8,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _fullBleedFooter(ctx, stamp),
          ],
        ),
      ),
    );
    return doc.save();
  }

  /// 5. Institutional Class / Boarding / Transport Register PDF — role-safe
  /// (when `includeBalances` is false, omits fee balances cleanly!).
  static Future<Uint8List> buildClassRegisterPdf({
    required String title,
    required List<Learner> learners,
    required String Function(String learnerId) attendanceOf,
    bool includeBalances = true,
  }) async {
    final doc = pw.Document();
    final stamp = _docStamp();
    final present = learners.where((l) => attendanceOf(l.id) == 'Present').length;
    final absent = learners.where((l) => attendanceOf(l.id) == 'Absent').length;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 60,
        margin: pw.EdgeInsets.zero,
        header: (ctx) => ctx.pageNumber == 1
            ? _fullBleedLetterhead(
                title: title,
                reference: 'RPT-REG-${learners.length}',
                subtitle: 'Official Institutional Register | ${SchoolProfile.termLabel}',
              )
            : _continuationHeader(title: title),
        footer: (ctx) => _fullBleedFooter(ctx, stamp),
        build: (ctx) => [
          _padded(_sectionTitle('Report Parameters')),
          _padded(
            _keyValueGrid([
              (label: 'Institution', value: SchoolProfile.schoolName),
              (label: 'Records', value: '${learners.length} learners'),
              (label: 'Term', value: SchoolProfile.termLabel),
              (label: 'Present Today', value: '$present'),
              (label: 'Absent Today', value: '$absent'),
              (label: 'Generated', value: _shortDate()),
            ]),
          ),
          _padded(_sectionTitle('Register Entries')),
          _zebraTable(
            headers: includeBalances
                ? const ['Admission ID', 'Full Name', 'Class', 'Type', 'Today', 'Balance']
                : const ['Admission ID', 'Full Name', 'Class', 'Type', 'Today', 'Guardian Phone'],
            rightAlignColumns: includeBalances ? const {5} : const {},
            rows: [
              for (final l in learners)
                [
                  l.id,
                  l.name,
                  '${l.className} ${l.stream}',
                  l.type,
                  attendanceOf(l.id),
                  includeBalances
                      ? ((l.balance ?? 0) == 0 ? 'Cleared' : formatTzs(l.balance))
                      : l.guardianPhone,
                ],
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  /// Compact 66pt full-bleed Deep Navy letterhead optimized for A4 Landscape
  /// schedules so full Mon–Fri timetables fit spaciously on a single page.
  static pw.Widget _landscapeLetterhead({
    required String title,
    required String reference,
    required String subtitle,
  }) {
    const padH = 28.0;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          height: 66,
          color: _navy,
          padding: const pw.EdgeInsets.fromLTRB(padH, 10, padH, 8),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (activeLogoBytes != null && activeLogoBytes!.isNotEmpty)
                pw.Container(
                  width: 38,
                  height: 38,
                  padding: const pw.EdgeInsets.all(2),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.ClipRRect(
                    horizontalRadius: 4,
                    verticalRadius: 4,
                    child: pw.Image(
                      pw.MemoryImage(activeLogoBytes!),
                      fit: pw.BoxFit.cover,
                    ),
                  ),
                )
              else
                _vectorCrest(width: 34, height: 40),
              pw.SizedBox(width: 12),
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _ascii(activeIdentity.name.toUpperCase()),
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 12.5,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _ascii('${activeIdentity.locationLabel}  |  NECTA Centre ${activeIdentity.centerId}  |  ${activeIdentity.contactPhone}'),
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 7.2),
                    ),
                  ],
                ),
              ),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      _ascii(title.toUpperCase()),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _ascii('$subtitle  |  Ref $reference  |  ${_shortDate()}'),
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(color: PdfColors.white, fontSize: 7),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        pw.Row(
          children: [
            pw.Expanded(flex: 62, child: pw.Container(height: 4, color: _primary)),
            pw.Expanded(flex: 38, child: pw.Container(height: 4, color: _accent)),
          ],
        ),
      ],
    );
  }

  static pw.Widget _landscapeFooter(pw.Context ctx, String docStamp) {
    const padH = 28.0;
    return pw.Container(
      height: 24,
      decoration: pw.BoxDecoration(
        color: _soft,
        border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6)),
      ),
      padding: const pw.EdgeInsets.symmetric(horizontal: padH),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            _ascii('${activeIdentity.shortName} | Official Academic Timetable | Doc $docStamp | Page ${ctx.pageNumber} of ${ctx.pagesCount}'),
            style: pw.TextStyle(color: _muted, fontSize: 6.5),
          ),
          pw.Text(
            _ascii('Shule Altra by Altraware Technology | ${activeIdentity.motto}'),
            style: pw.TextStyle(color: _navy, fontSize: 6.5, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }

  /// Builds a crisp, edge-to-edge A4 Landscape single-page weekly timetable
  /// page for one [className] + [stream] with full-width Break & Lunch bands
  /// and bold Subject + Teacher 2-line cells.
  static pw.Page _buildSingleClassTimetablePage({
    required String className,
    required String stream,
    required Map<String, List<SampleLesson>> lessonsByDay,
    required String stamp,
  }) {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
    const padH = 28.0;
    final softBlue = PdfColor.fromHex('#EAF2FF');
    final gridLine = PdfColor.fromHex('#CBD7EA');

    // Collect ordered unique time slots across Mon–Fri
    final slotTimes = <String>[];
    for (final day in days) {
      for (final p in (lessonsByDay[day] ?? const <SampleLesson>[])) {
        if (!slotTimes.contains(p.time)) {
          slotTimes.add(p.time);
        }
      }
    }
    slotTimes.sort();

    SampleLesson? findLesson(String day, String time) {
      for (final p in (lessonsByDay[day] ?? const <SampleLesson>[])) {
        if (p.time == time) return p;
      }
      return null;
    }

    pw.TableRow buildBreakRow(String timeRange, String label) {
      return pw.TableRow(
        decoration: pw.BoxDecoration(color: softBlue),
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            alignment: pw.Alignment.center,
            child: pw.Text(
              _ascii(timeRange),
              style: pw.TextStyle(
                color: _navy,
                fontSize: 7.4,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          for (var d = 0; d < days.length; d++)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              alignment: pw.Alignment.center,
              child: pw.Text(
                d == 2 ? _ascii(label) : '-',
                style: pw.TextStyle(
                  color: _primary,
                  fontSize: 7.2,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.4,
                ),
              ),
            ),
        ],
      );
    }

    final tableRows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: _navy),
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            alignment: pw.Alignment.center,
            child: pw.Text(
              'TIME',
              style: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          for (final day in days)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
              alignment: pw.Alignment.center,
              child: pw.Text(
                day.toUpperCase(),
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 8.2,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.4,
                ),
              ),
            ),
        ],
      ),
    ];

    var insertedTeaBreak = false;
    var insertedLunchBreak = false;
    for (var i = 0; i < slotTimes.length; i++) {
      final time = slotTimes[i];
      if (!insertedTeaBreak && time.compareTo('10:15') >= 0 && i > 0) {
        tableRows.add(buildBreakRow('10:00 - 10:20', 'MORNING TEA BREAK'));
        insertedTeaBreak = true;
      }
      if (!insertedLunchBreak && time.compareTo('13:30') >= 0 && i > 0) {
        tableRows.add(buildBreakRow('13:00 - 14:00', 'LUNCH & DINING HALL BREAK'));
        insertedLunchBreak = true;
      }

      tableRows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _soft : PdfColors.white,
          ),
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6.5),
              alignment: pw.Alignment.center,
              child: pw.Text(
                _ascii(time),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  color: _navy,
                  fontSize: 7.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            for (final day in days)
              () {
                final slot = findLesson(day, time);
                return pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
                  child: slot == null
                      ? pw.Center(
                          child: pw.Text(
                            '-',
                            style: pw.TextStyle(color: _muted, fontSize: 7.5),
                          ),
                        )
                      : pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          children: [
                            pw.Text(
                              _ascii(slot.subject),
                              style: pw.TextStyle(
                                color: _navy,
                                fontSize: 8.4,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 1.5),
                            pw.Text(
                              _ascii(slot.teacher),
                              style: pw.TextStyle(
                                color: _muted,
                                fontSize: 7.0,
                              ),
                            ),
                          ],
                        ),
                );
              }(),
          ],
        ),
      );
    }

    return pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _landscapeLetterhead(
            title: '$className Stream $stream — Weekly Timetable',
            reference: 'TT-${className.replaceAll(' ', '')}-$stream',
            subtitle: SchoolProfile.termLabel,
          ),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(padH, 12, padH, 8),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Row(
                        children: [
                          pw.Container(width: 3, height: 12, color: _primary),
                          pw.SizedBox(width: 6),
                          pw.Text(
                            _ascii('$className STREAM $stream  |  MONDAY TO FRIDAY MASTER SCHEDULE'),
                            style: pw.TextStyle(
                              color: _navy,
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                      pw.Text(
                        _ascii('${slotTimes.length} periods/day  |  40 min per period'),
                        style: pw.TextStyle(color: _muted, fontSize: 7.5),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 8),
                  pw.Table(
                    border: pw.TableBorder.all(color: gridLine, width: 0.6),
                    columnWidths: const <int, pw.TableColumnWidth>{
                      0: pw.FixedColumnWidth(84),
                      1: pw.FlexColumnWidth(1),
                      2: pw.FlexColumnWidth(1),
                      3: pw.FlexColumnWidth(1),
                      4: pw.FlexColumnWidth(1),
                      5: pw.FlexColumnWidth(1),
                    },
                    children: tableRows,
                  ),
                  pw.Spacer(),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'Academic Master: ____________________________    Date: ____________',
                        style: pw.TextStyle(color: _muted, fontSize: 7.5),
                      ),
                      pw.Text(
                        'Head Master Approval & Stamp: ____________________________',
                        style: pw.TextStyle(color: _muted, fontSize: 7.5),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          _landscapeFooter(ctx, stamp),
        ],
      ),
    );
  }

  /// 6. Official Landscape Weekly Class Timetable PDF — full-width single-page
  /// Mon–Fri grid utilizing the entire A4 Landscape canvas cleanly.
  static Future<Uint8List> buildTimetablePdf({
    required String className,
    required String stream,
    SchoolWorkspace? workspace,
  }) async {
    final doc = pw.Document();
    final stamp = _docStamp();
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
    final lessonsByDay = <String, List<SampleLesson>>{
      for (final day in days)
        day: workspace != null
            ? workspace.lessonsForDay(day, className: className, stream: stream)
            : (sampleTimetable[day] ?? const <SampleLesson>[]),
    };

    doc.addPage(
      _buildSingleClassTimetablePage(
        className: className,
        stream: stream,
        lessonsByDay: lessonsByDay,
        stamp: stamp,
      ),
    );
    return doc.save();
  }

  /// 7. Whole-School Master Timetable Booklet (A4 Landscape):
  /// Page 1 = Subject Teacher Allocation Matrix across Form 1–4 Streams A–C;
  /// Pages 2..N = One full-width Landscape Timetable page per Class & Stream!
  static Future<Uint8List> buildWholeSchoolTimetablePdf({
    required SchoolWorkspace workspace,
    List<String> classes = SchoolWorkspace.formLevels,
    List<String> streams = SchoolWorkspace.streamNames,
  }) async {
    final doc = pw.Document();
    final stamp = _docStamp();
    const days = SchoolWorkspace.weekDays;
    const padH = 28.0;
    final gridLine = PdfColor.fromHex('#CBD7EA');

    // Compute weekly periods per teacher across the entire school
    final teacherLoads = <String, ({String subject, int periods, Set<String> classes})>{};
    for (final form in classes) {
      for (final st in streams) {
        for (final day in days) {
          for (final lesson in workspace.lessonsForDay(day, className: form, stream: st)) {
            final key = '${lesson.teacher}|${lesson.subject}';
            final existing = teacherLoads[key];
            if (existing == null) {
              teacherLoads[key] = (
                subject: lesson.subject,
                periods: 1,
                classes: <String>{'$form $st'},
              );
            } else {
              existing.classes.add('$form $st');
              teacherLoads[key] = (
                subject: existing.subject,
                periods: existing.periods + 1,
                classes: existing.classes,
              );
            }
          }
        }
      }
    }
    final sortedLoads = teacherLoads.entries.toList()
      ..sort((a, b) => b.value.periods.compareTo(a.value.periods));

    // Page 1: Whole-School Master Overview & Subject Teacher Allocation Matrix
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: pw.EdgeInsets.zero,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _landscapeLetterhead(
              title: 'WHOLE-SCHOOL MASTER TIMETABLE',
              reference: 'TT-MASTER-${classes.length}x${streams.length}',
              subtitle: '${classes.first} - ${classes.last} (Streams ${streams.join(', ')}) | ${SchoolProfile.termLabel}',
            ),
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(padH, 12, padH, 8),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Row(
                      children: [
                        _kpiCard(
                          label: 'Classes & Streams',
                          value: '${classes.length * streams.length} Streams',
                          accent: _primary,
                          caption: '${classes.join(', ')} (${streams.join('/')})',
                        ),
                        pw.SizedBox(width: 10),
                        _kpiCard(
                          label: 'Active Subject Teachers',
                          value: '${workspace.subjectTeachers.length}',
                          accent: _success,
                          caption: 'Assigned across 10 NECTA subjects',
                        ),
                        pw.SizedBox(width: 10),
                        _kpiCard(
                          label: 'School Week',
                          value: 'Mon - Fri',
                          accent: _accent,
                          caption: '08:00 - 14:40 (40 min periods)',
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 12),
                    pw.Text(
                      'SUBJECT TEACHER ALLOCATION MATRIX (ALL STREAMS)',
                      style: pw.TextStyle(
                        color: _navy,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Table(
                      border: pw.TableBorder.all(color: gridLine, width: 0.5),
                      columnWidths: const <int, pw.TableColumnWidth>{
                        0: pw.FlexColumnWidth(2.2),
                        1: pw.FlexColumnWidth(1.5),
                        2: pw.FlexColumnWidth(1.0),
                        3: pw.FlexColumnWidth(3.5),
                      },
                      children: [
                        pw.TableRow(
                          decoration: pw.BoxDecoration(color: _navy),
                          children: [
                            for (final h in const ['Subject Teacher', 'Subject', 'Periods / Wk', 'Assigned Classes & Streams'])
                              pw.Padding(
                                padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
                                child: pw.Text(
                                  h.toUpperCase(),
                                  style: pw.TextStyle(
                                    color: PdfColors.white,
                                    fontSize: 7.5,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        for (var r = 0; r < sortedLoads.take(12).length; r++)
                          () {
                            final e = sortedLoads[r];
                            final teacherName = e.key.split('|').first;
                            final classList = (e.value.classes.toList()..sort()).join(', ');
                            return pw.TableRow(
                              decoration: pw.BoxDecoration(
                                color: r.isOdd ? _soft : PdfColors.white,
                              ),
                              children: [
                                pw.Padding(
                                  padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
                                  child: pw.Text(
                                    _ascii(teacherName),
                                    style: pw.TextStyle(color: _navy, fontSize: 7.8, fontWeight: pw.FontWeight.bold),
                                  ),
                                ),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
                                  child: pw.Text(
                                    _ascii(e.value.subject),
                                    style: pw.TextStyle(color: _ink, fontSize: 7.8),
                                  ),
                                ),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
                                  child: pw.Text(
                                    '${e.value.periods} periods',
                                    style: pw.TextStyle(color: _primary, fontSize: 7.8, fontWeight: pw.FontWeight.bold),
                                  ),
                                ),
                                pw.Padding(
                                  padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
                                  child: pw.Text(
                                    _ascii(classList),
                                    style: pw.TextStyle(color: _muted, fontSize: 7.2),
                                  ),
                                ),
                              ],
                            );
                          }(),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            _landscapeFooter(ctx, stamp),
          ],
        ),
      ),
    );

    // Pages 2..N: One full-bleed A4 Landscape timetable page per Form + Stream
    for (final form in classes) {
      for (final st in streams) {
        final lessonsByDay = <String, List<SampleLesson>>{
          for (final day in days)
            day: workspace.lessonsForDay(day, className: form, stream: st),
        };
        doc.addPage(
          _buildSingleClassTimetablePage(
            className: form,
            stream: st,
            lessonsByDay: lessonsByDay,
            stamp: stamp,
          ),
        );
      }
    }

    return doc.save();
  }

  /// Official 4-Department End-of-Term / Form 4 Student Clearance Certificate PDF.
  static Future<Uint8List> buildClearanceCertificatePdf({
    required Learner learner,
    required StudentClearanceStatus clearance,
  }) async {
    final doc = pw.Document();
    final ref = _docStamp();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _fullBleedLetterhead(
              title: 'STUDENT CLEARANCE FORM',
              reference: ref,
              subtitle: 'End-of-Term / Graduation Departmental Clearance',
            ),
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(_pageMarginH, 20, _pageMarginH, 20),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _ascii('${learner.name}  |  ${learner.id}  |  ${learner.className} Stream ${learner.stream} (${learner.type})'),
                      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _navy),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      _ascii('Overall Clearance Status: ${clearance.allCleared ? 'CLEARED FOR RELEASE / GRADUATION' : 'PENDING DEPARTMENTAL OBLIGATIONS'}'),
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: clearance.allCleared ? _success : _danger,
                      ),
                    ),
                    pw.SizedBox(height: 16),
                    pw.TableHelper.fromTextArray(
                      headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                      headerDecoration: pw.BoxDecoration(color: _navy),
                      cellStyle: const pw.TextStyle(fontSize: 8.5),
                      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      headers: const ['Department', 'Status', 'Verification Notes', 'Sign / Stamp'],
                      data: [
                        [
                          '1. Bursar & Accounts',
                          clearance.feesCleared ? 'CLEARED' : 'PENDING',
                          _ascii(clearance.feesCleared ? 'Zero balance (TZS 0)' : 'Balance: ${formatTzs(clearance.feeBalance)}'),
                          '______________',
                        ],
                        [
                          '2. School Library (TIE)',
                          clearance.libraryCleared ? 'CLEARED' : 'PENDING',
                          _ascii(clearance.libraryCleared
                              ? 'All textbooks returned'
                              : '${clearance.unreturnedBookCount} unreturned book(s), fines ${formatTzs(clearance.bookFineTzs)}'),
                          '______________',
                        ],
                        [
                          '3. Gate & Hostel Desk',
                          clearance.gateCleared ? 'CLEARED' : 'OUT AT GATE',
                          clearance.gateCleared ? 'No open gate pass' : 'Active gate pass still open',
                          '______________',
                        ],
                        [
                          '4. Discipline & Conduct',
                          clearance.conductCleared ? 'CLEARED' : 'REVIEW',
                          _ascii('Conduct score: ${clearance.conductPoints}/100'),
                          '______________',
                        ],
                      ],
                    ),
                    pw.Spacer(),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text('____________________________', style: const pw.TextStyle(fontSize: 9)),
                            pw.Text('Class Teacher / Academic Master', style: pw.TextStyle(fontSize: 8, color: _muted)),
                          ],
                        ),
                        pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text('____________________________', style: const pw.TextStyle(fontSize: 9)),
                            pw.Text('Head Master Signature & Stamp', style: pw.TextStyle(fontSize: 8, color: _muted)),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            pw.Container(
              height: 30,
              color: _soft,
              padding: const pw.EdgeInsets.symmetric(horizontal: _pageMarginH),
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(
                _ascii('${activeIdentity.shortName} · Official Clearance Record · Issued ${_shortDate()} · Powered by Shule Altra'),
                style: pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  /// Official School Food Store, Gas/Mkaa Rations & Suppliers Ledger PDF.
  static Future<Uint8List> buildFoodKitchenReportPdf({
    required SchoolWorkspace workspace,
  }) async {
    final doc = pw.Document();
    final ref = _docStamp();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _fullBleedLetterhead(
              title: 'FOOD & KITCHEN STORE REPORT',
              reference: ref,
              subtitle: 'Dry Store Stock, Fuel (Gas/Mkaa), Rations & Suppliers',
            ),
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(_pageMarginH, 16, _pageMarginH, 16),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _ascii('Diners: ${workspace.learners.length} (${workspace.boarderCount} boarders)  |  Total Supplier Spend: ${formatTzs(workspace.totalFoodSpendTzs)}  |  Pending Invoices: ${formatTzs(workspace.pendingFoodInvoicesTzs)}'),
                      style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _navy),
                    ),
                    pw.SizedBox(height: 12),
                    pw.TableHelper.fromTextArray(
                      headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
                      headerDecoration: pw.BoxDecoration(color: _navy),
                      cellStyle: const pw.TextStyle(fontSize: 8),
                      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                      headers: const ['Staple / Fuel', 'Category', 'On Hand', 'Est. Days Left', 'Status'],
                      data: [
                        for (final s in workspace.foodStock)
                          [
                            _ascii(s.name),
                            s.category,
                            '${s.quantity.toStringAsFixed(0)} ${s.unit}',
                            '~${workspace.daysRemainingFor(s)} days',
                            s.isLowStock ? 'LOW STOCK' : 'Healthy',
                          ],
                      ],
                    ),
                    pw.SizedBox(height: 14),
                    pw.Text(
                      'Recent Supplier Deliveries',
                      style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _navy),
                    ),
                    pw.SizedBox(height: 6),
                    pw.TableHelper.fromTextArray(
                      headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
                      headerDecoration: pw.BoxDecoration(color: _primary),
                      cellStyle: const pw.TextStyle(fontSize: 8),
                      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                      headers: const ['Supplier', 'Item & Qty', 'Cost (TZS)', 'Status'],
                      data: [
                        for (final d in workspace.foodDeliveries.take(6))
                          [
                            _ascii(d.supplierName),
                            _ascii('${d.quantity.toStringAsFixed(0)} ${d.unit} ${d.itemName}'),
                            _ascii(formatTzs(d.totalCostTzs)),
                            d.status,
                          ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            pw.Container(
              height: 30,
              color: _soft,
              padding: const pw.EdgeInsets.symmetric(horizontal: _pageMarginH),
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(
                _ascii('${activeIdentity.shortName} · Food & Kitchen Audit · ${_shortDate()} · Powered by Shule Altra'),
                style: pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  /// Opens the native Android print preview / Save-as-PDF sheet.
  static Future<bool> printDocument({
    required String name,
    required Future<Uint8List> Function() build,
  }) async {
    try {
      await Printing.layoutPdf(name: name, onLayout: (_) => build());
      return true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the native Android Share / Download sheet directly (WhatsApp,
  /// Telegram, Gmail, Drive, or Save to Phone Files) with the generated PDF!
  static Future<bool> shareDocument({
    required String name,
    required Future<Uint8List> Function() build,
  }) async {
    try {
      final bytes = await build();
      await Printing.sharePdf(bytes: bytes, filename: name);
      return true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

@pragma('vm:entry-point')
Future<void> shuleFcmBackgroundHandler(RemoteMessage message) async {
  // Handled natively by Android notification tray when notification payload is
  // present; data-only background messages wake up cleanly here without crashing.
}

/* -------------------------------------------------------------------------- */
/*  Local Notifications                                                       */
/* -------------------------------------------------------------------------- */

abstract final class ShuleNotificationService {
  static const String channelId = 'shule_altra_alerts';
  static const String channelName = 'Shule Altra School Alerts';
  static const String channelDescription =
      'Attendance, fee receipts, and staff broadcasts';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _nextId = 1000;

  static Future<void> initialize() async {
    if (_ready || !_isMobilePlatform) return;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings();
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: darwin),
      );
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      _ready = true;
    } on MissingPluginException {
      _ready = false;
    } catch (_) {
      _ready = false;
    }
  }

  static Future<bool> sendAlert({
    required String title,
    required String body,
  }) async {
    if (!_isMobilePlatform) return false;
    try {
      await initialize();
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );
      await _plugin.show(
        _nextId++,
        title,
        body,
        details,
      );
      return true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

/* -------------------------------------------------------------------------- */
/*  Device Permissions & Gallery / Camera Media Picker                        */
/* -------------------------------------------------------------------------- */

@immutable
class DevicePermissionSnapshot {
  const DevicePermissionSnapshot({
    required this.notifications,
    required this.camera,
    required this.photos,
  });

  static const initial = DevicePermissionSnapshot(
    notifications: 'Ready on Android',
    camera: 'Ready on Android',
    photos: 'Ready on Android',
  );

  final String notifications;
  final String camera;
  final String photos;
}

abstract final class ShuleMediaService {
  static final ImagePicker _picker = ImagePicker();

  static String _label(PermissionStatus status) {
    if (status.isGranted || status.isLimited) return 'Allowed';
    if (status.isPermanentlyDenied) return 'Open Settings';
    return 'Not enabled';
  }

  static Future<DevicePermissionSnapshot> readStatus() => readPermissions();

  static Future<DevicePermissionSnapshot> readPermissions() async {
    if (!_isMobilePlatform) {
      return const DevicePermissionSnapshot(
        notifications: 'Ready on Android',
        camera: 'Ready on Android',
        photos: 'Ready on Android',
      );
    }
    try {
      final n = await Permission.notification.status;
      final c = await Permission.camera.status;
      final p = await Permission.photos.status;
      return DevicePermissionSnapshot(
        notifications: _label(n),
        camera: _label(c),
        photos: _label(p),
      );
    } on MissingPluginException {
      return const DevicePermissionSnapshot(
        notifications: 'Ready on Android',
        camera: 'Ready on Android',
        photos: 'Ready on Android',
      );
    } catch (_) {
      return const DevicePermissionSnapshot(
        notifications: 'Not enabled',
        camera: 'Not enabled',
        photos: 'Not enabled',
      );
    }
  }

  static Future<String> requestNotifications() async {
    if (!_isMobilePlatform) return 'Ready on Android';
    try {
      return _label(await Permission.notification.request());
    } on MissingPluginException {
      return 'Ready on Android';
    } catch (_) {
      return 'Not enabled';
    }
  }

  static Future<String> requestCamera() async {
    if (!_isMobilePlatform) return 'Ready on Android';
    try {
      return _label(await Permission.camera.request());
    } on MissingPluginException {
      return 'Ready on Android';
    } catch (_) {
      return 'Not enabled';
    }
  }

  static Future<String> requestPhotos() async {
    if (!_isMobilePlatform) return 'Ready on Android';
    try {
      var status = await Permission.photos.request();
      if (!status.isGranted && !status.isLimited) {
        status = await Permission.storage.request();
      }
      return _label(status);
    } on MissingPluginException {
      return 'Ready on Android';
    } catch (_) {
      return 'Not enabled';
    }
  }

  static Future<void> openSystemSettings() async {
    if (!_isMobilePlatform) return;
    try {
      await openAppSettings();
    } catch (_) {}
  }

  static Future<Uint8List?> pickPhoto({required bool fromCamera}) async {
    if (!_isMobilePlatform) return null;
    try {
      final file = await _picker.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 85,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}

/* -------------------------------------------------------------------------- */
/*  Firebase Cloud Messaging (FCM) Device Token & Foreground Alert Bridge     */
/* -------------------------------------------------------------------------- */

abstract final class ShulePushService {
  static StreamSubscription<RemoteMessage>? _messageSub;
  static StreamSubscription<RemoteMessage>? _openedSub;
  static StreamSubscription<String>? _tokenSub;
  static String? _registeredToken;
  static String? _registeredUid;
  static final List<String> _subscribedTopics = <String>[];
  static bool _backgroundRegistered = false;

  static Future<void> register({
    required SchoolRepository repository,
    required String uid,
    String schoolId = 'school-001',
    String role = '',
  }) async {
    if (!_isMobilePlatform || uid.isEmpty) return;
    try {
      await ShuleNotificationService.initialize();
      if (!_backgroundRegistered) {
        FirebaseMessaging.onBackgroundMessage(shuleFcmBackgroundHandler);
        _backgroundRegistered = true;
      }

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _registeredToken = token;
        _registeredUid = uid;
        await repository.registerFcmToken(
          uid: uid,
          token: token,
          platform: defaultTargetPlatform.name,
        );
      }

      final safeSchool = schoolId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final topics = <String>['school_${safeSchool}_all'];
      final cleanRole = role.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '');
      if (cleanRole.isNotEmpty) {
        topics.add('school_${safeSchool}_$cleanRole');
      }
      for (final topic in topics) {
        if (!_subscribedTopics.contains(topic)) {
          await messaging.subscribeToTopic(topic);
          _subscribedTopics.add(topic);
        }
      }

      await _tokenSub?.cancel();
      _tokenSub = messaging.onTokenRefresh.listen((newToken) {
        if (newToken.isEmpty) return;
        _registeredToken = newToken;
        _registeredUid = uid;
        unawaited(
          repository
              .registerFcmToken(
                uid: uid,
                token: newToken,
                platform: defaultTargetPlatform.name,
              )
              .catchError((_) {}),
        );
      });

      await _messageSub?.cancel();
      _messageSub = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title ??
            (message.data['title'] is String ? message.data['title'] as String : 'Shule Altra');
        final body = message.notification?.body ??
            (message.data['body'] is String ? message.data['body'] as String : '');
        if (body.isNotEmpty) {
          unawaited(ShuleNotificationService.sendAlert(title: title, body: body));
        }
      });

      await _openedSub?.cancel();
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((_) {});
      await messaging.getInitialMessage();
    } on MissingPluginException {
      // Ignored in tests or platforms without FCM.
    } catch (_) {
      // Never block sign-in if FCM registration fails.
    }
  }

  static Future<void> unregister({SchoolRepository? repository}) async {
    final token = _registeredToken;
    final uid = _registeredUid;
    _registeredToken = null;
    _registeredUid = null;
    await _tokenSub?.cancel();
    _tokenSub = null;
    await _messageSub?.cancel();
    _messageSub = null;
    await _openedSub?.cancel();
    _openedSub = null;
    if (_isMobilePlatform && _subscribedTopics.isNotEmpty) {
      final topics = List<String>.of(_subscribedTopics);
      _subscribedTopics.clear();
      try {
        final messaging = FirebaseMessaging.instance;
        for (final topic in topics) {
          await messaging.unsubscribeFromTopic(topic);
        }
      } catch (_) {}
    } else {
      _subscribedTopics.clear();
    }
    if (repository != null && uid != null && token != null) {
      try {
        await repository.removeFcmToken(uid: uid, token: token);
      } catch (_) {}
    }
  }
}
