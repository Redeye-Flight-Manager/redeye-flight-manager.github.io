// The game as the page sees it: starting up, the clock, saved airlines, the map and its gestures, the bars.
// It follows the app's Game.swift and GlobeView.swift step for step; screens.js has the pages and panels.
(function () {
  'use strict';

  var P = Parts, e = P.e;
  function $(id) { return document.getElementById(id); }
  function now() { return Date.now() / 1000; }
  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
  function wrap(d) {
    while (d > 180) d -= 360;
    while (d < -180) d += 360;
    return d;
  }

  var G = window.Redeye = {
    engine: null,
    lists: null,
    screen: 'boot',
    id: null,
    top: null,
    player: 0,
    colours: {},
    /// How many seconds of game time pass each real second.
    speed: 1,
    speeds: [1, 60, 600, 3600],
    tab: 'map',
    sheet: null,
    question: null,
    plannerHub: '',
    ticked: {},
    picked: null,
    naming: false,
    newName: '',
    layers: false,
    /// From 0 to 1 while the game works out what happened during a long time away.
    catchUp: null,
    earthReady: false,
    card: null,
    /// Where the map is turned to, how it is drawn, and what is picked out on it.
    chart: { lat: 28, lon: -30, zoom: 1, follow: false, only: null, size: 1, flat: false, sat: true, pin: 'none' },
    prefs: { currency: 'USD', longCodes: false, lineHex: '' },
    maker: null,
    me: null,
    paint: null,
    $: $, now: now, clamp: clamp
  };

  var lastTick = now(), lastSave = now(), timer = null, lastStamp = -1, lastDay = -1, lastMinute = -1, warned = false;

  function call(ask) { return G.engine.call(ask); }
  G.call = call;

  // ---------------------------------------------------------------- starting up

  function bootNote(part, text) {
    var bar = $('bootbar'), note = $('bootnote');
    if (bar) bar.style.width = Math.round(part * 100) + '%';
    if (note && text) note.textContent = text;
  }

  /// Fetches one of the page's own files, saying how far it has got when the browser can tell.
  function fetchBytes(url, progress) {
    return fetch(url).then(function (res) {
      if (!res.ok) throw new Error(url + ' did not load (' + res.status + ')');
      var total = Number(res.headers.get('content-length')) || 0;
      if (!res.body || !res.body.getReader || !total || !progress) {
        return res.arrayBuffer().then(function (b) { return new Uint8Array(b); });
      }
      var reader = res.body.getReader(), parts = [], got = 0;
      function pump() {
        return reader.read().then(function (step) {
          if (step.done) {
            var size = 0, i;
            for (i = 0; i < parts.length; i++) size += parts[i].length;
            var all = new Uint8Array(size), at = 0;
            for (i = 0; i < parts.length; i++) {
              all.set(parts[i], at);
              at += parts[i].length;
            }
            return all;
          }
          parts.push(step.value);
          got += step.value.length;
          progress(Math.min(1, got / total));
          return pump();
        });
      }
      return pump();
    });
  }

  /// The page's data files normally sit in a folder beside it. Some ways of putting a site online lose
  /// the folders and leave every file loose in one place, so if a file is not in its folder the loose
  /// copy is tried before giving up.
  function fetchEither(path, progress) {
    var loose = path.split('/').pop();
    if (loose === path) return fetchBytes(path, progress);
    return fetchBytes(path, progress).catch(function () { return fetchBytes(loose, progress); });
  }

  /// Turns base64 text back into the bytes it stands for.
  function unpack(text) {
    var raw = atob(text), bytes = new Uint8Array(raw.length);
    for (var i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
    return bytes;
  }

  function loadPrefs() {
    var kept = null;
    try { kept = JSON.parse(Store.get('redeye.prefs') || 'null'); } catch (err) { kept = null; }
    if (kept) {
      G.prefs.currency = kept.currency || 'USD';
      G.prefs.longCodes = !!kept.longCodes;
      G.prefs.lineHex = kept.lineHex || '';
      G.chart.flat = !!kept.mapFlat;
      G.chart.sat = !kept.mapPlain;
    }
    call({ op: 'prefs', currency: G.prefs.currency, longCodes: G.prefs.longCodes, lineHex: G.prefs.lineHex });
  }

  G.keepPrefs = function () {
    Store.set('redeye.prefs', JSON.stringify({
      currency: G.prefs.currency, longCodes: G.prefs.longCodes, lineHex: G.prefs.lineHex, mapFlat: G.chart.flat, mapPlain: !G.chart.sat
    }));
    call({ op: 'prefs', currency: G.prefs.currency, longCodes: G.prefs.longCodes, lineHex: G.prefs.lineHex });
  };

  /// Reads one of the two pictures of the whole world into plain dots and hands it to the game. The file is
  /// fetched as bytes and decoded from those, so the browser always lets the page read the dots back.
  function loadTexture(url, which) {
    function hand(picture, w, h) {
      var c = document.createElement('canvas');
      c.width = w;
      c.height = h;
      var cx = c.getContext('2d', { willReadFrequently: true });
      cx.drawImage(picture, 0, 0);
      var dots = cx.getImageData(0, 0, w, h).data;
      G.engine.texture(which, dots, w, h);
      c.width = c.height = 1;
    }
    return fetchEither(url).then(function (bytes) {
      var blob = new Blob([bytes], { type: 'image/jpeg' });
      if (window.createImageBitmap) {
        return createImageBitmap(blob).then(function (bitmap) {
          hand(bitmap, bitmap.width, bitmap.height);
          if (bitmap.close) bitmap.close();
        });
      }
      return new Promise(function (done, failed) {
        var address = URL.createObjectURL(blob), img = new Image();
        img.onload = function () {
          try {
            hand(img, img.naturalWidth, img.naturalHeight);
            done();
          } catch (err) { failed(err); } finally { URL.revokeObjectURL(address); }
        };
        img.onerror = function () {
          URL.revokeObjectURL(address);
          failed(new Error(url + ' could not be read as a picture'));
        };
        img.src = address;
      });
    });
  }

  /// Reads the satellite pictures in after the page has opened, so the start screen shows at once.
  function loadEarth() {
    loadTexture('data/earth-day.jpg', 0).then(function () {
      G.earthReady = true;
      drawHero();
      requestDraw();
      return loadTexture('data/earth-night.jpg', 1);
    }).then(function () {
      drawHero();
      requestDraw();
      if (G.layers) G.renderMapUI();
    }).catch(function (err) {
      console.warn('The satellite pictures could not be read: ' + err.message);
    });
  }

  G.start = function () {
    if (typeof WebAssembly === 'undefined') {
      bootNote(0, 'This browser cannot run the game: it has no WebAssembly. A current Safari, Chrome, Edge or Firefox will.');
      return;
    }
    bootNote(0.03, 'Loading the game');
    fetchBytes('redeye.wasm', function (part) { bootNote(0.03 + part * 0.72); }).then(function (bytes) {
      bootNote(0.78, 'Starting it');
      return RedeyeEngine.start(bytes);
    }).then(function (engine) {
      G.engine = engine;
      bootNote(0.84, 'Reading 4,000 airports');
      return Promise.all([fetchEither('data/airports.json'), fetchEither('data/shapes.json')]);
    }).then(function (files) {
      // the land shapes are the app's two binary files, carried as text so that every visitor is served them
      var shapes = JSON.parse(new TextDecoder().decode(files[1]));
      var count = G.engine.boot(files[0], unpack(shapes.coarse), unpack(shapes.fine));
      if (!count) throw new Error('the airports could not be read');
      G.lists = call({ op: 'lists' });
      loadPrefs();
      bootNote(1, '');
      var ready = document.fonts && document.fonts.load ? Promise.all([document.fonts.load('16px Anton'), document.fonts.load('italic 16px "Bodoni Moda"'), document.fonts.load('16px "Schibsted Grotesk"')]).catch(function () {}) : Promise.resolve();
      return ready;
    }).then(function () {
      $('boot').hidden = true;
      G.showHangar();
      run();
      Cloud.start(function () {
        if (G.screen === 'hangar') {
          G.renderHangar();
          drawHero();
        }
      }, function () { return G.screen === 'game' ? G.id : null; });
      setTimeout(loadEarth, 60);
    }).catch(function (err) {
      console.error(err);
      bootNote(0, 'Redeye could not start: ' + (err && err.message ? err.message : err) + '. Reloading the page usually fixes it.');
    });
  };

  // ---------------------------------------------------------------- small things on top of everything

  var noticeCount = 0;
  G.say = function (text) {
    noticeCount += 1;
    var mine = noticeCount, box = $('toast');
    box.innerHTML = "<div class='glass t50' role='status'>" + e(text) + '</div>';
    box.hidden = false;
    setTimeout(function () { if (noticeCount === mine) box.hidden = true; }, 2800);
  };

  /// A yes-or-no question put to the player before something that can't be undone.
  G.ask = function (q, action) {
    G.question = action;
    var box = $('question');
    box.innerHTML = "<div class='scrim' data-do='no'></div><div class='box glass t70' role='alertdialog' aria-modal='true' aria-label='" + e(q.title) + "'>" +
      "<div class='h25 up'>" + e(q.title) + "</div><div class='t15 soft'>" + e(q.detail) + "</div><div class='row g10' style='padding-top:4px'>" +
      P.solid(q.yes, { do: 'yes' }) + P.quiet('Cancel', { do: 'no' }) + '</div></div>';
    box.hidden = false;
    var yes = box.querySelector('.btn.solid');
    if (yes) yes.focus();
  };

  G.show = function (sheet) {
    G.sheet = sheet;
    G.renderSheet(true);
  };

  /// Runs one of the airline's actions. If it can't be done, the reason is shown and false comes back.
  G.act = function (what) {
    what.op = 'act';
    var out = call(what);
    if (out.problem) {
      G.say(out.problem);
      return false;
    }
    if (out.say) G.say(out.say);
    return out;
  };

  /// Copies text for pasting somewhere else. Where the browser won't allow it, the text is shown to copy by hand.
  G.copy = function (text, done) {
    function byHand() {
      G.show({ kind: 'copy', text: text, back: G.sheet });
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () { G.say(done); }).catch(byHand);
    } else {
      byHand();
    }
  };

  // ---------------------------------------------------------------- saved airlines

  G.logo = function (id) { return id ? Store.get('redeye.logo.' + id) : null; };
  G.myLogo = function () { return G.logo(G.id); };

  /// Squares a picture off and shrinks it to badge size.
  G.trimmed = function (file, done) {
    var url = URL.createObjectURL(file), img = new Image();
    img.onload = function () {
      var side = 320, c = document.createElement('canvas');
      c.width = c.height = side;
      var fill = Math.max(side / img.naturalWidth, side / img.naturalHeight);
      var w = img.naturalWidth * fill, h = img.naturalHeight * fill;
      c.getContext('2d').drawImage(img, (side - w) / 2, (side - h) / 2, w, h);
      URL.revokeObjectURL(url);
      var out = null;
      try { out = c.toDataURL('image/png'); } catch (err) { out = null; }
      done(out);
    };
    img.onerror = function () {
      URL.revokeObjectURL(url);
      done(null);
    };
    img.src = url;
  };

  G.setLogo = function (dataURL, id) {
    if (dataURL) {
      if (!Store.set('redeye.logo.' + id, dataURL)) G.say('This browser had no room to keep that picture.');
    } else {
      Store.remove('redeye.logo.' + id);
    }
  };

  /// Keeps the airline: in this browser always, and with the player's Claude account when there is one.
  /// `leaving` is true when the player is going away, so the account copy should not wait its turn.
  function save(leaving) {
    lastSave = now();
    if (!G.id || G.screen !== 'game') return;
    var kept = Store.set('redeye.game.' + G.id, G.engine.dump());
    Store.set('redeye.info.' + G.id, JSON.stringify(call({ op: 'info' })));
    if (kept) Cloud.saved(G.id, G.top ? G.top.stamp : 0, !!leaving);
    if (!kept && !warned) {
      warned = true;
      G.say('This browser would not save the airline. Copy a backup from the airline settings to keep it.');
    }
  }
  G.save = save;

  G.saves = function () {
    var out = [];
    Store.keys('redeye.info.').forEach(function (key) {
      try {
        var info = JSON.parse(Store.get(key));
        if (info && info.id && Store.get('redeye.game.' + info.id)) out.push(info);
      } catch (err) { /* a damaged note is left out */ }
    });
    out.sort(function (a, b) { return b.savedAt - a.savedAt; });
    return out;
  };

  G.open = function (id) {
    var text = Store.get('redeye.game.' + id);
    if (!text || !G.engine.load(text)) {
      G.say("That airline's file could not be read.");
      return;
    }
    var top = call({ op: 'opened', now: now() });
    G.id = id;
    G.speed = 1;
    G.tab = 'map';
    G.chart.pin = 'none';
    G.chart.follow = false;
    G.chart.only = null;
    if (top.look) look(top.look, 1.6);
    enter(top);
    settle(top.gap);
  };

  /// Back to the start screen. The airline is saved and keeps flying while it waits.
  G.leave = function () {
    save(true);
    call({ op: 'close' });
    G.id = null;
    G.sheet = null;
    G.question = null;
    G.speed = 1;
    $('sheet').hidden = true;
    $('question').hidden = true;
    G.showHangar();
  };

  G.remove = function (id) {
    Store.remove('redeye.game.' + id);
    Store.remove('redeye.info.' + id);
    Store.remove('redeye.logo.' + id);
    Cloud.remove(id);
  };

  /// Starts a new airline from what the maker screen holds.
  G.begin = function (made, m) {
    var t = now();
    var top = call({ op: 'new', mode: m.mode, rules: JSON.stringify(m.rules), identity: JSON.stringify(made), hub: m.hub, guests: m.guests.map(function (g) { return g.text; }), now: t });
    if (top.problem) {
      G.say(top.problem);
      return;
    }
    G.id = top.id;
    G.speed = 1;
    G.tab = 'map';
    G.plannerHub = m.hub;
    G.chart.pin = 'airport';
    G.chart.follow = false;
    G.chart.only = null;
    if (top.look) look(top.look, 1.8);
    lastTick = t;
    if (m.logo) G.setLogo(m.logo, top.id);
    enter(top);
    save(true);
  };

  function enter(top) {
    G.screen = 'game';
    G.ticked = {};
    G.picked = null;
    G.naming = false;
    G.layers = false;
    $('hangar').hidden = true;
    $('maker').hidden = true;
    $('game').hidden = false;
    takeTop(top);
    lastStamp = top.stamp;
    lastDay = top.day;
    G.layout();
    G.renderBars();
    G.renderMapUI();
    G.renderPage();
    requestDraw();
  }

  function takeTop(top) {
    G.top = top;
    G.colours = {};
    (top.carriers || []).forEach(function (c) {
      G.colours[c.id] = c.colour;
      if (c.mine) G.player = c.id;
    });
    G.chart.pin = top.pin || 'none';
  }

  G.refreshTop = function () {
    takeTop(call({ op: 'top' }));
    G.renderBars();
  };

  /// After the player has done something: bring every part of the screen up to date at once.
  G.sync = function () {
    takeTop(call({ op: 'top' }));
    lastStamp = G.top.stamp;
    lastDay = G.top.day;
    G.renderBars();
    G.renderMapUI();
    G.renderPage(true);
    requestDraw();
  };

  // ---------------------------------------------------------------- the clock

  function run() {
    clearTimeout(timer);
    timer = setTimeout(function () {
      try { tick(); } catch (err) { console.error(err); }
      run();
    }, G.speed > 1 ? 66 : 500);
  }

  function tick() {
    var t = now(), passed = t - lastTick;
    lastTick = t;
    if (G.screen !== 'game' || G.catchUp != null) return;
    if (passed > 5) {
      // the page was asleep: carry on from where real time has got to
      settle(Math.max(0, t - call({ op: 'before' }).savedAt));
      return;
    }
    apply(call({ op: 'tick', now: t, passed: passed, speed: G.speed, follow: G.chart.follow }));
    if (t - lastSave > 20) save();
  }

  /// Takes what the clock reports and brings the screen up to date with it.
  function apply(st) {
    var top = G.top;
    top.t = st.t;
    top.date = st.date;
    top.cash = st.cash;
    top.red = st.red;
    top.stamp = st.stamp;
    top.day = st.day;
    showClock(st.date, st.cash, st.red);
    if (st.look) {
      G.chart.lat = st.look[0];
      G.chart.lon = st.look[1];
    }
    if (st.landed) {
      G.chart.pin = 'none';
      G.chart.follow = false;
      G.renderCard();
    }
    var minute = Math.floor(st.t / 60);
    if (st.stamp !== lastStamp || st.day !== lastDay) {
      lastStamp = st.stamp;
      lastDay = st.day;
      G.refreshTop();
      G.renderMapUI();
      G.renderPage();
    } else if (G.chart.pin === 'flight') {
      G.touchCard();
    } else if (G.chart.pin === 'airport' && minute !== lastMinute) {
      G.renderCard();
    }
    lastMinute = minute;
    requestDraw();
  }

  G.nextSpeed = function () {
    var i = G.speeds.indexOf(G.speed);
    G.setSpeed(G.speeds[(i + 1) % G.speeds.length]);
  };

  G.setSpeed = function (speed) {
    if (G.speeds.indexOf(speed) < 0) return;
    G.speed = speed;
    lastTick = now();
    run();
    G.renderBars();
  };

  /// Called when the page comes back to the front: the game carries on from where real time has got to.
  function wake() {
    var t = now();
    lastTick = t;
    if (G.screen !== 'game' || G.catchUp != null) return;
    var gap = t - call({ op: 'before' }).savedAt;
    if (gap > 5) settle(gap);
  }

  /// Works out everything that happened while the page was closed. Short gaps are done on the spot; long
  /// ones a day at a time, with a progress bar.
  function settle(gap) {
    var before = call({ op: 'before' });
    var target = before.time + gap;
    if (gap < 6 * 3600) {
      call({ op: 'advance', to: target });
      land(gap, before);
      return;
    }
    G.catchUp = 0;
    var box = $('catchup');
    box.innerHTML = "<div class='inner'><div class='h31 up'>Catching up</div><div class='t15 soft'>Working out what your airline did while you were away.</div>" +
      "<div class='bar8'><i id='catchbar' style='width:2%'></i></div></div>";
    box.hidden = false;
    var start = before.time, time = before.time;
    function step() {
      var until = Date.now() + 40;
      while (time < target && Date.now() < until) time = call({ op: 'advance', to: Math.min(target, time + 86400) }).time;
      G.catchUp = (time - start) / Math.max(target - start, 1);
      var bar = $('catchbar');
      if (bar) bar.style.width = Math.max(2, Math.round(clamp(G.catchUp, 0, 1) * 100)) + '%';
      if (time < target) setTimeout(step, 0); else land(gap, before);
    }
    setTimeout(step, 30);
  }

  function land(gap, before) {
    var t = now();
    var top = call({ op: 'land', now: t, gap: gap, profit: before.profit, passengers: before.passengers, plannerHub: G.plannerHub });
    G.catchUp = null;
    $('catchup').hidden = true;
    lastTick = t;
    G.plannerHub = top.plannerHub || '';
    takeTop(top);
    lastStamp = top.stamp;
    lastDay = top.day;
    G.renderBars();
    G.renderMapUI();
    G.renderPage();
    requestDraw();
    save();
    if (top.away) G.show({ kind: 'away', data: top.away });
  }

  // ---------------------------------------------------------------- the map

  var canvas = null, ctx = null, satCanvas = document.createElement('canvas'), satCtx = satCanvas.getContext('2d');
  var mapW = 0, mapH = 0, dpr = 1, drawAsked = false, sharpTimer = null, moving = false;

  function look(place, zoom) {
    G.chart.lat = clamp(place[0], -85, 85);
    G.chart.lon = place[1];
    if (zoom != null) G.chart.zoom = zoom;
  }
  G.look = look;

  /// Turns the map to an airport and picks it out.
  G.find = function (iata) {
    var got = call({ op: 'pin', airport: iata });
    if (!got.look) return;
    G.chart.follow = false;
    G.chart.pin = 'airport';
    look(got.look, Math.max(G.chart.zoom, 1.8));
    G.tab = 'map';
    G.layout();
    G.renderBars();
    G.renderMapUI();
    G.renderPage();
    requestDraw();
  };

  G.unpin = function () {
    call({ op: 'pin' });
    G.chart.pin = 'none';
    G.chart.follow = false;
    G.renderCard();
    requestDraw();
  };

  // Three sizes of window. A phone: one thing at a time, bars floating over it. A tablet (900 points and
  // up): the map with the page to its right, as on iPad. A computer (1100 and up): the airline's bar down
  // the left, the page beside it, and the map always in view.
  var RAIL = 216, PANEL = 428;
  function wide() { return window.innerWidth >= 900; }
  function desk() { return window.innerWidth >= 1100; }
  G.wide = wide;
  G.desk = desk;
  function mapShown() { return G.screen === 'game' && (G.tab === 'map' || wide()); }

  /// Sets out the map, the page beside or over it, and the map's own buttons for the size of the window.
  G.layout = function () {
    var game = $('game');
    if (!game || G.screen !== 'game') return;
    var W = window.innerWidth, H = window.innerHeight;
    var computer = desk();
    var beside = !computer && wide() && G.tab !== 'map';
    var rail = computer ? RAIL : 0;
    var side = computer ? (G.tab !== 'map' ? PANEL : 0) : (beside ? Math.min(480, Math.round(W * 0.42)) : 0);
    game.classList.toggle('desk', computer);
    game.classList.toggle('wide', beside);
    // kept on the whole page, so that the short messages over the map can line up with it too
    $('app').style.setProperty('--rail', rail + 'px');
    $('app').style.setProperty('--side', side + 'px');
    $('page').hidden = G.tab === 'map';
    $('fadeup').hidden = $('fadedown').hidden = G.tab === 'map' || computer;
    $('mapui').hidden = !mapShown();
    canvas = $('map');
    canvas.hidden = !mapShown();
    // on a computer the map starts where the bar and the page end; otherwise it starts at the left edge
    canvas.style.left = (computer ? rail + side : 0) + 'px';
    var w = Math.max(10, W - rail - side), h = Math.max(10, H);
    dpr = Math.min(window.devicePixelRatio || 1, 2);
    if (w !== mapW || h !== mapH || canvas.width !== Math.round(w * dpr)) {
      mapW = w;
      mapH = h;
      canvas.style.width = w + 'px';
      canvas.style.height = h + 'px';
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
    }
    ctx = canvas.getContext('2d');
  };

  function requestDraw() {
    if (drawAsked) return;
    drawAsked = true;
    requestAnimationFrame(function () {
      drawAsked = false;
      try { drawMap(); } catch (err) { console.error(err); }
    });
  }
  G.requestDraw = requestDraw;

  /// The map has just been moved: draw it rough now and sharp once it is still.
  function moved() {
    moving = true;
    clearTimeout(sharpTimer);
    sharpTimer = setTimeout(function () {
      moving = false;
      requestDraw();
    }, 170);
    requestDraw();
  }
  G.moved = moved;

  /// How many dots of satellite picture to one point of screen: few while the map moves, more when it is still.
  function satScale(w, h, rough) {
    var room = rough ? (G.speed >= 600 ? 200000 : 260000) : 2000000;
    return Math.min(rough ? 1 : Math.min(dpr, 2), Math.sqrt(room / (w * h)));
  }

  function paintSat(lat, lon, zoom, w, h, flat, scale, time, into, intoCtx) {
    var got = G.engine.sat(lat, lon, zoom, w, h, flat, scale, time);
    if (!got) return false;
    if (got !== 'same' || into.width !== G.engine.ex.rd_sat_w() || into.height !== G.engine.ex.rd_sat_h()) {
      if (got === 'same') {
        var pw = G.engine.ex.rd_sat_w(), ph = G.engine.ex.rd_sat_h();
        got = { w: pw, h: ph, dots: new Uint8ClampedArray(G.engine.ex.memory.buffer, G.engine.ex.rd_sat_ptr(), pw * ph * 4) };
      }
      into.width = got.w;
      into.height = got.h;
      intoCtx.putImageData(new ImageData(new Uint8ClampedArray(got.dots), got.w, got.h), 0, 0);
    }
    return true;
  }

  function drawMap() {
    if (!mapShown() || !ctx || !G.top) return;
    var c = G.chart, w = mapW, h = mapH;
    var sat = null;
    if (c.sat && G.earthReady) {
      var rough = moving || c.follow || G.speed >= 600;
      // with the clock run fast the sun races round; the picture is painted afresh for every two degrees of it
      var sunAt = G.speed >= 600 ? Math.floor(G.top.t / 480) * 480 : G.top.t;
      if (paintSat(c.lat, c.lon, c.zoom, w, h, c.flat, satScale(w, h, rough), sunAt, satCanvas, satCtx)) sat = satCanvas;
    }
    var pic = G.engine.map(c, w, h, !sat);
    if (!pic) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    RedeyeMap.draw(ctx, RedeyeMap.read(pic.f, pic.names), sat, w, h, G.colours, G.player, G.lists.stars);
  }

  // ---- moving and zooming, as GlobeView does it

  var fingers = {}, grabbed = null, pinched = null, pinchStart = 0, pressAt = null, dragged = false;

  function count() { return Object.keys(fingers).length; }

  function spread() {
    var ids = Object.keys(fingers);
    return Math.hypot(fingers[ids[0]].x - fingers[ids[1]].x, fingers[ids[0]].y - fingers[ids[1]].y);
  }

  function down(ev) {
    canvas.setPointerCapture && canvas.setPointerCapture(ev.pointerId);
    fingers[ev.pointerId] = { x: ev.clientX, y: ev.clientY };
    if (count() === 1) {
      pressAt = { x: ev.clientX, y: ev.clientY };
      dragged = false;
      grabbed = null;
    } else if (count() === 2) {
      pinched = G.chart.zoom;
      pinchStart = Math.max(spread(), 1);
      dragged = true;
      grabbed = null;
    }
    canvas.classList.add('held');
  }

  function move(ev) {
    if (!fingers[ev.pointerId]) return;
    fingers[ev.pointerId] = { x: ev.clientX, y: ev.clientY };
    var c = G.chart;
    if (count() >= 2 && pinched != null) {
      c.zoom = clamp(pinched * spread() / pinchStart, 0.8, 16);
      moved();
      return;
    }
    if (!pressAt) return;
    var dx = ev.clientX - pressAt.x, dy = ev.clientY - pressAt.y;
    if (!dragged && Math.hypot(dx, dy) < 4) return;
    dragged = true;
    var turn = G.engine.turn(c, mapW, mapH, 0);
    if (!grabbed) grabbed = { lat: G.engine.turn(c, mapW, mapH, 1), lon: c.lon, x: ev.clientX - dx, y: ev.clientY - dy };
    c.follow = false;
    var limit = G.engine.turn(c, mapW, mapH, 2);
    c.lat = clamp(grabbed.lat + dy * turn, -limit, limit);
    var squeeze = c.flat ? 1 : Math.max(0.35, Math.cos(c.lat * Math.PI / 180));
    c.lon = wrap(grabbed.lon - dx * turn / squeeze);
    moved();
  }

  function up(ev) {
    if (!fingers[ev.pointerId]) return;
    delete fingers[ev.pointerId];
    if (count() < 2) pinched = null;
    if (count() === 0) {
      canvas.classList.remove('held');
      if (!dragged && pressAt && ev.type === 'pointerup') tap(ev);
      pressAt = null;
      grabbed = null;
    } else {
      // one finger is still down: carry on dragging from where it is
      var id = Object.keys(fingers)[0];
      pressAt = { x: fingers[id].x, y: fingers[id].y };
      grabbed = null;
    }
  }

  function tap(ev) {
    var box = canvas.getBoundingClientRect();
    var kind = G.engine.pick(ev.clientX - box.left, ev.clientY - box.top, G.chart, mapW, mapH);
    G.chart.follow = false;
    G.chart.pin = kind === 2 ? 'flight' : kind === 1 ? 'airport' : 'none';
    G.renderCard();
    requestDraw();
  }

  function wheel(ev) {
    ev.preventDefault();
    var by = ev.deltaMode === 1 ? ev.deltaY * 30 : ev.deltaY;
    G.chart.zoom = clamp(G.chart.zoom * Math.exp(-by * 0.0016), 0.8, 16);
    moved();
  }

  G.zoomBy = function (factor) {
    G.chart.zoom = clamp(G.chart.zoom * factor, 0.8, 16);
    requestDraw();
  };

  // ---------------------------------------------------------------- the globe on the start screen

  var heroSat = document.createElement('canvas'), heroSatCtx = heroSat.getContext('2d'), heroTimer = null;

  /// The world as it is at this very moment: the real line between night and day, with nothing flying yet.
  function drawHero() {
    var cv = $('hero');
    if (!cv || G.screen !== 'hangar' || !G.engine) return;
    var w = cv.clientWidth, h = cv.clientHeight || 470, ratio = Math.min(window.devicePixelRatio || 1, 2);
    if (w < 10) return;
    if (cv.width !== Math.round(w * ratio) || cv.height !== Math.round(h * ratio)) {
      cv.width = Math.round(w * ratio);
      cv.height = Math.round(h * ratio);
    }
    // on a computer the globe has the whole height of the window, so it is drawn a little smaller to fit
    var near = desk() ? 1.12 : 1.5;
    var t = now();
    // turned so that the edge of night runs down the middle
    var lon = wrap(G.engine.sunLon(t) - 78);
    var sat = null;
    if (G.earthReady && paintSat(24, lon, near, w, h, false, Math.min(ratio, Math.sqrt(2000000 / (w * h))), t, heroSat, heroSatCtx)) sat = heroSat;
    var pic = G.engine.hero(24, lon, near, w, h, !sat);
    if (!pic) return;
    var hx = cv.getContext('2d');
    hx.setTransform(ratio, 0, 0, ratio, 0, 0);
    hx.clearRect(0, 0, w, h);
    hx.imageSmoothingQuality = 'high';
    RedeyeMap.draw(hx, RedeyeMap.read(pic.f, pic.names), sat, w, h, {}, 0, G.lists.stars);
  }
  G.drawHero = drawHero;

  G.showHangar = function () {
    G.screen = 'hangar';
    $('game').hidden = true;
    $('maker').hidden = true;
    $('hangar').hidden = false;
    G.renderHangar();
    drawHero();
    clearInterval(heroTimer);
    heroTimer = setInterval(drawHero, 60000);
  };

  // ---------------------------------------------------------------- the bars

  /// Puts the date, the time and the cash wherever they are showing: the top bar on a phone, the left bar
  /// on a computer.
  function showClock(date, cash, red) {
    var parts = String(date).split(' \u00B7 ');
    function each(pick, act) {
      var found = document.querySelectorAll(pick);
      for (var i = 0; i < found.length; i++) act(found[i]);
    }
    each('.js-clock', function (el) { el.textContent = date; });
    each('.js-date', function (el) { el.textContent = parts[0] || ''; });
    each('.js-time', function (el) { el.textContent = parts[1] || ''; });
    each('.js-cash', function (el) {
      el.textContent = cash;
      el.classList.toggle('rose', !!red);
    });
  }

  G.renderBars = function () {
    var top = G.top;
    if (!top) return;
    var logo = G.myLogo();
    var parts = String(top.date).split(' \u00B7 ');
    var tabs = [['map', 'Map', 'globe'], ['routes', 'Routes', 'plane'], ['planner', 'Planner', 'wand'], ['money', 'Money', 'bars'], ['league', 'League', 'trophy']];
    if (!top.rivals) tabs[4] = ['league', 'Goals', 'list'];

    // a phone or tablet: a bar across the top and the five screens along the bottom
    $('topbar').innerHTML =
      "<button class='who' aria-label='Airline and settings' data-do='me'>" + P.badge(top.badge, 36, logo) +
      "<span class='grow'><span class='t16 w6 one' style='display:block'>" + e(top.name) + "</span><span class='t12 soft one js-clock' style='display:block'>" + e(top.date) + '</span></span></button>' +
      "<span class='sp'></span><span class='h20 one js-cash" + (top.red ? ' rose' : '') + "'>" + e(top.cash) + '</span>' +
      "<button class='speed" + (G.speed > 1 ? ' fast' : '') + "' aria-label='Clock speed " + G.speed + " times. Press to change.' data-do='speed'>" + G.speed + '\u00D7</button>';
    $('tabbar').innerHTML = tabs.map(function (t) {
      var on = G.tab === t[0];
      return "<button class='tab" + (on ? ' on' : '') + "' aria-current='" + (on ? 'page' : 'false') + "' data-do='tab' data-t='" + t[0] + "'>" + P.icon(t[2], 19) + '<span>' + t[1] + '</span></button>';
    }).join('');

    // a computer: the same things in one bar down the left, with room to show all four clock speeds
    $('rail').innerHTML =
      "<button class='railhead' aria-label='Airline and settings' data-do='me'>" + P.badge(top.badge, 44, logo) +
      "<span class='grow'><span class='t16 w6 railname'>" + e(top.name) + "</span><span class='t12 soft' style='display:block'>Airline and settings</span></span></button>" +
      "<div class='railcash'><span class='t12 soft'>Cash</span><span class='h31 js-cash" + (top.red ? ' rose' : '') + "'>" + e(top.cash) + '</span></div>' +
      "<nav class='railnav' aria-label='Screens'>" + tabs.map(function (t, i) {
        var on = G.tab === t[0];
        return "<button class='railitem" + (on ? ' on' : '') + "' aria-current='" + (on ? 'page' : 'false') + "' title='Key " + (i + 1) + "' data-do='tab' data-t='" + t[0] + "'>" + P.icon(t[2], 18) + '<span>' + t[1] + '</span></button>';
      }).join('') + '</nav>' +
      "<span class='sp'></span>" +
      "<div class='railclock'><span class='t13 soft js-date'>" + e(parts[0] || '') + "</span><span class='h35 js-time'>" + e(parts[1] || '') + '</span></div>' +
      "<div class='speeds' role='group' aria-label='Clock speed'>" + G.speeds.map(function (v) {
        var on = G.speed === v;
        return "<button class='" + (on ? 'on' : '') + (on && v > 1 ? ' fast' : '') + "' aria-pressed='" + on + "' aria-label='Clock speed " + v + " times' data-do='setSpeed' data-v='" + v + "'>" + v + '\u00D7</button>';
      }).join('') + '</div>';
  };

  // ---------------------------------------------------------------- everything that can be pressed or typed in

  G.DO = {};
  G.IN = {};

  function wire() {
    canvas = $('map');
    canvas.addEventListener('pointerdown', down);
    canvas.addEventListener('pointermove', move);
    canvas.addEventListener('pointerup', up);
    canvas.addEventListener('pointercancel', up);
    canvas.addEventListener('wheel', wheel, { passive: false });
    canvas.addEventListener('dblclick', function (ev) {
      ev.preventDefault();
      G.zoomBy(1.5);
    });

    document.addEventListener('click', function (ev) {
      var el = ev.target.closest ? ev.target.closest('[data-do]') : null;
      if (!el || el.disabled) return;
      var act = G.DO[el.getAttribute('data-do')];
      if (act) act(el.dataset, el, ev);
    });
    document.addEventListener('input', function (ev) {
      var el = ev.target;
      var name = el.getAttribute && el.getAttribute('data-in');
      if (name && G.IN[name]) G.IN[name](el.value, el);
    });
    document.addEventListener('change', function (ev) {
      var el = ev.target;
      if (el.getAttribute && el.getAttribute('data-file') && el.files && el.files[0]) {
        G.DO.logoPicked(el.files[0]);
        el.value = '';
      }
    });
    document.addEventListener('keydown', function (ev) {
      if (ev.key === 'Escape') {
        if (G.question) G.DO.no();
        else if (G.sheet) G.DO.close();
        return;
      }
      // keys for a computer: 1 to 5 change the screen, + and - zoom the map. Never while someone is typing.
      var at = ev.target, typing = at && (at.tagName === 'INPUT' || at.tagName === 'TEXTAREA' || at.isContentEditable);
      if (typing || ev.ctrlKey || ev.metaKey || ev.altKey || G.screen !== 'game' || G.sheet || G.question || G.catchUp != null) return;
      var screens = ['map', 'routes', 'planner', 'money', 'league'];
      if (ev.key >= '1' && ev.key <= '5') G.DO.tab({ t: screens[Number(ev.key) - 1] });
      else if (ev.key === '+' || ev.key === '=') G.zoomBy(1.5);
      else if (ev.key === '-' || ev.key === '_') G.zoomBy(1 / 1.5);
    });
    window.addEventListener('resize', function () {
      G.layout();
      requestDraw();
      drawHero();
    });
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'visible') wake(); else save(true);
    });
    window.addEventListener('pagehide', function () { save(true); });
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(function () { requestDraw(); });
  }
  G.wire = wire;
})();
