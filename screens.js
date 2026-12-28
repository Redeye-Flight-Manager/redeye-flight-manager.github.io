// The screens: the start screen, making an airline, the map's buttons and cards, the four pages, and the
// panels that slide up. Each follows the app's SwiftUI screen of the same name; the words and numbers come
// from the game itself, so they are the app's.
(function () {
  'use strict';

  var G = window.Redeye, P = Parts, e = P.e, $ = G.$, call = G.call, DO = G.DO, IN = G.IN;

  function parse(text) {
    try { return JSON.parse(text); } catch (err) { return null; }
  }

  /// The aircraft picture, with the player's own logo put on the tail where the game left room for it.
  function livery(svg, logo) { return (svg || '').replace('__LOGO__', logo || ''); }

  function liveryOf(identity, logo) {
    var got = call({ op: 'livery', identity: JSON.stringify(identity), logo: !!logo });
    return livery(got.svg, logo);
  }

  /// What the badge shows, worked out the way the game does: the airline's own text, or its two-letter code.
  function badgeOf(identity) {
    var b = identity.badge, own = (b.text || '').trim();
    return { shape: b.shape, pattern: b.pattern, colours: b.colours, letters: b.letters, words: own ? own.slice(0, 5) : (identity.code || '').slice(0, 2) };
  }

  // ================================================================ the start screen

  function ago(time) {
    var s = Math.max(0, G.now() - time);
    if (s < 90) return 'just now';
    if (s < 5400) return Math.floor(s / 60) + ' minutes ago';
    if (s < 172800) return Math.floor(s / 3600) + ' hours ago';
    return Math.floor(s / 86400) + ' days ago';
  }

  G.renderHangar = function () {
    var saves = G.saves();
    var html = "<canvas id='hero' aria-hidden='true'></canvas><div class='herofade'></div><div class='scroll'><div class='inner'>" +
      '<div>' + P.wordmark() + "<div class='a20 tag'>Your airline flies through the night.</div></div>" +
      P.solid('Start a new airline', { do: 'new' });
    var withAccount = Cloud.on && Cloud.proven;
    if (saves.length) {
      html += "<div style='width:100%'>" + P.heading('Your airlines', withAccount ? 'kept with your Claude account' : 'saved in this browser') + '</div>' +
        "<div class='col g8' style='width:100%'>" + saves.map(function (s) {
          return "<div class='save glass t40'><button class='open' data-do='open' data-id='" + e(s.id) + "'>" + P.badge(s.badge, 46, G.logo(s.id)) +
            "<span class='grow'><span class='t17 w6 one' style='display:block'>" + e(s.name) + "</span><span class='t13 soft one' style='display:block'>" + e(s.line) +
            "</span><span class='t12 soft' style='display:block'>Last flown " + ago(s.savedAt) + '</span></span></button>' +
            P.round('trash', 'Delete ' + s.name, { do: 'delete', id: s.id, name: s.name }) + '</div>';
        }).join('') + '</div>';
    }
    if (Cloud.looking) {
      html += "<div class='t13 soft' role='status'>Looking for airlines kept with your Claude account\u2026</div>";
    } else if (!Store.lasting && !Cloud.on) {
      html += "<div class='t13 soft note'>This browser is not letting the page keep anything, so an airline lasts only until this tab is closed. Copy a backup from the airline's settings to keep one.</div>";
    }
    // the button for sharing this page, where Claude offers one
    html += "<div class='row g8' style='flex-wrap:wrap'>" + P.quiet('Bring back a backup', { do: 'restore' }, { small: true }) +
      "<claude-share style='--claude-color:#F4F7FB;--claude-background:rgba(255,255,255,.14);--claude-radius:20px;--claude-height:34px'></claude-share></div></div></div>";
    $('hangar').innerHTML = html;
  };

  DO['new'] = function () {
    G.maker = {
      identity: parse(G.lists.blank), codesTyped: false, mode: 'casual', rules: parse(G.lists.rules.casual),
      hub: '', hubCode: '', search: '', pasted: '', guests: [], logo: null, fine: false
    };
    G.screen = 'maker';
    $('hangar').hidden = true;
    $('maker').hidden = false;
    G.renderMaker();
    $('maker').scrollTop = 0;
  };

  DO.open = function (d) { G.open(d.id); };

  DO['delete'] = function (d) {
    var where = Cloud.on && Cloud.proven ? 'this browser and your Claude account' : 'this browser';
    G.ask({ title: 'Delete ' + d.name + '?', detail: 'The airline and everything it has built are removed from ' + where + '. This cannot be undone.', yes: 'Delete it' }, function () {
      G.remove(d.id);
      G.renderHangar();
      G.drawHero();
    });
  };

  DO.restore = function () { G.show({ kind: 'restore', text: '' }); };
  IN.backup = function (v) { if (G.sheet) G.sheet.text = v; };
  DO.restoreNow = function () {
    var text = (G.sheet && G.sheet.text || '').trim();
    var got = parse(text);
    if (!got || !got.id || !got.carriers || !G.engine.load(text)) {
      G.say("That doesn't look like a backup of an airline.");
      return;
    }
    Store.set('redeye.game.' + got.id, text);
    Store.set('redeye.info.' + got.id, JSON.stringify(call({ op: 'info' })));
    Cloud.saved(got.id, 'brought back', true);
    call({ op: 'close' });
    G.show(null);
    G.renderHangar();
    G.drawHero();
    G.say('Airline brought back.');
  };

  // ================================================================ naming and painting an airline

  function ident() { return G.screen === 'maker' ? G.maker.identity : G.me.identity; }
  function photo() { return G.screen === 'maker' ? G.maker.logo : G.myLogo(); }

  /// Keeps a change to the airline's name, badge or paint. `whole` draws the screen again; without it only
  /// the pictures change, so that someone typing keeps their place.
  function commit(whole) {
    if (G.screen === 'maker') {
      if (whole) G.renderMaker(); else bits();
      return;
    }
    G.act({ kind: 'identity', identity: JSON.stringify(G.me.identity) });
    G.refreshTop();
    G.requestDraw();
    if (whole) G.renderSheet(); else bits();
  }

  function bits() {
    var id = ident(), prev = $('badgePrev'), card = $('liveryCard'), hint = $('in-badgeText');
    if (prev) prev.innerHTML = P.badge(badgeOf(id), 92, photo());
    if (card) card.innerHTML = liveryOf(id, photo());
    if (hint) hint.placeholder = 'Up to five characters. Empty uses ' + (id.code || 'your code');
    if (G.screen === 'maker') {
      var area = $('beginArea');
      if (area) area.innerHTML = beginHTML();
    }
  }

  function field(label, inner, width) {
    return "<div class='col g5'" + (width ? " style='width:" + width + "px;flex:none'" : " style='flex:1;min-width:0'") + "><span class='t13 soft'>" + e(label) + '</span>' + inner + '</div>';
  }

  function identityFields(id) {
    return "<div class='col g12'>" +
      field('Name', P.type('name', id.name, 'Airline name', { max: 40, words: true })) +
      "<div class='row top g10'>" +
      field('Ticket code', P.type('code', id.code, 'AB', { code: true, caps: true, max: 2, label: 'Ticket code, two letters' }), 82) +
      field('Radio code', P.type('longCode', id.longCode, 'ABC', { code: true, caps: true, max: 3, label: 'Radio code, three letters' }), 86) +
      field('Callsign', P.type('callsign', id.callsign, 'SPOKEN NAME', { code: true, caps: true, max: 16, label: 'Callsign' })) +
      '</div>' +
      field('About it, in a line or two', P.type('about', id.about, 'Optional', { max: 240, words: true })) + '</div>';
  }

  function swatches(label, picked, what) {
    return "<div class='col g6'><span class='t13 soft'>" + e(label) + "</span><div class='flow'>" + G.lists.swatches.map(function (hex) {
      var d = { hex: hex };
      for (var k in what) d[k] = what[k];
      return P.swatch(hex, picked === hex, d);
    }).join('') + '</div></div>';
  }

  function badgeEditor(id) {
    var b = id.badge, pic = photo(), cols = b.colours || [];
    var html = "<div class='row top g16'><span id='badgePrev'>" + P.badge(badgeOf(id), 92, pic) + "</span><div class='col g8'><div class='flow'>" +
      G.lists.shapes.map(function (name, i) { return P.chip(name, b.shape === i, { do: 'shape', i: i }); }).join('') + '</div>';
    if (!pic) {
      html += "<div class='flow'>" + G.lists.patterns.map(function (name, i) { return P.chip(name, b.pattern === i, { do: 'pattern', i: i }, true); }).join('') + '</div>';
    }
    html += '</div></div>';
    html += "<div class='col g8'><span class='t16 w5'>Your own logo</span><span class='t13 soft'>Use a picture as the badge. It is cut to the shape you pick and stays in this browser.</span><div class='flow g8'>" +
      "<label class='btn solid small' style='cursor:pointer'><input type='file' accept='image/*' data-file='logo' hidden>" + (pic ? 'Change picture' : 'Choose a picture') + '</label>' +
      (pic ? P.quiet('Remove logo', { do: 'logoRemove' }, { small: true, rose: true }) : '') + '</div></div>';
    html += "<div class='col g8'>" + P.lever('Text on the badge', '', b.letters, { do: 'letters' });
    if (b.letters) html += P.type('badgeText', b.text || '', 'Up to five characters. Empty uses ' + (id.code || 'your code'), { code: true, caps: true, max: 5, label: 'Text on the badge' });
    html += '</div>';
    if (!pic) html += swatches('Field', cols[0], { do: 'bswatch', slot: 0 }) + swatches('Pattern', cols[1], { do: 'bswatch', slot: 1 });
    if (b.letters) html += swatches('Text colour', cols[2], { do: 'bswatch', slot: 2 });
    return html;
  }

  function typed() { if (G.screen === 'maker') G.maker.codesTyped = true; }

  /// A new airline's codes follow its name until the player types a code of their own.
  function autoCodes(id) {
    var words = id.name.toUpperCase().split(' ').map(function (w) { return (w.match(/\p{L}/gu) || []).join(''); }).filter(Boolean);
    var letters = words.join('');
    id.code = words.length >= 2 ? words[0].slice(0, 1) + words[1].slice(0, 1) : letters.slice(0, 2);
    id.longCode = words.length >= 3 ? words.slice(0, 3).map(function (w) { return w.slice(0, 1); }).join('') : letters.slice(0, 3);
    id.callsign = (words[0] || '').slice(0, 12);
    ['code', 'longCode', 'callsign'].forEach(function (key) {
      var box = $('in-' + key);
      if (box) box.value = id[key];
    });
  }

  IN.name = function (v) {
    var id = ident(), was = id.name;
    id.name = v.slice(0, 40);
    if (G.screen === 'maker' && !G.maker.codesTyped && id.name !== was) autoCodes(id);
    commit(false);
  };
  IN.code = function (v) { ident().code = v.toUpperCase().slice(0, 2); typed(); commit(false); };
  IN.longCode = function (v) { ident().longCode = v.toUpperCase().slice(0, 3); typed(); commit(false); };
  IN.callsign = function (v) { ident().callsign = v.toUpperCase().slice(0, 16); typed(); commit(false); };
  IN.about = function (v) { ident().about = v.slice(0, 240); commit(false); };
  IN.badgeText = function (v) {
    var b = ident().badge, text = v.toUpperCase().slice(0, 5);
    if (text) b.text = text; else delete b.text;
    commit(false);
  };
  DO.shape = function (d) { ident().badge.shape = Number(d.i); commit(true); };
  DO.pattern = function (d) { ident().badge.pattern = Number(d.i); commit(true); };
  DO.letters = function () { var b = ident().badge; b.letters = !b.letters; commit(true); };
  DO.bswatch = function (d) {
    var b = ident().badge, slot = Number(d.slot);
    while (b.colours.length <= slot) b.colours.push('FFFFFF');
    b.colours[slot] = d.hex;
    commit(true);
  };

  function logoChanged() {
    if (G.screen === 'maker') {
      G.renderMaker();
      return;
    }
    G.sync();
    G.renderSheet();
  }
  DO.logoPicked = function (file) {
    G.trimmed(file, function (url) {
      if (!url) {
        G.say('That picture could not be read.');
        return;
      }
      if (G.screen === 'maker') G.maker.logo = url; else G.setLogo(url, G.id);
      logoChanged();
    });
  };
  DO.logoRemove = function () {
    if (G.screen === 'maker') G.maker.logo = null; else G.setLogo(null, G.id);
    logoChanged();
  };

  // ================================================================ a new airline

  function ready() { return G.maker.identity.name.trim() !== '' && G.maker.hub !== ''; }

  function beginHTML() {
    return P.solid('Start flying', { do: 'begin' }, { off: !ready() }) + (ready() ? '' : "<div class='t13 soft' style='margin-top:10px'>It needs a name and a first hub.</div>");
  }

  function airportRow(a, on, what) {
    return "<button class='plate arow" + (on ? ' on' : '') + "'" + P.data(what) + "><span class='c20 w56'>" + e(a.code) + "</span><span class='col grow'><span class='t15 w6 one'>" + e(a.city) +
      "</span><span class='t12 soft one'>" + e(a.name) + "</span></span><span class='col right' style='flex:none'><span class='t13'>" + e(a.size) + '</span>' +
      (a.detail ? "<span class='t12 soft'>" + e(a.detail) + '</span>' : '') + '</span></button>';
  }

  function hubList() {
    var m = G.maker;
    return call({ op: 'search', text: m.search, limit: 8 }).list.map(function (a) {
      return airportRow(a, m.hub === a.iata, { do: 'hub', iata: a.iata, code: a.code });
    }).join('');
  }

  G.renderMaker = function () {
    var m = G.maker, id = m.identity, r = m.rules, lone = m.mode !== 'competitive';
    var html = "<div class='in'><div class='row mkhead' style='padding-top:8px'><span class='h35 up grow'>A new airline</span>" + P.round('x', 'Back', { do: 'back' }) + '</div>' +
      "<div class='mk'>" + P.heading('Name it') + identityFields(id) +
      P.heading('Paint it') + badgeEditor(id) +
      P.heading('Livery', id.livery ? 'your own' : 'follows your badge') +
      "<div class='lcard' id='liveryCard'>" + liveryOf(id, m.logo) + '</div>' + P.quiet('Paint the aircraft', { do: 'paint' }, { small: true }) + '</div>' +
      "<div class='mk'>" + P.heading('How to play') +
      "<div class='col g10'><div class='row top g10' style='align-items:stretch'>" +
      "<button class='choice" + (lone ? ' on' : '') + "' aria-pressed='" + lone + "' data-do='mode' data-v='" + (lone ? m.mode : 'casual') + "'><b>Casual</b><span>Build at your own pace. No rival airlines.</span></button>" +
      "<button class='choice" + (lone ? '' : ' on') + "' aria-pressed='" + !lone + "' data-do='mode' data-v='competitive'><b>Competitive</b><span>Race six rival airlines for the same passengers.</span></button></div>";
    if (lone) html += "<div class='row g6'>" + P.chip('Casual', m.mode === 'casual', { do: 'mode', v: 'casual' }) + P.chip('Realism', m.mode === 'realism', { do: 'mode', v: 'realism' }) + '</div>';
    html += "<span class='t14 soft'>" + e(G.lists.modes[m.mode]) + '</span></div>';

    html += "<div class='col g14'>" + P.lever('Change the rules one by one', '', m.fine, { do: 'fine' });
    if (m.fine) {
      if (lone) html += P.lever('Money without limit', 'Nothing costs anything. A sandbox.', r.unlimitedMoney, { do: 'mrule', key: 'unlimitedMoney' });
      if (!r.unlimitedMoney) {
        html += "<div class='row g6'><span class='t16 w5'>Start with</span>" + [30, 60, 150].map(function (n) {
          return P.chip('$' + n + 'M', r.startCash === n * 1000000, { do: 'cash', m: n });
        }).join('') + '</div>';
      }
      html += P.lever("The world's other airlines", 'Busy routes are already flown, and you have to win passengers.', r.otherAirlines, { do: 'mrule', key: 'otherAirlines' }) +
        P.lever('Delays and weather', '', r.delays, { do: 'mrule', key: 'delays' }) +
        P.lever('Seasons', '', r.seasons, { do: 'mrule', key: 'seasons' }) +
        P.lever('Jet streams', '', r.jetStreams, { do: 'mrule', key: 'jetStreams' });
    }
    html += '</div>';

    html += "<div class='col g8'>" + P.heading('Got an airline code?') +
      "<span class='t14 soft'>Paste a code a friend sent you. Use it as your own airline, or have the computer fly it against you in a Competitive game.</span>" +
      P.type('pasted', m.pasted, G.lists.mark.replace('.', '') + '\u2026', { code: true, label: 'Airline code' }) +
      "<div class='row g8'>" + P.quiet('Use as mine', { do: 'useMine' }, { small: true }) + P.quiet('Add as a rival', { do: 'addRival' }, { small: true }) + '</div>' +
      m.guests.map(function (g, i) {
        return "<div class='row g10'>" + P.badge(g.badge, 32) + "<span class='t15 w6 grow one'>" + e(g.name) + '</span>' + P.round('x', 'Remove ' + g.name, { do: 'dropRival', i: i }) + '</div>';
      }).join('') + '</div>';

    html += P.heading('Where it starts', m.hub ? m.hubCode : 'choose a hub') +
      "<div class='col g8'>" + P.type('hubSearch', m.search, 'City, airport or code', { label: 'Search for a first hub' }) + "<div class='col g8' id='hubList'>" + hubList() + '</div>' +
      "<span class='t13 soft'>A bigger city has more passengers and, in Competitive, more rivals. Your first hub is free.</span></div>" +
      "<div id='beginArea'>" + beginHTML() + '</div></div></div>';
    $('maker').innerHTML = html;
  };

  function setMode(value) {
    G.maker.mode = value;
    G.maker.rules = parse(G.lists.rules[value]);
  }

  DO.back = function () { G.showHangar(); };
  DO.mode = function (d) { setMode(d.v); G.renderMaker(); };
  DO.fine = function () { G.maker.fine = !G.maker.fine; G.renderMaker(); };
  DO.mrule = function (d) { G.maker.rules[d.key] = !G.maker.rules[d.key]; G.renderMaker(); };
  DO.cash = function (d) { G.maker.rules.startCash = Number(d.m) * 1000000; G.renderMaker(); };
  IN.pasted = function (v) { G.maker.pasted = v; };
  IN.hubSearch = function (v) {
    G.maker.search = v;
    $('hubList').innerHTML = hubList();
  };
  DO.hub = function (d) {
    G.maker.hub = d.iata;
    G.maker.hubCode = d.code;
    G.renderMaker();
  };
  DO.useMine = function () {
    var got = call({ op: 'read', text: G.maker.pasted });
    if (!got.identity) {
      G.say("That doesn't look like an airline code.");
      return;
    }
    G.maker.identity = parse(got.identity);
    G.maker.codesTyped = true;
    G.maker.pasted = '';
    G.renderMaker();
  };
  DO.addRival = function () {
    var got = call({ op: 'read', text: G.maker.pasted });
    if (!got.identity) {
      G.say("That doesn't look like an airline code.");
      return;
    }
    if (G.maker.guests.length < 6) G.maker.guests.push({ text: got.identity, badge: got.badge, name: got.name });
    setMode('competitive');
    G.maker.pasted = '';
    G.renderMaker();
  };
  DO.dropRival = function (d) {
    G.maker.guests.splice(Number(d.i), 1);
    G.renderMaker();
  };
  DO.begin = function () {
    if (!ready()) return;
    var m = G.maker, made = parse(JSON.stringify(m.identity));
    made.name = made.name.trim();
    var letters = (made.name.toUpperCase().match(/\p{L}/gu) || []).join('');
    if (!made.code) made.code = letters.slice(0, 2);
    if (!made.longCode) made.longCode = letters.slice(0, 3);
    if (!made.callsign) made.callsign = made.name.toUpperCase();
    G.begin(made, { mode: m.mode, rules: m.rules, hub: m.hub, guests: m.mode === 'competitive' ? m.guests : [], logo: m.logo });
  };

  // ================================================================ the map's buttons and its card

  G.renderMapUI = function () {
    var top = G.top, c = G.chart;
    if (!top) return;
    var html = '';
    if ((top.carriers || []).length > 1) {
      html += "<div class='filters glass' role='group' aria-label='Which airlines the map shows'>" +
        "<button class='pick" + (c.only == null ? ' on' : '') + "' aria-pressed='" + (c.only == null) + "' data-do='only'" + (c.only == null ? " style='background:#F4F7FB'" : '') + '>Everyone</button>' +
        top.carriers.map(function (a) {
          var on = c.only === a.id;
          return "<button class='pick" + (on ? ' on' : '') + "' aria-pressed='" + on + "' data-do='only' data-id='" + a.id + "'" + (on ? " style='background:" + e(a.colour) + "'" : '') + '>' + e(a.label) + '</button>';
        }).join('') + '</div>';
    }
    html += "<div class='mapspace'></div><div class='maptools'>";
    if (G.layers) {
      html += "<div class='layers glass t45'><div class='row'><span class='h21 up grow'>Map</span>" + P.round('x', 'Close map options', { do: 'layers' }) + '</div>' +
        option('Shape', P.chip('Globe', !c.flat, { do: 'flat', v: 0 }) + P.chip('Flat map', c.flat, { do: 'flat', v: 1 })) +
        option('Look', P.chip('Satellite', c.sat, { do: 'sat', v: 1 }) + P.chip('Plain', !c.sat, { do: 'sat', v: 0 })) +
        option('Airports', P.chip('Major', c.size === 0, { do: 'size', v: 0 }) + P.chip('Large', c.size === 1, { do: 'size', v: 1 }) + P.chip('All', c.size === 2, { do: 'size', v: 2 })) +
        (c.sat && !G.earthReady ? "<span class='t12 soft'>The satellite picture is still loading.</span>" : '') + '</div>';
    } else {
      html += "<button class='layerbtn glass' aria-label='Map options' data-do='layers'>" + P.icon('map', 19) + '</button>';
    }
    html += "<span class='sp'></span><div class='zoom glass'><button aria-label='Zoom in' data-do='zoom' data-by='1.5'>" + P.icon('plus', 16) +
      "</button><button aria-label='Zoom out' data-do='zoom' data-by='0.6666667'>" + P.icon('minus', 16) + "</button><button aria-label='Go to my hub' data-do='home'>" + P.icon('house', 17) + '</button></div></div>' +
      "<div id='cardbox'></div>";
    $('mapui').innerHTML = html;
    G.renderCard();
  };

  function option(label, chips) {
    return "<div class='col g5'><span class='t12 soft'>" + label + "</span><div class='row g6'>" + chips + '</div></div>';
  }

  G.renderCard = function () {
    var box = $('cardbox');
    if (!box) return;
    $('mapui').classList.remove('carded');
    if (G.chart.pin === 'none') {
      G.card = null;
      box.innerHTML = '';
      return;
    }
    var logo = G.myLogo();
    var d = call({ op: 'card', plannerHub: G.plannerHub, logo: !!logo });
    G.card = d;
    if (d.kind === 'none') {
      box.innerHTML = '';
      return;
    }
    $('mapui').classList.add('carded');
    var html = "<div class='mapcard glass t45'>";
    if (d.kind === 'airport') {
      html += "<div class='row top g10'><div class='col grow g2'><div class='row base g8'><span class='c28'>" + e(d.code) + "</span><span class='t17 w6 one'>" + e(d.city) + '</span></div>' +
        "<span class='t13 soft'>" + e(d.sub) + '</span></div>' + P.round('x', 'Close', { do: 'unpin' }) + '</div>';
      if (d.hubLine) html += "<span class='t14 sky'>" + e(d.hubLine) + '</span>';
      (d.routes || []).forEach(function (r) {
        html += "<button class='rline' data-do='route' data-id='" + r.id + "'><span class='c16'>" + e(r.pair) + "</span><span class='t14 soft'>" + e(r.line) + "</span><span class='sp'></span><span class='t14 w6 dawn'>Edit</span></button>";
      });
      if (d.board && d.board.length) {
        html += "<div class='board'>" + d.board.map(function (b) {
          return "<div><span class='t13 soft w50'>" + e(b.time) + "</span><span class='c15 w62'>" + e(b.flight) + "</span><span class='t13'>" + e(b.dir) + '</span>' +
            (b.late ? "<span class='t13 rose'>" + e(b.late) + '</span>' : '') + '</div>';
        }).join('') + '</div>';
      }
      html += "<div class='flow g8'>";
      if (d.isHub) {
        html += P.solid('Plan routes from here', { do: 'planHere', iata: d.iata }, { small: true });
      } else {
        if (d.flyFrom) html += P.solid(d.flyFrom.label, { do: 'flyHere', hub: d.flyFrom.hub, dest: d.iata }, { small: true });
        html += P.quiet(d.hubLabel, { do: 'askHub' }, { small: true });
      }
      html += '</div>';
    } else {
      html += "<div class='row top g10'>" + P.badge(d.badge, 40, d.mine ? logo : null) + "<div class='col grow g2'><span class='c26'>" + e(d.name) + "</span><span class='t13 soft one'>" + e(d.sub) + '</span></div>' +
        P.round('x', 'Close', { do: 'unpin' }) + '</div>' +
        "<div class='lcard'>" + livery(d.livery, logo) + '</div>';
      if (d.shared) html += "<span class='t13 sky'>" + e(d.shared) + '</span>';
      if (d.from) {
        html += "<div class='row'><div class='col'><span class='c22'>" + e(d.from.code) + "</span><span class='t13 soft'>" + e(d.from.time) + "</span></div><span class='sp'></span>" +
          "<span class='t14 w6 " + e(d.statusColour) + "' id='fStatus'>" + e(d.status) + "</span><span class='sp'></span>" +
          "<div class='col right'><span class='c22'>" + e(d.to.code) + "</span><span class='t13 soft'>" + e(d.to.time) + '</span></div></div>' +
          "<div class='prog'><i id='fProg' style='width:" + (d.done * 100).toFixed(1) + "%'></i></div><span class='t13 soft' id='fTogo'>" + e(d.togo) + '</span>';
      }
      html += "<div class='row g8'>" + P.solid(G.chart.follow ? 'Stop following' : 'Follow', { do: 'follow' }, { small: true }) +
        (d.mine ? P.quiet('Route', { do: 'route', id: d.route }, { small: true }) : P.quiet(d.about, { do: 'airline', id: d.carrier }, { small: true })) + '</div>';
    }
    box.innerHTML = html + '</div>';
  };

  /// The card for a flight in the air changes all the time; only its moving parts are touched.
  G.touchCard = function () {
    var d = call({ op: 'card', lite: true });
    if (d.kind !== 'flight' || !G.card || G.card.key !== d.key || !$('fProg')) {
      G.renderCard();
      return;
    }
    $('fProg').style.width = (d.done * 100).toFixed(1) + '%';
    if (d.togo) $('fTogo').textContent = d.togo;
    $('fStatus').textContent = d.status;
  };

  DO.me = function () { G.show({ kind: 'me' }); };
  DO.speed = function () { G.nextSpeed(); };
  DO.setSpeed = function (d) { G.setSpeed(Number(d.v)); };
  DO.tab = function (d) {
    G.tab = d.t;
    G.layout();
    G.renderBars();
    G.renderMapUI();
    G.renderPage(true);
    $('page').scrollTop = 0;
    G.requestDraw();
  };
  DO.only = function (d) {
    G.chart.only = d.id == null ? null : Number(d.id);
    G.renderMapUI();
    G.requestDraw();
  };
  DO.layers = function () { G.layers = !G.layers; G.renderMapUI(); };
  DO.flat = function (d) { G.chart.flat = d.v === '1'; G.keepPrefs(); G.renderMapUI(); G.requestDraw(); };
  DO.sat = function (d) { G.chart.sat = d.v === '1'; G.keepPrefs(); G.renderMapUI(); G.requestDraw(); };
  DO.size = function (d) { G.chart.size = Number(d.v); G.renderMapUI(); G.requestDraw(); };
  DO.zoom = function (d) { G.zoomBy(Number(d.by)); };
  DO.home = function () { if (G.top.hubs && G.top.hubs[0]) G.find(G.top.hubs[0]); };
  DO.unpin = function () { G.unpin(); };
  DO.follow = function () {
    G.chart.follow = !G.chart.follow;
    G.renderCard();
    G.requestDraw();
  };
  DO.planHere = function (d) {
    G.plannerHub = d.iata;
    G.ticked = {};
    DO.tab({ t: 'planner' });
  };
  DO.flyHere = function (d) { G.show({ kind: 'newRoute', hub: d.hub, dest: d.dest, flights: 2, fare: 0 }); };
  DO.askHub = function () {
    var card = G.card;
    if (!card || !card.ask) return;
    G.ask(card.ask, function () {
      if (G.act({ kind: 'openHub', code: card.iata })) G.plannerHub = card.iata;
      G.sync();
    });
  };

  // ================================================================ the pages

  G.renderPage = function (force) {
    var box = $('pagein');
    if (!box || G.tab === 'map' || !G.top) return;
    // someone typing on the page keeps their place; the page catches up at their next press
    if (!force && document.activeElement && box.contains(document.activeElement) && document.activeElement.tagName === 'INPUT') return;
    var html = G.tab === 'routes' ? routesPage() : G.tab === 'planner' ? plannerPage() : G.tab === 'money' ? moneyPage() : leaguePage();
    box.innerHTML = html;
  };

  // ---- Routes

  function routesPage() {
    var d = call({ op: 'routes', plannerHub: G.plannerHub });
    var html = "<div class='row g8'>" + P.solid('Add a route', { do: 'addRoute', hub: d.startHub }, { small: true }) + P.quiet('Let the planner pick', { do: 'tab', t: 'planner' }, { small: true }) + '</div>';
    if (d.empty) {
      html += "<div class='card'><span class='h22 up'>No routes yet</span><span class='t15 soft'>Tap an airport on the map and choose to fly there, or open the Planner and let it pick the best routes from your hub.</span></div>";
    }
    d.hubs.forEach(function (hub) {
      html += P.heading(hub.title, hub.note) + "<div class='row g10'><span class='t13 soft grow'>" + e(hub.gates) + '</span>' + P.quiet(hub.gateLabel, { do: 'buyGate', hub: hub.iata }, { small: true }) + '</div>' +
        "<div class='col g8'>" + hub.routes.map(strip).join('') + '</div>';
    });
    return html;
  }

  function strip(r) {
    var html = "<button class='plate strip' data-do='route' data-id='" + r.id + "'><span class='col g2' style='min-width:0'><span class='row g6'><span class='c20'>" + e(r.a) + "</span><span style='transform:rotate(90deg);color:" +
      (r.auto ? 'var(--sky)' : 'var(--soft)') + "'>" + P.icon('plane', 12) + "</span><span class='c20'>" + e(r.b) + "</span></span><span class='t13 soft one'>" + e(r.city) + "</span></span><span class='sp'></span>";
    if (r.runs) {
      html += "<span class='col right g5' style='flex:none'><span class='t13'>" + e(r.line) + "</span><span class='lb'>" + P.loadBar(r.load) + "<span class='t12 soft w38'>" + e(r.loadText) + '</span></span></span>' +
        "<span class='col right w76'><span class='h20 " + (r.good ? 'green' : 'rose') + "'>" + e(r.profit) + "</span><span class='t12 soft'>a day</span></span>";
    } else {
      html += "<span class='t13 soft'>Resting this month</span>";
    }
    return html + '</button>';
  }

  DO.addRoute = function (d) { G.show({ kind: 'pick', what: 'destination', hub: d.hub, text: '' }); };
  DO.buyGate = function (d) { G.act({ kind: 'buyGate', hub: d.hub }); G.sync(); };
  DO.route = function (d) { G.show({ kind: 'route', id: Number(d.id) }); };

  // ---- Planner

  function plannerPage() {
    var d = call({ op: 'planner', hub: G.plannerHub, ticked: Object.keys(G.ticked) });
    var html = "<div class='col g8'>" + P.heading('Plan from') + "<div class='flow'>" + d.hubs.map(function (h) { return P.chip(h.label, h.on, { do: 'planHub', iata: h.iata }); }).join('') + '</div></div>';
    if (d.hub) {
      html += "<div class='card'>" + P.facts(d.gates) + "<div>" + P.quiet(d.gateLabel, { do: 'buyGate', hub: d.hub }, { small: true }) + '</div></div>' +
        P.heading('Best new routes', 'tick, then open');
      if (!d.ideas.length) {
        html += "<span class='t14 soft'>Nothing from here looks like making money just now. Try another hub, or a different service style on the Money tab.</span>";
      }
      html += "<div class='col g8'>" + d.ideas.map(function (i) {
        return "<button class='plate idea" + (i.on ? ' on' : '') + "' role='checkbox' aria-checked='" + i.on + "' data-do='tick' data-iata='" + e(i.iata) + "'><span class='tick" + (i.on ? ' on' : '') + "'>" +
          (i.on ? P.icon('check', 13, '#0A1422') : '') + "</span><span class='col grow'><span class='row base g7'><span class='c20'>" + e(i.code) + "</span><span class='t15 one'>" + e(i.city) +
          "</span></span><span class='t12 soft one'>" + e(i.line) + "</span></span><span class='col right' style='flex:none'><span class='h17 green'>" + e(i.profit) + "</span><span class='t12 soft'>" + e(i.payback) + '</span></span></button>';
      }).join('') + '</div>';
      if (d.ideas.length) {
        html += "<div class='row g8'>" + P.solid(d.openLabel, { do: 'openTicked', hub: d.hub }, { off: d.chosen === 0 }) + P.quiet('Tick the best five', { do: 'tickBest', list: d.best.join(',') }) + '</div>';
      }
    }
    html += "<div class='col g8'>" + P.heading('Autopilot', d.autoNote) +
      "<span class='t14 soft'>Routes on autopilot have their fare and number of flights looked at every three days and set to whatever earns most. Routes you set by hand are left alone.</span>" +
      "<div class='flow g8'>" + P.solid('Tune everything now', { do: 'tuneAll' }, { small: true }) + P.quiet('All routes on', { do: 'autoAll', on: 1 }, { small: true }) +
      P.quiet('All routes off', { do: 'autoAll', on: 0 }, { small: true }) + '</div></div>' +
      '<div>' + P.quiet('Open another hub', { do: 'pickHub' }) + '</div>';
    return html;
  }

  DO.planHub = function (d) { G.plannerHub = d.iata; G.ticked = {}; G.renderPage(true); };
  DO.tick = function (d) {
    if (G.ticked[d.iata]) delete G.ticked[d.iata]; else G.ticked[d.iata] = true;
    G.renderPage(true);
  };
  DO.tickBest = function (d) {
    G.ticked = {};
    (d.list ? d.list.split(',') : []).forEach(function (iata) { G.ticked[iata] = true; });
    G.renderPage(true);
  };
  DO.openTicked = function (d) {
    G.act({ kind: 'openIdeas', hub: d.hub, ticked: Object.keys(G.ticked) });
    G.ticked = {};
    G.sync();
  };
  DO.tuneAll = function () { G.act({ kind: 'tuneAll' }); G.sync(); };
  DO.autoAll = function (d) { G.act({ kind: 'autoAll', on: d.on === '1' }); G.sync(); };
  DO.pickHub = function () { G.show({ kind: 'pick', what: 'hub', hub: '', text: '' }); };

  // ---- Money

  function moneyPage() {
    var d = call(G.picked == null ? { op: 'money' } : { op: 'money', picked: G.picked });
    var html = "<div class='card'><div class='col'><span class='t13 soft'>Cash</span><span class='h48" + (d.red ? ' rose' : '') + "' style='line-height:1.1'>" + e(d.cash) + '</span></div>' + P.facts(d.facts1) + P.facts(d.facts2) + '</div>';
    html += "<div class='col g10'>" + P.heading('Profit by day', d.chartNote);
    if (!d.days.length) {
      html += "<span class='t14 soft'>The first day's figures appear once flights start landing.</span>";
    } else {
      html += "<div class='bars'>" + d.days.map(function (day) {
        return "<button class='bar' aria-label='Day " + day.day + "' data-do='day' data-day='" + day.day + "'><span class='gain'>" + (day.up ? "<i class='" + (day.on ? 'today' : '') + "' style='height:" + day.tall.toFixed(1) + "px'></i>" : '') + '</span>' +
          (d.losses ? "<span class='loss'>" + (day.up ? '' : "<i class='red' style='height:" + day.tall.toFixed(1) + "px'></i>") + '</span>' : '') +
          "<span class='" + (day.on ? 'today' : '') + "'>" + e(day.letter) + '</span></button>';
      }).join('') + '</div>';
      if (d.shown) html += "<span class='t13 soft'>" + e(d.shown) + '</span>';
    }
    html += '</div>';
    html += "<div class='col g9'>" + P.heading('Paid every day, flights or not') + d.costs.map(function (c) {
      return "<div class='cline'><span class='t15'>" + e(c.l) + "</span><span class='t15 w6'>" + e(c.v) + '</span></div>';
    }).join('') + '</div>';
    if (d.loan) {
      html += "<div class='col g8'>" + P.heading('Bank loan', d.loan.note) + "<span class='t14 soft'>" + e(d.loan.text) + "</span><div class='flow g8'>" +
        P.quiet(d.loan.borrow, { do: 'bank', kind: 'borrow' }, { small: true }) + P.quiet(d.loan.repay, { do: 'bank', kind: 'repay' }, { small: true }) +
        (d.loan.all ? P.quiet('Repay all', { do: 'bank', kind: 'repayAll' }, { small: true }) : '') + '</div></div>';
    }
    html += "<div class='col g8'>" + P.heading('Service') + "<div class='row g6'>" + d.service.names.map(function (name, i) { return P.chip(name, d.service.on === i, { do: 'level', kind: 'service', level: i }); }).join('') +
      "</div><span class='t14 soft'>" + e(d.service.about) + '</span></div>';
    html += "<div class='col g8'>" + P.heading('Marketing', d.marketing.note) + "<div class='flow'>" + d.marketing.names.map(function (name, i) { return P.chip(name, d.marketing.on === i, { do: 'level', kind: 'marketing', level: i }); }).join('') +
      "</div><span class='t14 soft'>More marketing means more people pick you over another airline at the same price.</span></div>";
    return html;
  }

  DO.day = function (d) { G.picked = Number(d.day); G.renderPage(true); };
  DO.bank = function (d) { G.act({ kind: d.kind }); G.sync(); };
  DO.level = function (d) { G.act({ kind: d.kind, level: Number(d.level) }); G.sync(); };

  // ---- League

  function leaguePage() {
    var d = call({ op: 'league' }), logo = G.myLogo();
    function row(r) {
      return "<button class='plate lg" + (r.mine ? ' on' : '') + "' data-do='airline' data-id='" + r.id + "'><span class='h20 soft w18'>" + r.place + '</span>' + P.badge(r.badge, 38, r.mine ? logo : null) +
        "<span class='col grow g2'><span class='t16 w6 one'>" + e(r.name) + "</span><span class='row g5 t12 soft'>" +
        (r.group ? "<span class='dot' style='background:#" + e(r.group.colour) + "'></span><span style='white-space:nowrap'>" + e(r.group.name) + '</span><span>\u00B7</span>' : '') +
        "<span class='one'>" + e(r.line) + "</span></span></span><span class='h19' style='flex:none'>" + e(r.worth) + '</span></button>';
    }
    var html = '';
    if (d.rivals) {
      html += P.heading('League', 'by worth') + "<div class='col g8'>" + d.rows.map(row).join('') + '</div>' +
        P.heading('Alliances', d.allianceNote) +
        "<span class='t14 soft'>Allies sell seats on each other's flights, so routes into a partner's hub carry more passengers, and allies leave each other's airports alone.</span>";
      d.groups.forEach(function (g) {
        html += "<div class='card'><div class='row g8'><span class='dot big' style='background:#" + e(g.colour) + "'></span><span class='h22 up grow one'>" + e(g.name) + "</span><span class='h18 soft'>" + e(g.worth) + '</span></div>' +
          "<div class='row g8'>" + g.members.map(function (m) { return P.badge(m.badge, 34, m.mine ? logo : null); }).join('') + "<span class='sp'></span>" +
          (g.can === 'leave' ? P.quiet('Leave', { do: 'leave', id: g.id }, { small: true, rose: true }) : g.can === 'join' ? P.solid('Join', { do: 'join', id: g.id }, { small: true }) : '') + '</div></div>';
      });
      if (!d.inOne) {
        if (G.naming) {
          html += P.type('newName', G.newName, 'Name of your alliance', { words: true, max: 30 }) + "<div class='row g8'>" + P.solid(d.found, { do: 'found' }, { small: true }) + P.quiet('Cancel', { do: 'naming', on: 0 }, { small: true }) + '</div>';
        } else {
          html += '<div>' + P.quiet('Found your own alliance', { do: 'naming', on: 1 }, { small: true }) + '</div>';
        }
      } else {
        html += "<span class='t13 soft'>To bring an airline into your alliance, open it from the league and invite it.</span>";
      }
      G.leagueGroups = d.groups;
    } else {
      html += P.heading('Your airline') + "<div class='col g8'>" + d.rows.map(row).join('') + '</div>' +
        "<span class='t14 soft'>There are no rival airlines in this game. Start a Competitive game to race the computer's airlines, join alliances and sign codeshares.</span>";
    }
    html += "<div class='col g9'>" + P.heading('Goals', d.goalNote) + d.goals.map(function (g) {
      return "<div class='row g10'><span class='tick goal" + (g.done ? ' on' : '') + "'>" + (g.done ? P.icon('check', 11, '#0A1422') : '') + "</span><span class='t15 grow" + (g.done ? ' soft' : '') + "'>" + e(g.title) + '</span>' +
        (g.reward ? "<span class='t14 w6" + (g.done ? ' soft' : '') + "'>" + e(g.reward) + '</span>' : '') + '</div>';
    }).join('') + '</div>';
    html += "<div class='col g8'>" + P.heading('Diary') + d.diary.map(function (line) {
      return "<div class='row base g10'><span class='t12 soft w84'>" + e(line.stamp) + "</span><span class='t14 grow " + e(line.colour) + "'>" + e(line.text) + '</span></div>';
    }).join('') + '</div>';
    return html;
  }

  DO.airline = function (d) { G.show({ kind: 'airline', id: Number(d.id) }); };
  DO.join = function (d) { G.act({ kind: 'joinAlliance', id: Number(d.id) }); G.sync(); };
  DO.leave = function (d) {
    var group = (G.leagueGroups || []).filter(function (g) { return g.id === Number(d.id); })[0];
    if (!group) return;
    G.ask(group.ask, function () {
      G.act({ kind: 'leaveAlliance' });
      G.sync();
    });
  };
  DO.naming = function (d) { G.naming = d.on === '1'; G.renderPage(true); };
  IN.newName = function (v) { G.newName = v; };
  DO.found = function () {
    if (G.act({ kind: 'foundAlliance', name: G.newName })) {
      G.naming = false;
      G.newName = '';
    }
    G.sync();
  };

  // ================================================================ the panels that slide up

  /// `kind` is '' for an ordinary panel, 'big' for one that wants room (the livery editor) and 'small' for
  /// a short message. On a phone they all slide up the same way; on a computer they differ.
  function slip(title, body, head, pinned, kind) {
    return "<div class='scrim' data-do='close'></div><div class='slip glass t74" + (kind ? ' ' + kind : '') + "' role='dialog' aria-modal='true' aria-label='" + e(title) + "'><div class='sliphead'><b>" + e(title) + '</b>' +
      (head || P.round('x', 'Close', { do: 'close' })) + '</div>' + (pinned || '') + "<div class='slipbody'>" + body + '</div></div>';
  }

  G.renderSheet = function (fresh) {
    var box = $('sheet'), s = G.sheet;
    if (!s) {
      box.hidden = true;
      box.innerHTML = '';
      return;
    }
    var old = box.querySelector('.slipbody');
    var keep = !fresh && old ? old.scrollTop : 0;
    var html = s.kind === 'route' ? routeSheet(s) : s.kind === 'newRoute' ? newRouteSheet(s) : s.kind === 'pick' ? pickSheet(s) : s.kind === 'airline' ? airlineSheet(s) :
      s.kind === 'me' ? meSheet() : s.kind === 'livery' ? liverySheet() : s.kind === 'away' ? awaySheet(s) : s.kind === 'copy' ? copySheet(s) : s.kind === 'restore' ? restoreSheet(s) : null;
    if (html == null) {
      G.sheet = null;
      box.hidden = true;
      box.innerHTML = '';
      return;
    }
    box.innerHTML = html;
    box.hidden = false;
    if (!fresh) {
      box.querySelector('.slip').style.animation = 'none';
      box.querySelector('.scrim').style.animation = 'none';
      var body = box.querySelector('.slipbody');
      if (body) body.scrollTop = keep;
    }
  };

  DO.close = function () {
    var s = G.sheet;
    if (s && s.kind === 'livery') {
      DO.doneLivery();
      return;
    }
    if (s && s.kind === 'copy' && s.back) {
      G.show(s.back);
      return;
    }
    G.show(null);
  };
  DO.yes = function () {
    var action = G.question;
    G.question = null;
    $('question').hidden = true;
    if (action) action();
  };
  DO.no = function () {
    G.question = null;
    $('question').hidden = true;
  };

  // ---- one route

  function routeSheet(s) {
    var d = call({ op: 'route', id: s.id });
    if (d.gone) return null;
    function edit(field, by) { return { do: 'edit', id: s.id, field: field, by: by }; }
    var body = "<span class='t15 soft'>" + e(d.sub) + '</span>' +
      "<div class='card'>" + P.facts(d.facts) + "<span class='t13 soft'>" + e(d.passengers) + '</span></div>' +
      P.lever('Autopilot', 'The game keeps the fare and the number of flights tuned for the best profit. Changing either by hand switches it off.', d.auto, edit('auto', 1)) +
      "<div class='col g12'><div class='row'><span class='t16 w5 grow'>Flights a day</span>" + P.plusMinus(d.flights, edit('flights', -1), edit('flights', 1), 'Flights a day') + '</div>' +
      "<div class='row'><span class='col grow'><span class='t16 w5'>Fare, one way</span><span class='t12 soft'>" + e(d.going) + '</span></span>' + P.plusMinus(d.fare, edit('fare', -5), edit('fare', 5), 'Fare') + '</div>' +
      "<div class='col'><span class='t16 w5'>First departure</span><span class='t12 soft'>Zulu time, to the minute. The rest of the day's flights follow from it.</span></div>" +
      "<div class='row g10'>" + P.plusMinus(d.hours, edit('first', -60), edit('first', 60), 'Hour') + P.plusMinus(d.minutes, edit('first', -1), edit('first', 1), 'Minute') + '</div></div>' +
      "<div class='col g10'>" + P.heading('Months it flies') + "<div class='months'>" + d.months.map(function (m) {
        return "<button class='mon" + (m.on ? ' on' : '') + "' aria-pressed='" + m.on + "' aria-label='Month " + m.m + "' data-do='edit' data-id='" + s.id + "' data-field='month' data-by='" + m.m + "'>" + e(m.letter) + '</button>';
      }).join('') + "</div><div class='flow'>" + P.chip('All year', d.allYear, edit('months', 4095)) + P.chip('May to September', d.summer, edit('months', 496)) + P.chip('November to March', d.winter, edit('months', 3079)) + '</div></div>' +
      "<div class='col g7'>" + P.heading('Timetable', 'written by the game') + d.timetable.map(function (t) {
        return "<div class='row t13'><span class='c15 w62'>" + e(t.a) + '</span><span>' + e(t.at) + "</span><span class='sp' style='min-width:6px'></span><span class='c15 w62'>" + e(t.b) + '</span><span>' + e(t.bt) + '</span></div>';
      }).join('') + '</div>' +
      "<div class='flow g8'>" + P.solid('Tune it now', { do: 'tune', id: s.id }, { small: true }) + P.quiet('Show on map', { do: 'showOnMap', iata: d.dest }, { small: true }) +
      P.quiet('Close route', { do: 'closeRoute', id: s.id }, { small: true, rose: true }) + '</div>';
    s.ask = d.ask;
    return slip(d.title, body);
  }

  DO.edit = function (d) {
    var what = { kind: 'edit', id: Number(d.id) };
    what[d.field] = Number(d.by);
    G.act(what);
    G.sync();
    G.renderSheet();
  };
  DO.tune = function (d) { G.act({ kind: 'tune', id: Number(d.id) }); G.sync(); G.renderSheet(); };
  DO.showOnMap = function (d) { G.show(null); G.find(d.iata); };
  DO.closeRoute = function (d) {
    if (!G.sheet || !G.sheet.ask) return;
    G.ask(G.sheet.ask, function () {
      G.act({ kind: 'closeRoute', id: Number(d.id) });
      G.show(null);
      G.sync();
    });
  };

  // ---- a new route

  function newRouteSheet(s) {
    var d = call({ op: 'newRoute', hub: s.hub, dest: s.dest, flights: s.flights, fare: s.fare });
    if (d.gone) return null;
    s.price = d.price;
    var body = "<span class='t15 soft'>" + e(d.sub) + '</span>';
    if (d.hubs) body += "<div class='flow'>" + d.hubs.map(function (h) { return P.chip(h.label, h.on, { do: 'nrHub', iata: h.iata }); }).join('') + '</div>';
    body += "<div class='card'>" + P.facts(d.facts) + "<span class='t13 soft'>" + e(d.want) + '</span></div>' +
      "<div class='row'><span class='t16 w5 grow'>Flights a day</span>" + P.plusMinus(d.flights, { do: 'nrFlights', by: -1 }, { do: 'nrFlights', by: 1 }, 'Flights a day') + '</div>' +
      "<div class='row'><span class='col grow'><span class='t16 w5'>Fare, one way</span><span class='t12 soft'>" + e(d.going) + '</span></span>' + P.plusMinus(d.fare, { do: 'nrFare', by: -5 }, { do: 'nrFare', by: 5 }, 'Fare') + '</div>';
    if (d.room) body += "<span class='t14 rose'>" + e(d.room) + '</span>';
    body += "<div class='row g8'>" + P.solid(d.open, { do: 'nrOpen' }) + P.quiet('Best plan', { do: 'nrBest' }) + '</div>';
    return slip(d.title, body);
  }

  DO.nrHub = function (d) { G.sheet.hub = d.iata; G.renderSheet(); };
  DO.nrFlights = function (d) {
    G.sheet.flights = G.clamp(G.sheet.flights + Number(d.by), 1, 24);
    G.renderSheet();
  };
  DO.nrFare = function (d) {
    var by = Number(d.by);
    G.sheet.fare = by < 0 ? Math.max(10, G.sheet.price + by) : G.sheet.price + by;
    G.renderSheet();
  };
  DO.nrOpen = function () {
    var s = G.sheet;
    if (G.act({ kind: 'openRoute', hub: s.hub, dest: s.dest, flights: s.flights, fare: s.price })) {
      G.show(null);
      G.say('Route opened. First flights leave on the next timetable slot.');
    }
    G.sync();
  };
  DO.nrBest = function () {
    var s = G.sheet, got = call({ op: 'best', hub: s.hub, dest: s.dest, flights: s.flights, fare: s.fare });
    if (got.flights) {
      s.flights = got.flights;
      s.fare = got.fare;
    }
    G.renderSheet();
  };

  // ---- choosing an airport

  function pickList(s) {
    var d = call({ op: 'search', text: s.text, limit: 30, 'for': s.what, hub: s.hub });
    s.rows = {};
    return { title: d.title, html: d.list.map(function (a) {
      s.rows[a.iata] = a;
      return airportRow(a, false, { do: 'choose', iata: a.iata });
    }).join('') };
  }

  function pickSheet(s) {
    var list = pickList(s);
    return slip(list.title, P.type('pickText', s.text, 'City, airport or code', { label: 'Search for an airport' }) + "<div class='col g8' id='pickList'>" + list.html + '</div>');
  }

  IN.pickText = function (v) {
    if (!G.sheet || G.sheet.kind !== 'pick') return;
    G.sheet.text = v;
    $('pickList').innerHTML = pickList(G.sheet).html;
  };
  DO.choose = function (d) {
    var s = G.sheet, a = s.rows && s.rows[d.iata];
    if (!a) return;
    if (s.what === 'destination') {
      if (a.no) G.say(a.no); else G.show({ kind: 'newRoute', hub: s.hub, dest: a.iata, flights: 2, fare: 0 });
      return;
    }
    G.ask(a.ask, function () {
      if (G.act({ kind: 'openHub', code: a.iata })) {
        G.plannerHub = a.iata;
        G.show(null);
        G.sync();
        G.find(a.iata);
      }
    });
  };

  // ---- another airline, or your own, seen from outside

  function airlineSheet(s) {
    var logo = G.myLogo();
    var d = call({ op: 'airline', id: s.id, logo: !!logo });
    if (d.gone) return null;
    var body = "<div class='row top g14'>" + P.badge(d.badge, 68, d.mine ? logo : null) + "<div class='col' style='gap:3px'><span class='c17'>" + e(d.codes) + "</span><span class='t14 soft'>" + e(d.who) +
      "</span><span class='t14 soft'>" + e(d.service) + '</span></div></div>' +
      "<div class='lcard'>" + livery(d.livery, logo) + '</div>';
    if (d.about) body += "<span class='t15'>" + e(d.about) + '</span>';
    body += "<div class='card'>" + P.facts(d.facts1) + P.facts(d.facts2) + '</div>';
    if (d.deals) {
      body += P.heading('Work together', d.deals.note) + "<span class='t14 soft'>" + e(d.deals.text) + "</span><div class='flow g8'>" +
        (d.deals.shared ? P.quiet('End the codeshare', { do: 'deal', kind: 'endCodeshare', id: s.id }, { small: true, rose: true }) : P.solid(d.deals.offer, { do: 'deal', kind: 'offerCodeshare', id: s.id }, { small: true })) +
        (d.deals.invite ? P.quiet(d.deals.invite, { do: 'deal', kind: 'invite', id: s.id }, { small: true }) : '') + '</div>';
    }
    body += P.heading('Hubs') + "<div class='flow'>" + d.hubs.map(function (h) { return P.chip(h.label, false, { do: 'showOnMap', iata: h.iata }); }).join('') + '</div>' +
      P.heading('What passengers say') + d.voices.map(function (line) { return "<span class='a17' style='opacity:.92'>\u201C" + e(line) + '\u201D</span>'; }).join('') +
      '<div>' + P.quiet('Show only this airline on the map', { do: 'onlyThis', id: s.id, hub: d.hubs[0] ? d.hubs[0].iata : '' }, { small: true }) + '</div>';
    return slip(d.title, body);
  }

  DO.deal = function (d) {
    G.act({ kind: d.kind, id: Number(d.id) });
    G.sync();
    G.renderSheet();
  };
  DO.onlyThis = function (d) {
    G.chart.only = Number(d.id);
    G.show(null);
    if (d.hub) G.find(d.hub); else G.sync();
  };

  // ---- the airline and its settings

  function meSheet() {
    var logo = G.myLogo();
    var d = call({ op: 'me', logo: !!logo });
    var id = parse(d.identity), r = d.rules;
    G.me = { identity: id };
    var body = identityFields(id) + P.heading('Badge') + badgeEditor(id) +
      P.heading('Livery', 'how your aircraft are painted') + "<div class='lcard' id='liveryCard'>" + livery(d.livery, logo) + '</div>' + P.solid('Paint the aircraft', { do: 'paint' }, { small: true });
    body += "<div class='col g8'>" + P.heading('Share') +
      "<span class='t14 soft'>Your airline's design fits in a line of text. Send it to a friend and they can fly against it, or paste it to start the same airline on another device. The livery travels with it; an uploaded logo does not.</span>" +
      "<div class='flow g8'>" + P.solid('Copy airline code', { do: 'copyCode' }, { small: true }) + P.quiet('Copy timetable for a spreadsheet', { do: 'copyCsv' }, { small: true }) + '</div>' +
      "<span class='t14 soft'>" + (Cloud.on && Cloud.proven
        ? 'The airline is kept in this browser and with your Claude account, so it is there when you open this page signed in on another device. A backup is the whole airline as text, to keep somewhere else as well. An uploaded logo stays in this browser.'
        : 'The airline itself is kept by this browser, on this device. A backup is the whole airline as text, to keep somewhere safe or to carry to another browser. An uploaded logo is not part of it.') + '</span>' +
      '<div>' + P.quiet('Copy a backup of this airline', { do: 'copyBackup' }, { small: true }) + '</div></div>';
    body += "<div class='col g8'>" + P.heading('Money shown in') + "<div class='flow'>" + d.currencies.map(function (c) { return P.chip(c, d.currency === c, { do: 'currency', code: c }); }).join('') + '</div>' +
      "<span class='t13 soft'>The game counts in US dollars. Other currencies use fixed rates that are not kept up to date.</span>" +
      P.heading('Airport codes') + "<div class='flow'>" + P.chip('Three letters (IATA)', !d.longCodes, { do: 'codes', v: 0 }) + P.chip('Four letters (ICAO)', d.longCodes, { do: 'codes', v: 1 }) + '</div>' +
      P.heading('Your routes on the map') + "<div class='flow' style='align-items:center'>" + P.chip('Airline colour', !d.lineHex, { do: 'line', hex: '' }) +
      G.lists.swatches.slice(0, 16).map(function (hex) { return P.swatch(hex, d.lineHex === hex, { do: 'line', hex: hex }); }).join('') + '</div></div>';
    body += "<div class='col g14'>" + P.heading('Realism', d.mode) +
      P.lever('Delays and weather', 'Flights can run late or a little early, and a bad-weather day holds up an airport.', r.delays, { do: 'rule', key: 'delays' }) +
      P.lever('Seasons', 'More people fly in summer, and to the sun in winter.', r.seasons, { do: 'rule', key: 'seasons' }) +
      P.lever('Jet streams', 'Flying east is quicker than flying west.', r.jetStreams, { do: 'rule', key: 'jetStreams' }) +
      P.lever("The world's other airlines", 'Busy routes are already flown, and you have to win passengers. Off, every route is yours alone.', r.otherAirlines, { do: 'rule', key: 'otherAirlines' });
    if (r.rivals) {
      body += "<div class='col g6'><span class='t16 w5'>How fast rivals grow</span><div class='row g6'>" + ['Relaxed', 'Normal', 'Fierce'].map(function (name, i) {
        return P.chip(name, r.rivalPace === i, { do: 'rule', key: 'rivalPace', value: i });
      }).join('') + '</div></div>';
    }
    body += '</div>' + P.heading('The clock') +
      "<span class='t14 soft'>One second is one second: a five-hour flight takes five hours, and the airline keeps flying while this page is closed. The button at the top right speeds the clock up while you watch: 60\u00D7 is an hour a minute, 3600\u00D7 is a day in 24 seconds.</span>" +
      (G.desk() ? "<span class='t14 soft'>On a computer: keys 1 to 5 change the screen, + and \u2212 zoom the map, and so do the mouse wheel and a double click. Esc closes a panel.</span>" : '') +
      '<div>' + P.quiet('Back to the hangar', { do: 'hangar' }) + '</div>' +
      "<span class='t12 soft'>Satellite pictures: NASA Earth Observatory (Blue Marble and Earth at Night). Airports: OurAirports. Land shapes: Natural Earth. City sizes: GeoNames (CC BY 4.0). Lettering: Anton, Bodoni Moda and Schibsted Grotesk, under the SIL Open Font Licence.</span>";
    return slip('Airline and settings', body);
  }

  DO.copyCode = function () { G.copy(call({ op: 'exchange' }).text, 'Airline code copied.'); };
  DO.copyCsv = function () { G.copy(call({ op: 'csv' }).text, 'Timetable copied. Paste it into a spreadsheet.'); };
  DO.copyBackup = function () {
    G.save();
    G.copy(G.engine.dump(), 'Backup copied. Paste it somewhere safe.');
  };
  function prefsChanged() {
    G.keepPrefs();
    G.sync();
    G.renderSheet();
  }
  DO.currency = function (d) { G.prefs.currency = d.code; prefsChanged(); };
  DO.codes = function (d) { G.prefs.longCodes = d.v === '1'; prefsChanged(); };
  DO.line = function (d) { G.prefs.lineHex = d.hex || ''; prefsChanged(); };
  DO.rule = function (d) {
    G.act({ kind: 'rule', key: d.key, value: Number(d.value || 0) });
    G.sync();
    G.renderSheet();
  };
  DO.hangar = function () { G.leave(); };

  // ---- painting the aircraft

  function liveryPreview() {
    var id = ident();
    return liveryOf(id, photo());
  }

  function choice(label, names, picked, key) {
    return "<div class='col g5'><span class='t13 soft'>" + label + "</span><div class='flow'>" + names.map(function (name, i) { return P.chip(name, picked === i, { do: 'lset', key: key, i: i }); }).join('') + '</div></div>';
  }

  function colours(label, key) {
    var l = G.paint;
    return "<div class='col g5'><span class='t13 soft'>" + label + "</span><div class='flow g4'>" + G.lists.swatches.map(function (hex) { return P.swatch(hex, l[key] === hex, { do: 'lcol', key: key, hex: hex }); }).join('') + '</div></div>';
  }

  function liverySheet() {
    var l = G.paint, id = ident(), L = G.lists;
    var body = P.heading('Paint scheme') + "<div class='flow'>" + L.schemes.map(function (name, i) { return P.chip(name, l.scheme === i, { do: 'lset', key: 'scheme', i: i }); }).join('') + '</div>' +
      colours('Body', 'body') + (l.scheme !== 0 ? colours('Scheme colour', 'accent') + colours('Second colour', 'second') : colours('Winglets', 'accent')) + colours('Tail', 'tail') + colours('Engines', 'engine') +
      P.heading('Words on the side') + P.lever('Show words', '', l.titleOn, { do: 'ltoggle' });
    if (l.titleOn) {
      body += P.type('ltitle', l.title, id.name ? 'Empty uses ' + id.name : "Your airline's name", { max: 24, words: true, label: 'Words on the side' }) +
        choice('Lettering', L.faces, l.titleFace, 'titleFace') + choice('Size', L.sizes, l.titleSize, 'titleSize') + choice('Where', L.places, l.titlePlace, 'titlePlace') + colours('Colour of the words', 'titleColour');
    }
    body += P.heading('Tail') + choice('On the tail', L.tails, l.tailMark, 'tailMark') +
      "<span class='t13 soft'>Badge puts your badge on the tail, or your own logo if you have chosen one.</span>" +
      P.heading('Name by the nose', 'if you like') + P.type('lname', l.name, 'City of Houston', { max: 20, words: true, label: 'Name by the nose' }) +
      '<div>' + P.quiet('Start again from the badge', { do: 'lreset' }, { small: true }) + '</div>';
    return slip('Livery', body, P.solid('Done', { do: 'doneLivery' }, { small: true }), "<div class='lprev' id='lprev'>" + liveryPreview() + '</div>', 'big');
  }

  function painted(whole) {
    ident().livery = G.paint;
    if (G.screen !== 'maker') G.act({ kind: 'identity', identity: JSON.stringify(G.me.identity) });
    if (whole) G.renderSheet(); else $('lprev').innerHTML = liveryPreview();
  }

  DO.paint = function () {
    G.paint = parse(call({ op: 'paint', identity: JSON.stringify(ident()) }).livery);
    G.show({ kind: 'livery' });
  };
  DO.lset = function (d) { G.paint[d.key] = Number(d.i); painted(true); };
  DO.lcol = function (d) { G.paint[d.key] = d.hex; painted(true); };
  DO.ltoggle = function () { G.paint.titleOn = !G.paint.titleOn; painted(true); };
  IN.ltitle = function (v) { G.paint.title = v.slice(0, 24); painted(false); };
  IN.lname = function (v) { G.paint.name = v.slice(0, 20); painted(false); };
  DO.lreset = function () {
    G.paint = parse(call({ op: 'standard', badge: JSON.stringify(ident().badge) }).livery);
    painted(true);
  };
  DO.doneLivery = function () {
    if (G.screen === 'maker') {
      G.show(null);
      G.renderMaker();
      return;
    }
    G.sync();
    G.show({ kind: 'me' });
  };

  // ---- small panels

  function awaySheet(s) {
    return slip('While you were away', "<span class='t16'>" + e(s.data.line) + "</span><div class='card'>" + P.facts(s.data.facts) + '</div><div>' + P.solid('Carry on', { do: 'close' }) + '</div>', '', '', 'small');
  }

  function copySheet(s) {
    return slip('Copy this', "<span class='t14 soft'>This browser would not copy it for you. Press and hold the text, choose Select All, then Copy.</span>" +
      "<textarea class='copybox' readonly rows='6' aria-label='Text to copy'>" + e(s.text) + '</textarea><div>' + P.solid('Done', { do: 'close' }, { small: true }) + '</div>', '', '', 'small');
  }

  function restoreSheet(s) {
    return slip('Bring back a backup', "<span class='t14 soft'>Paste a backup copied from an airline's settings. It is added to the airlines kept in this browser; if that airline is already here, the backup takes its place.</span>" +
      "<textarea class='copybox' rows='6' data-in='backup' aria-label='Backup text' placeholder='Paste the backup here'>" + e(s.text) + '</textarea><div>' + P.solid('Bring it back', { do: 'restoreNow' }, { small: true }) + '</div>', '', '', 'small');
  }

  // ================================================================ go

  G.wire();
  G.start();
})();
