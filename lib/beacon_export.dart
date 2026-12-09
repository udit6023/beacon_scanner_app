import 'dart:typed_data';

import 'package:archive/archive.dart';

class BeaconExportRecord {
  const BeaconExportRecord({
    required this.venue,
    required this.name,
    required this.building,
    required this.floor,
    required this.status,
    required this.batteryPercent,
    required this.latitude,
    required this.longitude,
    required this.detectedAt,
    required this.id,
  });

  final String venue;
  final String name;
  final String building;
  final int? floor;
  final String status;
  final int? batteryPercent;
  final double? latitude;
  final double? longitude;
  final String? detectedAt;
  final String id;
}

String _xml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _column(int index) {
  var number = index + 1;
  var result = '';
  while (number > 0) {
    number--;
    result = String.fromCharCode(65 + number % 26) + result;
    number ~/= 26;
  }
  return result;
}

Uint8List buildBeaconWorkbook(Iterable<BeaconExportRecord> records) {
  final sheet = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>',
  );
  void addRow(int rowNumber, List<Object?> values) {
    sheet.write('<row r="$rowNumber">');
    for (var i = 0; i < values.length; i++) {
      final reference = '${_column(i)}$rowNumber';
      final value = values[i];
      if (value is num) {
        sheet.write('<c r="$reference"><v>$value</v></c>');
      } else {
        sheet.write(
          '<c r="$reference" t="inlineStr"><is><t>${_xml(value?.toString() ?? '')}</t></is></c>',
        );
      }
    }
    sheet.write('</row>');
  }

  addRow(1, [
    'Venue',
    'Beacon name',
    'Building',
    'Floor',
    'Status',
    'Battery (%)',
    'Latitude',
    'Longitude',
    'Detected at (UTC)',
    'ID',
  ]);
  var rowNumber = 2;
  for (final record in records) {
    addRow(rowNumber++, [
      record.venue,
      record.name,
      record.building,
      record.floor,
      record.status,
      record.batteryPercent,
      record.latitude,
      record.longitude,
      record.detectedAt,
      record.id,
    ]);
  }
  sheet.write('</sheetData></worksheet>');

  final archive = Archive()
    ..addFile(
      ArchiveFile.string(
        '[Content_Types].xml',
        '<?xml version="1.0" encoding="UTF-8"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            '</Types>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        '_rels/.rels',
        '<?xml version="1.0" encoding="UTF-8"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            '</Relationships>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        'xl/workbook.xml',
        '<?xml version="1.0" encoding="UTF-8"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="Beacons" sheetId="1" r:id="rId1"/></sheets></workbook>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        'xl/_rels/workbook.xml.rels',
        '<?xml version="1.0" encoding="UTF-8"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            '</Relationships>',
      ),
    )
    ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet.toString()));
  return ZipEncoder().encodeBytes(archive);
}
