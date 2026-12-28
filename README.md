# Redeye

An airline game. You start an airline, pick a hub, open routes on a map of the real world and watch
the flights go in real time: a five-hour flight takes five hours, and the airline keeps flying while
you are away. There are alliances, codeshares, a league of rival airlines, and an editor for painting
your aircraft.

There are two versions here, and they share the same game underneath:

- `docs/` is the web game. It runs in a browser on a phone or a computer.
- `ios/Redeye/` is the iPhone and iPad app, in Swift and SwiftUI.

The airlines, the alliances and the aircraft in the game are all made up.

## Where things stand

- The web game has been played through in Chromium at phone and desktop sizes. It has not been tried
  in Safari yet.
- The iPhone project has not been built in Xcode or run on a device yet. Expect to fix a few things
  the first time.
- No fleets yet: every flight is the same standard aircraft.

## Putting the web game online with GitHub Pages

1. In the repository on GitHub, open **Settings**, then **Pages**.
2. Under **Build and deployment**, set **Source** to **Deploy from a branch**.
3. Choose the branch `main` and the folder `/docs`, then **Save**.
4. After a minute or two the game is at `https://YOUR-USERNAME.github.io/REPOSITORY-NAME/`.

The first visit downloads about 11 MB. Each player's airlines are saved in their own browser; nothing
is sent anywhere. In settings there is "Copy a backup of this airline", and the start screen has
"Bring back a backup", for moving an airline to another browser.

To try it on your own computer first, a file opened straight from disk will not work (browsers refuse
to load the game's files that way). Run a small web server in the `docs` folder instead:

```
cd docs
python3 -m http.server 8000
```

and open `http://localhost:8000`.

## Running the iPhone and iPad app

1. Open `ios/Redeye/Redeye.xcodeproj` in Xcode.
2. Click the blue Redeye icon at the top of the left column, then **Signing & Capabilities**, and
   choose your Team.
3. Pick an iPhone or iPad at the top (a simulator is fine) and press Run.

`ios/Redeye/README.txt` has the rest: which Xcode gives which look, and what is in the game.
The bundle ID is `test.redeye.app1`, a test ID.

## How the web game is made

The rules, the map's geometry, the satellite picture and the aircraft drawing are not rewritten for
the web. They are the app's own Swift (`ios/Redeye/Redeye/Core`, `Map` and `Art`), built for the
browser as `docs/redeye.wasm`. So a route earns the same on the web as on the phone.

- `bridge/Bridge.swift` and `bridge/Views.swift` sit between that Swift and the page. `Views.swift`
  follows each of the app's screens line for line, so the words and numbers match.
- `bridge/build.sh` rebuilds `docs/redeye.wasm`. It needs the SwiftWasm 5.10 toolchain.
- `bridge/data.py` copies the airports, land shapes and earth pictures from the app into `docs/data`.
- In `docs/`: `engine.js` starts the game, `map.js` draws the map, `parts.js` has the buttons and
  other small pieces, `app.js` runs the clock, the saves and the map's gestures, `screens.js` has
  every screen, `store.js` keeps airlines in the browser. `cloud.js` only does anything when the page
  is opened inside Claude; everywhere else it stays out of the way.

If you change anything in `Core`, `Map` or `Art`, run `bridge/build.sh` again so the web game picks
it up.

## Credits

- Satellite pictures: NASA Earth Observatory (Blue Marble and Earth at Night).
- Airports: OurAirports (public domain).
- Land shapes: Natural Earth (public domain).
- City sizes: GeoNames (CC BY 4.0).
- Lettering: Anton, Bodoni Moda and Schibsted Grotesk, under the SIL Open Font Licence 1.1. The
  licence texts are beside the fonts in `docs/fonts` and `ios/Redeye/Redeye/Fonts`.
