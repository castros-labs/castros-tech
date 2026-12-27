import 'dart:typed_data';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart' show PtFormat;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart';

typedef PdfAssets = ({ByteData regular, ByteData semiBold, String logo});

/// What is written the same way as on the screens.
typedef PdfTexts = ({String category, String? clientPhone, String? phone, String issuedOn});

const _black = PdfColor.fromInt(0xFF050505);
const _grey = PdfColor.fromInt(0xFF595959);
const _line = PdfColor.fromInt(0xFFD0D0D0);

const _label = TextStyle(color: _grey, fontSize: 8.5);

/// The two PDFs for the client (docs/04-domain/documents-pdf.md), in black on white like the card.
Future<Uint8List> drawWoDocument(WoDocument document, PdfAssets assets, PdfTexts texts) {
  final WoDocument(:number, :issuer, :intake, :service, :costs, :repairWarranty, :footerNotice) = document;
  final title = service == null ? 'Comprovativo de Receção' : 'Resumo de Reparação';
  final contact = [?texts.phone, ?issuer.website].join(' · ');
  final pdf = Document(
    title: '$title $number',
    author: issuer.brandName,
    theme: ThemeData.withFont(
      base: Font.ttf(assets.regular),
      bold: Font.ttf(assets.semiBold),
    ).copyWith(defaultTextStyle: const TextStyle(fontSize: 10, color: _black, lineSpacing: 2)),
  );
  pdf.addPage(
    MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const EdgeInsets.fromLTRB(48, 44, 48, 36),
      maxPages: 100,
      header: (context) => context.pageNumber == 1
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Its colour comes from a style sheet, which this library does not read.
                    SvgImage(svg: assets.logo.replaceAll('class="cls-1"', 'fill="#050505"'), height: 62),
                    if (contact.isNotEmpty) ...[SizedBox(height: 12), Text(contact, style: _label)],
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(height: 10),
                    Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text(number, style: const TextStyle(fontSize: 12)),
                    SizedBox(height: 2),
                    Text(texts.issuedOn, style: _label),
                  ],
                ),
              ],
            )
          : Container(
              alignment: Alignment.centerRight,
              margin: const EdgeInsets.only(bottom: 16),
              child: Text('$title · $number', style: _label),
            ),
      footer: (context) => Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.only(top: 8),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: _line, width: 0.5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(footerNotice, style: _label),
            Text('${context.pageNumber} / ${context.pagesCount}', style: _label),
          ],
        ),
      ),
      build: (context) => [
        SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _box('Cliente', [_clean(document.client.name), ?texts.clientPhone])),
            SizedBox(width: 24),
            Expanded(
              child: _box('Equipamento', [
                _clean([?document.device.brand, ?document.device.model].join(' ')),
                texts.category,
                if (document.device.serialOrImei case final serial?) 'N.º de série / IMEI: ${_clean(serial)}',
              ]),
            ),
          ],
        ),
        if (intake != null) ..._intake(intake),
        if (service != null) ..._service(service),
        if (costs != null) ..._costs(costs),
        if (repairWarranty case WoDocumentRepairWarranty(:final days, :final until)) ...[
          Inseparable(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_title('Garantia da reparação'), Text('$days dias, até ${PtFormat.date(until)}.')],
            ),
          ),
        ],
      ],
    ),
  );
  return pdf.save();
}

List<Widget> _intake(WoDocumentIntake intake) => [
  _title('Receção'),
  _field('Recebido a', PtFormat.date(intake.receivedOn)),
  ..._text('Problema', intake.reportedProblem),
  ..._text('Danos visíveis', intake.visibleDamage ?? 'Nenhum registado.'),
  _field('Código de desbloqueio fornecido', (intake.unlockCodeProvided ?? false) ? 'Sim' : 'Não'),
  if (intake.conditions case final conditions? when conditions.isNotEmpty) ...[
    _title('Condições'),
    for (final (index, condition) in conditions.indexed)
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 18, child: Text('${index + 1}.', style: const TextStyle(fontSize: 9))),
            Expanded(child: Text(_clean(condition), style: const TextStyle(fontSize: 9))),
          ],
        ),
      ),
  ],
];

List<Widget> _service(WoDocumentService service) => [
  _title('Reparação'),
  if (service.diagnosis case final diagnosis?) ..._text('Diagnóstico', diagnosis),
  ..._text('Trabalho realizado', service.resolution),
  if (service.deliveredOn case final on?) _field('Entregue a', PtFormat.date(on)),
];

List<Widget> _costs(WoDocumentCosts costs) {
  final WoDocumentCosts(:parts, :shippingCents, :laborCents, :subtotalCents, :totalCents, :paidCents, :dueCents) =
      costs;
  Widget cell(String text, {bool isNumber = false, TextStyle? style}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Text(text, style: style, textAlign: isNumber ? TextAlign.right : null),
  );
  return [
    _title('Valores'),
    if (parts.isNotEmpty)
      Table(
        columnWidths: const {
          0: FlexColumnWidth(),
          1: FixedColumnWidth(36),
          2: FixedColumnWidth(76),
          3: FixedColumnWidth(76),
        },
        border: const TableBorder(horizontalInside: BorderSide(color: _line, width: 0.5)),
        children: [
          TableRow(
            repeat: true,
            children: [
              cell('Peça', style: _label),
              cell('Qtd.', isNumber: true, style: _label),
              cell('Preço', isNumber: true, style: _label),
              cell('Total', isNumber: true, style: _label),
            ],
          ),
          for (final part in parts)
            TableRow(
              children: [
                cell(_clean(part.description)),
                cell('${part.quantity}', isNumber: true),
                cell((part.isGift ?? false) ? 'Oferta' : PtFormat.money(part.unitPriceCents), isNumber: true),
                cell(PtFormat.money(part.totalCents), isNumber: true),
              ],
            ),
        ],
      ),
    SizedBox(height: 8),
    // Together: part of the sum never goes to another page alone.
    Inseparable(
      child: Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: 230,
          child: Column(
            children: [
              if (shippingCents.isPositive) _amount('Portes', shippingCents),
              if (subtotalCents.isPositive) _amount('Subtotal', subtotalCents),
              if (laborCents.isPositive) _amount('Mão de obra', laborCents),
              if (laborCents.isNegative) _amount('Desconto', laborCents),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _black)),
                ),
                padding: const EdgeInsets.only(top: 4),
                child: _amount('Total', totalCents, isStrong: true),
              ),
              if (paidCents != null) _amount('Pago', paidCents),
              if (dueCents != null) _amount('Em falta', dueCents),
            ],
          ),
        ),
      ),
    ),
  ];
}

Widget _amount(String label, Money amount, {bool isStrong = false}) {
  final style = isStrong ? TextStyle(fontSize: 13, fontWeight: FontWeight.bold) : null;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(PtFormat.money(amount), style: style),
      ],
    ),
  );
}

Widget _box(String title, List<String> lines) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(title, style: _label),
    SizedBox(height: 3),
    for (final (index, line) in lines.indexed)
      Text(line, style: index == 0 ? TextStyle(fontSize: 11, fontWeight: FontWeight.bold) : null),
  ],
);

Widget _title(String text) => Container(
  margin: const EdgeInsets.only(top: 20, bottom: 8),
  padding: const EdgeInsets.only(bottom: 4),
  decoration: const BoxDecoration(
    border: Border(bottom: BorderSide(color: _black)),
  ),
  width: double.infinity,
  child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
);

Widget _field(String label, String value) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: RichText(
    text: TextSpan(
      children: [
        TextSpan(text: '$label:  ', style: _label),
        TextSpan(text: value),
      ],
    ),
  ),
);

/// Written by the owner, with any length: it can go on to the next page.
List<Widget> _text(String label, String text) => [
  Text(label, style: _label),
  Padding(
    padding: const EdgeInsets.only(top: 2, bottom: 8),
    child: Text(_clean(text), overflow: TextOverflow.span),
  ),
];

/// Emoji are not in the typeface: they would be drawn as empty boxes. Neither do pages of empty lines
/// tell the client anything.
String _clean(String text) => String.fromCharCodes(
  text.runes.where((rune) => rune < 0x10000 && rune != 0x200D && !(rune >= 0xFE00 && rune <= 0xFE0F)),
).replaceAll(RegExp(' {2,}'), ' ').replaceAll(RegExp(r'\s*\n\s*\n\s*'), '\n\n').trim();
