// Venue names from the supplied maps and dev venue responses.
class VenueOption {
  const VenueOption(this.displayName, this.apiName);

  final String displayName;
  final String apiName;
}

const mapsVenueOptions = <VenueOption>[
  VenueOption('AIGHospital', 'AIGHospital'),
  VenueOption('AIIMS Bhopal', 'AIIMSBhopal'),
  VenueOption('AIIMSJAMMU', 'AIIMSJAMMU'),
  VenueOption('AmbienceMall', 'AmbienceMall'),
  VenueOption('Apollo-Gurugram', 'Apollo-Gurugram'),
  VenueOption('Apollo-Jubileehills', 'Apollo-Jubileehills'),
  VenueOption('Ashoka University', 'AshokaCampus'),
  VenueOption('Ashoka University', 'AshokaUniversity'),
  VenueOption('BaseHospital', 'BaseHospital'),
  VenueOption('BharatMandapam', 'BharatMandapam'),
  VenueOption('Candor Techspace', 'BrookFieldCandor'),
  VenueOption('Delhi High Court', 'DelhiHighCourt'),
  VenueOption('DelhiMetro', 'DelhiMetro'),
  VenueOption('DelhiUniversity', 'DelhiUniversity'),
  VenueOption('Demo', 'IITDelhiCampus'),
  VenueOption('Demo', 'NationalZoologicalPark'),
  VenueOption('DEPwd', 'DEPwd'),
  VenueOption('DLF Mall of India', 'DLF Mall of India'),
  VenueOption('DLFEmporio', 'DLFEmporio'),
  VenueOption('DlfPromenade', 'DlfPromenade'),
  VenueOption('DlfProminod', 'DlfProminod'),
  VenueOption('ENABLEINDIA', 'ENABLEINDIA'),
  VenueOption('ESGBuildings', 'ESGBuildings'),
  VenueOption('IITDelhi', 'IITCampus'),
  VenueOption('IITDelhi', 'ResearchPark'),
  VenueOption('IITMRP', 'IITMRP'),
  VenueOption('KamlaNehruCollege', 'KamlaNehruCollege'),
  VenueOption('KEM Campus', 'KEMHospital'),
  VenueOption('KEM Hospital', 'KEMHospital'),
  VenueOption('KhalifaUniversity', 'KhalifaUniversity'),
  VenueOption('Mapmyindia', 'Mapmyindia'),
  VenueOption('NationalMuseum', 'NationalMuseum'),
  VenueOption('NationalZoologicalPark', 'NationalZoologicalPark'),
  VenueOption('NEWRAKOPD', 'NEWRAKOPD'),
  VenueOption('NISH', 'NationalInstituteOfSpeechAndHearing'),
  VenueOption('PacificMall', 'PacificMall'),
  VenueOption('PacificMallJasola', 'PacificMallJasola'),
  VenueOption('PacificMalllDwarka', 'PacificMalllDwarka'),
  VenueOption('PIECC', 'PIECCCampus'),
  VenueOption('Purple Fest Venue', 'PurpleVenue'),
  VenueOption('RGCI', 'RGCI'),
  VenueOption('TajPalace', 'TajPalace'),
  VenueOption('WolfLawLibrary', 'WolfLawLibrary'),
];

const devVenueOptions = <VenueOption>[
  VenueOption('AIGHospital', 'AIGHospital'),
  VenueOption('AIIMS Bhopal', 'AIIMSBhopal'),
  VenueOption('AIIMSJAMMU', 'AIIMSJAMMU'),
  VenueOption('Apollo', 'Apollo'),
  VenueOption('Apollo-Gurugram', 'Apollo-Gurugram'),
  VenueOption('Apollo-Jubileehills', 'Apollo-Jubileehills'),
  VenueOption('Ashoka University', 'AshokaCampus'),
  VenueOption('Ashoka University', 'AshokaUniversity'),
  VenueOption('BaseHospital', 'BaseHospital'),
  VenueOption('BharatMandapam', 'BharatMandapam'),
  VenueOption('BharatMandapam copy', 'BharatMandapam'),
  VenueOption('BrookFieldCandor', 'BrookFieldCandor'),
  VenueOption('BrookFieldCandor2', 'BrookFieldCandor2'),
  VenueOption('Delhi High Court', 'DelhiHighCourt'),
  VenueOption('DelhiMetro', 'DelhiMetro'),
  VenueOption('DelhiUniversity', 'DelhiUniversity'),
  VenueOption('Demo', 'IITCampus'),
  VenueOption('Demo', 'SalarjungMuseum'),
  VenueOption('DEPwd', 'DEPwd'),
  VenueOption('DLF Mall of India', 'DLF Mall of India'),
  VenueOption('DLF Mall of India copy', 'DLF Mall of India copy'),
  VenueOption('ENABLEINDIA', 'ENABLEINDIA'),
  VenueOption('ESGBuildings', 'ESGBuildings'),
  VenueOption('IITDelhi', 'IITCampus'),
  VenueOption('IITDelhi', 'IITDelhi'),
  VenueOption('IITDelhi', 'ResearchPark'),
  VenueOption('IITMRP', 'IITMRP'),
  VenueOption('Iwayplus', 'Iwayplus'),
  VenueOption('KamlaNehruCollege', 'KamlaNehruCollege'),
  VenueOption('KamlaNehruCollege 2', 'KamlaNehruCollege'),
  VenueOption('KEMHospital', 'KEMHospital'),
  VenueOption('KhalifaUniversity', 'KhalifaUniversity'),
  VenueOption('Mapmyindia', 'Mapmyindia'),
  VenueOption(
    'NationalInstituteOfSpeechAndHearing',
    'NationalInstituteOfSpeechAndHearing',
  ),
  VenueOption('NationalZoologicalPark', 'NationalZoologicalPark'),
  VenueOption('NEWRAKOPD', 'NEWRAKOPD'),
  VenueOption('PIECC', 'PIECCCampus'),
  VenueOption('PlakshaUniversity', 'PlakshaUniversity'),
  VenueOption('Purple Fest Venue', 'PurpleVenue'),
  VenueOption('RedFort', 'RedFort'),
  VenueOption('RGCI', 'RGCI'),
  VenueOption('RGCI (dev)', 'RGCI'),
  VenueOption('SalarjungMuseum', 'SalarjungMuseum'),
  VenueOption('Transition', 'Transition'),
  VenueOption('Yashobhoomi', 'Yashobhoomi'),
];

List<VenueOption> venueSuggestions(String query, {required bool useDev}) {
  final search = query.trim().toLowerCase();
  final options = useDev ? devVenueOptions : mapsVenueOptions;
  final matches = options.where(
    (option) =>
        search.isEmpty ||
        option.displayName.toLowerCase().contains(search) ||
        option.apiName.toLowerCase().contains(search),
  );
  return matches.take(4).toList();
}
