import 'package:timezone/data/latest_all.dart' as database;
import 'package:timezone/timezone.dart' as tz;

/// Initializes the timezone database and sets the local [tz.Location].
///
/// Android may return historical IANA identifiers (such as `Asia/Kuala_Lumpur`),
/// so the full `latest_all` database is loaded. Unknown vendor names fall back
/// to a synthetic fixed-offset location using [deviceOffset].
tz.Location configureDeviceTimeZone(String identifier, Duration deviceOffset) {
  database.initializeTimeZones();

  tz.Location location;
  try {
    location = tz.getLocation(identifier);
  } on tz.LocationNotFoundException {
    // Unknown vendor names use the phone's offset, refreshed on the next launch.
    location = tz.Location('Device local time', [tz.minTime], [0], [
      tz.TimeZone(deviceOffset, isDst: false, abbreviation: 'Local'),
    ]);
  }

  tz.setLocalLocation(location);
  return location;
}
