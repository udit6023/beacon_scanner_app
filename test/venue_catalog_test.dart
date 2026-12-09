import 'package:beacon_scanner_app/venue_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('searches display and API names and shows at most four suggestions', () {
    expect(venueSuggestions('', useDev: false).length, 4);
    expect(venueSuggestions('', useDev: true).length, 4);
    expect(
      venueSuggestions('bhopal', useDev: false).single.apiName,
      'AIIMSBhopal',
    );
    expect(
      venueSuggestions(
        'IITCampus',
        useDev: true,
      ).map((venue) => venue.displayName),
      contains('IITDelhi'),
    );
  });

  test('includes venues without an initial venue name', () {
    expect(
      venueSuggestions('BharatMandapam', useDev: false).first.apiName,
      'BharatMandapam',
    );
  });

  test('uses the selected server catalog', () {
    expect(mapsVenueOptions.length, 43);
    expect(devVenueOptions.length, 45);
    expect(venueSuggestions('RedFort', useDev: true).single.apiName, 'RedFort');
    expect(venueSuggestions('RedFort', useDev: false), isEmpty);
    expect(
      venueSuggestions('TajPalace', useDev: false).single.apiName,
      'TajPalace',
    );
    expect(venueSuggestions('TajPalace', useDev: true), isEmpty);
  });
}
