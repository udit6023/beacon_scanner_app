import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:beacon_scanner_app/beacon_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exports every record to an Excel workbook with safe text', () {
    final bytes = buildBeaconWorkbook([
      const BeaconExportRecord(
        venue: 'Test venue',
        name: 'IW & <North>',
        building: 'Block A',
        floor: 0,
        status: 'Found',
        batteryPercent: 82,
        latitude: 32.5,
        longitude: 74.8,
        detectedAt: '2026-12-09T10:00:00Z',
        id: 'beacon-1',
      ),
      const BeaconExportRecord(
        venue: 'Test venue',
        name: '=SUM(1,2)',
        building: '',
        floor: null,
        status: 'Found (unmarked)',
        batteryPercent: null,
        latitude: null,
        longitude: null,
        detectedAt: null,
        id: 'unmarked:beacon-2',
      ),
    ]);
    final archive = ZipDecoder().decodeBytes(bytes);
    expect(
      archive.files.map((file) => file.name),
      containsAll([
        '[Content_Types].xml',
        'xl/workbook.xml',
        'xl/worksheets/sheet1.xml',
      ]),
    );
    final sheet = utf8.decode(
      archive.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
    );
    expect(RegExp(r'<row r=').allMatches(sheet), hasLength(3));
    expect(sheet, contains('IW &amp; &lt;North&gt;'));
    expect(sheet, contains('<c r="F2"><v>82</v></c>'));
    expect(sheet, contains('<c r="B3" t="inlineStr"><is><t>=SUM(1,2)</t>'));
    expect(sheet, contains('unmarked:beacon-2'));
  });
}
