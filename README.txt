REDEYE
An airline game for iPhone and iPad, written in Swift. Airlines, hubs, routes, alliances,
codeshares and a livery editor. No fleets yet: every flight is the same standard aircraft.

Everything runs on the device. There are no servers, no accounts and nothing is sent anywhere.
Airlines are saved as files on the phone, and you can have as many as you like.


HOW TO RUN IT
1. Unzip, then open Redeye.xcodeproj in Xcode.
2. Click the blue Redeye icon at the top of the left column, then Signing & Capabilities,
   and choose your Team.
3. Pick an iPhone or iPad at the top (a simulator is fine) and press Run.

Which Xcode:
- Xcode 26 or newer on a device with iOS 26 or newer gives real Liquid Glass: the top bar,
  the tab bar, the map's buttons and cards, the slide-up panels and the pop-ups.
- On iOS 17 to 18 the same panels are a frosted blur instead. Nothing else changes.
- With Xcode 16 the project should still build (the glass code is left out for older
  compilers), and every panel is the frosted kind. This path has not been tried.

The bundle ID is test.redeye.app1, a test ID. Change it before anything goes near the App Store.


WHAT IS NEW IN THIS VERSION
- A livery editor (third pass, 27 Dec). Settings, then "Paint the aircraft"; it is also on
  the new-airline screen. You choose a paint scheme (Plain, Cheatline, Belly, Sweep, Ribbons,
  Nose, Wave), colours for the body, the scheme, a second colour, the tail and the engines,
  the words along the side (your own or the airline's name; Poster, Italic or Plain lettering;
  Small, Large or Billboard; front, middle or rear), what goes on the tail (your badge or
  uploaded logo, your code in big letters, stripes, or nothing) and a name by the nose.
  The aircraft stays in view at the top while you choose.
  Your livery shows on the flight card when you tap a flight, on your airline's page and in
  Settings. Every other airline gets a livery worked out from its badge. The livery travels
  in the airline code you share (an uploaded logo still does not).
  The aircraft is the game's own drawing of a twin-engined airliner seen from the side. It is
  not a real type, and no real airline's livery is in the game.
- A new look: dark, map first, Liquid Glass for everything that floats.
- New lettering (second pass, 27 Dec): Anton, a tall poster face, for headings, big figures,
  airport codes, flight numbers and the main buttons; Bodoni Moda italic for the quiet notes
  beside headings and for what passengers say; Schibsted Grotesk for everything else. The
  name on the first screen is written RED in Anton and "eye" in the italic.
- A new name, Redeye, and a new icon.
- Modes. Casual has two kinds: Casual (every route is yours, flights on time, plenty of
  money) and Realism (the world's other airlines, delays, seasons and winds, but no named
  rivals). Competitive adds six rival airlines and a league. Every rule can still be
  switched one by one when you start, and most of them later in Settings.
- The map four ways: Globe or Flat map, Satellite or Plain. The button with the map on it,
  bottom left of the map, opens the choices. The satellite view shows city lights at night.
- Your own logo: choose a photo or a file and it becomes the badge, cut to the shape you
  pick. You can also put your own text on the badge, up to five characters.
- Codeshares and alliances with the computer-run airlines (Competitive games). A codeshare
  lets passengers change between you and the partner wherever your routes meet at a hub of
  either airline. Allies do the same a little less strongly and stop going after your
  airports. You can join an alliance, leave it, found your own and invite airlines into it.
  Open an airline from the League to offer a codeshare.


WHAT ELSE IS IN IT
- Make an airline: name, two-letter and three-letter codes, radio callsign, a line about it,
  and a badge (shape, pattern, colours, your logo, your text).
- A map of every airline's routes and every flight in the air, with day and night. Tap a
  flight to follow it. Tap an airport to fly there or open a hub.
- Real time: a five-hour flight takes five hours and the airline keeps flying while the app
  is closed. The button at the top right speeds the clock up: 60x, 600x or 3600x.
- Automation. You never write a timetable: choose how many flights a day and when the first
  one leaves (to the minute) and the game writes the rest. The Planner ranks the best new
  routes from a hub; tick some and it opens them. Autopilot keeps fares and flights tuned
  on any route you leave it on.
- Passengers who change planes at your hub, gates that limit departures, three service
  styles, marketing, a bank loan, summer-only or winter-only routes, delays and bad-weather
  days, jet streams, goals with rewards, a diary, passenger comments, a rating out of five.
- Money shown in ten currencies, airport codes as three or four letters, your own colour
  for your routes on the map.
- Share an airline as a line of text (it starts RE1). A friend can paste it to fly against
  your airline, with the computer running it. An uploaded logo does not travel in the code;
  it stays on the device it was chosen on. Codes from the first version (FC1) still work.
- The whole timetable can be copied for a spreadsheet.


GOOD TO KNOW
- Codeshares and alliances need rival airlines, so they only appear in a Competitive game.
- A partner only brings you passengers on routes that touch one of its hubs or yours, where
  you both fly. Flying to a partner's hub is the quick way to see it work.
- This installs as a new app (the bundle ID changed with the name), so airlines made in the
  first version do not appear by themselves. Copy the airline's code in the old app and
  paste it here to bring its design over. Save files from the first version can still be
  read: "Sandbox" becomes Casual and "Competition" becomes Competitive.
- The satellite view is drawn by the game itself from two pictures of the Earth. While the
  map is moving it is drawn at half sharpness to keep it smooth, then sharpens when still.
  If it feels slow on an older device, switch the Look to Plain.


WHAT WAS CHECKED, AND WHAT WAS NOT
Checked on the machine that wrote it:
- The rules of the game (the Core folder) were built and really run. 81 tests pass, among
  them: liveries (a badge always gives the same starting livery, a painted one survives the
  airline code, old codes still read, bad values from outside are corrected, and the aircraft
  draws soundly in all 252 mixes of scheme, tail, size and place), the three modes and their rules, old saves opening, timetables, gates, loans,
  alliances and codeshares (joining, leaving, founding, inviting, partner passengers
  arriving), saving and loading, a saved game carrying on exactly like one that was never
  saved, three weeks of play giving the same result in one jump or thousands of small steps,
  and 300 random player moves in a row without a crash.
- The map code (the Map folder) was run for real and its pictures looked at: globe and flat
  map, satellite and plain, the night side and city lights, routes, flights, labels, and a
  tap landing on the right airport on the flat map, also across the date line.
- In a sample Competitive game, the airline joined an alliance, signed a codeshare and
  opened a route to the partner's hub; about 33 partner passengers a flight appeared on it.
- The aircraft drawing (the Art folder) was run for real and looked at: all seven schemes,
  the three lettering styles and sizes, each tail choice, a dark body, and the liveries of
  all seven airlines in a new game. The app draws from the same shapes.
- Every Swift file passes the compiler's type check against stand-ins for Apple's kits, and
  a deeper pass, with 0 errors and 0 warnings. Planted mistakes were caught.
NOT checked: the app has never been built by Xcode or run on a phone or simulator. The
stand-ins prove names and types, not how SwiftUI lays things out or behaves. In particular
nothing here could show real Liquid Glass, the photo picker, how fast the satellite view
runs on a phone, or whether every symbol name for the small icons exists. The livery words
are placed by the app's own text measuring, which could only be checked here in a browser's
drawing of the same shapes, so they may sit a little high or low on the first real run. Expect a few
things to fix on the first real run. The picture of the screens that came with this is a
drawing made from the code's own numbers and colours and the game's own map code, not a
screenshot.


THE NAME
"Redeye" was picked for this version. A quick web search for airline games found none with
that name, but that is not a proper check: before it goes on the App Store, search the App
Store for it and have your dad check it as the developer.
To change it: the name on the home screen is the target's General tab, Display Name. The
big word on the first screen is drawn by `Wordmark` in App/Look.swift.


THE LETTERING
All three typefaces are set in one place: `extension Font` near the top of App/Look.swift.
`ui` is everyday text, `head` and `code` are the poster face, `accent` is the italic. Change a
font name there and add its file to Fonts/ and to Info.plist to try another.
One thing found while drawing the screens: Schibsted Grotesk's equal-width digits setting
also widens every full stop, comma and colon, so it is left switched off.


WHERE THINGS ARE
Core/     the rules: geometry and calendar, the world's airports, the market, the simulation
Map/      land shapes, the globe and flat map as plain points, the satellite picture
Art/      the aircraft and its paint schemes as plain shapes
App/      the app itself, saving, the clock, the look, the badge, the map on screen
Screens/  one file per screen
Data/     4,074 airports, the world's coastlines at two levels of detail, two Earth pictures
Fonts/    Anton, Bodoni Moda (two italics) and Schibsted Grotesk, with their licences


CREDITS AND LICENCES
Airports: OurAirports, public domain.
Land shapes: Natural Earth, public domain.
City sizes behind each airport's market: GeoNames, CC BY 4.0.
Earth pictures: NASA Earth Observatory (Blue Marble by day, Earth at Night).
Typefaces: Anton, Bodoni Moda and Schibsted Grotesk, all SIL Open Font Licence 1.1 (licences in
the Fonts folder).
These credits are also shown in the app, at the bottom of Settings.
The rival airlines and the alliances are invented. No real airline, aircraft, livery or
logo is in the game. The logo upload is for your own pictures.
