/// Venue names for sports1. Most events are in Mumbai, so a hall name on
/// its own is saved as that hall in Mumbai, India.
const int venueNameMaxLength = 160;

const mumbaiCenterLat = 19.076;
const mumbaiCenterLng = 72.8777;

const _mumbaiMarkers = [
  'mumbai',
  'bombay',
  'navi mumbai',
  'thane',
  'mira road',
  'mira-bhayandar',
  'bhayandar',
  'vasai',
  'virar',
  'kalyan',
  'dombivli',
  'dombivali',
  'panvel',
  'kharghar',
  'vashi',
  'nerul',
  'belapur',
  'airoli',
  'kopar khairane',
  'andheri',
  'bandra',
  'khar',
  'santacruz',
  'santa cruz',
  'vile parle',
  'juhu',
  'powai',
  'vikhroli',
  'bhandup',
  'mulund',
  'ghatkopar',
  'chembur',
  'kurla',
  'sion',
  'dadar',
  'matunga',
  'worli',
  'prabhadevi',
  'lower parel',
  'mahalaxmi',
  'wadala',
  'colaba',
  'churchgate',
  'fort',
  'cst',
  'bkc',
  'bandra kurla',
  'goregaon',
  'malad',
  'kandivali',
  'kandivli',
  'borivali',
  'borivli',
  'dahisar',
  'jogeshwari',
  'oshivara',
  'lokhandwala',
  'versova',
  'marol',
  'saki naka',
  'chandivali',
  'kanjurmarg',
  'kanjur',
  'trombay',
  'govandi',
  'mankhurd',
  'sewri',
  'parel',
  'byculla',
  'mazgaon',
  'girgaon',
  'marine lines',
  'grant road',
  'mahim',
  'dharavi',
];

const _otherIndiaMarkers = [
  'delhi',
  'new delhi',
  'bengaluru',
  'bangalore',
  'chennai',
  'hyderabad',
  'pune',
  'kolkata',
  'ahmedabad',
  'jaipur',
  'surat',
  'lucknow',
  'kanpur',
  'nagpur',
  'indore',
  'bhopal',
  'visakhapatnam',
  'patna',
  'vadodara',
  'ghaziabad',
  'ludhiana',
  'agra',
  'nashik',
  'faridabad',
  'meerut',
  'rajkot',
  'varanasi',
  'srinagar',
  'amritsar',
  'ranchi',
  'coimbatore',
  'kochi',
  'kozhikode',
  'trivandrum',
  'thiruvananthapuram',
  'mysore',
  'mysuru',
  'mangalore',
  'mangaluru',
  'hubli',
  'maharashtra',
  'karnataka',
  'tamil nadu',
  'tamilnadu',
  'gujarat',
  'rajasthan',
  'kerala',
  'goa',
  'telangana',
  'andhra pradesh',
  'uttar pradesh',
  'west bengal',
  'punjab',
  'haryana',
  'madhya pradesh',
  'bihar',
  'odisha',
  'assam',
  'noida',
  'gurgaon',
  'gurugram',
  'india',
];

const _outsideIndia = [
  'london',
  'dubai',
  'singapore',
  'new york',
  'united states',
  'united kingdom',
  'australia',
  'canada',
  'qatar',
  'doha',
  'abu dhabi',
];

bool _has(String text, List<String> markers) {
  for (final marker in markers) {
    final pattern = RegExp('\\b${RegExp.escape(marker)}\\b');
    if (pattern.hasMatch(text)) return true;
  }
  return false;
}

/// True when the text already names a place in India.
bool isIndiaVenueText(String raw) {
  final text = raw.trim().toLowerCase();
  if (text.isEmpty) return false;
  return _has(text, _mumbaiMarkers) || _has(text, _otherIndiaMarkers);
}

/// True when this looks like a city outside India.
bool isOutsideIndiaVenueText(String raw) {
  final text = raw.trim().toLowerCase();
  if (text.isEmpty || isIndiaVenueText(text)) return false;
  return _has(text, _outsideIndia);
}

/// Mumbai halls should rank first unless the organizer named another city.
bool venueQueryPrefersMumbai(String raw) {
  final text = raw.trim().toLowerCase();
  if (_has(text, _otherIndiaMarkers) && !_has(text, _mumbaiMarkers)) {
    return false;
  }
  return true;
}

/// Search string sent to Maps. A bare hall name is looked up in Mumbai.
String qualifyVenueQuery(String raw) {
  final text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return text;
  if (!venueQueryPrefersMumbai(text)) return text;
  final lower = text.toLowerCase();
  if (_has(lower, ['mumbai', 'bombay', 'navi mumbai'])) return text;
  return '$text, Mumbai';
}

String clipVenueName(String raw) {
  final text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.length <= venueNameMaxLength) return text;
  return '${text.substring(0, venueNameMaxLength - 1).trimRight()}…';
}

/// Hall name alone becomes "Hall, Mumbai, India". A suburb such as Khar or
/// Andheri still gets "Mumbai" added. Another city is left as that city.
String normalizeVenueName(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return text;
  final lower = text.toLowerCase();
  final namesMumbai = _has(lower, ['mumbai', 'bombay']);
  final mumbaiArea = _has(lower, _mumbaiMarkers);
  final otherCity = _has(lower, _otherIndiaMarkers);
  if (!namesMumbai && (mumbaiArea || !otherCity)) {
    text = '$text, Mumbai, India';
  } else if (!lower.contains('india')) {
    text = '$text, India';
  }
  return clipVenueName(text);
}
