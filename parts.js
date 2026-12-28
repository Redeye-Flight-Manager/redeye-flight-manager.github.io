// The small pieces every screen is built from, each matching the app's view of the same name:
// Heading, Solid and Quiet buttons, Chip, Lever, PlusMinus, Fact, Swatch, the airline badge.
(function (root) {
  'use strict';

  function e(text) {
    return String(text == null ? '' : text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  }

  /// Extra things a button carries to say what it does: data(do: 'tab', t: 'map') and so on.
  function data(what) {
    var out = '';
    for (var key in what) if (what[key] != null) out += ' data-' + key + '="' + e(what[key]) + '"';
    return out;
  }

  // Small pictures standing in for the symbols the app takes from the iPhone.
  var ICONS = {
    globe: "<circle cx='12' cy='12' r='9.2' fill='{c}'/><path d='M3 12h18M12 2.8c-3.4 3-3.4 15.4 0 18.4M12 2.8c3.4 3 3.4 15.4 0 18.4' stroke='#0A1422' stroke-opacity='.55' stroke-width='1.3' fill='none'/>",
    plane: "<path d='M12 1.8c.9.6 1.2 2 1.2 3.6v3.2l8.2 4.8v1.9l-8.2-2.5-.3 4.7 2.9 2.2v1.3L12 20l-3.8 1v-1.3l2.9-2.2-.3-4.7-8.2 2.5v-1.9l8.2-4.8V5.4c0-1.6.3-3 1.2-3.6z' fill='{c}'/>",
    wand: "<path d='M4 20.5 14.5 10l1.8 1.8L5.8 22.3zM17.5 2l.9 2.6 2.6.9-2.6.9-.9 2.6-.9-2.6-2.6-.9 2.6-.9zM8 3l.6 1.7 1.7.6-1.7.6L8 7.6l-.6-1.7-1.7-.6 1.7-.6zM20 12l.6 1.7 1.7.6-1.7.6-.6 1.7-.6-1.7-1.7-.6 1.7-.6z' fill='{c}'/>",
    bars: "<rect x='3.5' y='11' width='4.4' height='9.5' rx='1.2' fill='{c}'/><rect x='9.8' y='4' width='4.4' height='16.5' rx='1.2' fill='{c}'/><rect x='16.1' y='8' width='4.4' height='12.5' rx='1.2' fill='{c}'/>",
    trophy: "<path d='M7 3h10v2.2h3.2c0 3.6-1.500 5.8-3.9 6.3-.8 1.7-2 2.7-3.3 3v3h3.200V20H7.800v-2.500H11v-3c-1.300-.3-2.500-1.300-3.300-3C5.300 11 3.800 8.800 3.800 5.200H7zm-1.500 3.700c.2 1.500.8 2.500 1.600 3-.2-.9-.3-1.900-.3-3zm13 0h-1.300c0 1.100-.1 2.100-.3 3 .8-.5 1.400-1.500 1.600-3z' fill='{c}'/>",
    list: "<path d='M4 6.500l1.700 1.700L8.500 5M4 12.500l1.700 1.700 2.800-3.200M4 18.500l1.700 1.700 2.800-3.200M11.500 7h9M11.500 13h9M11.500 19h9' stroke='{c}' stroke-width='2' fill='none' stroke-linecap='round' stroke-linejoin='round'/>",
    check: "<path d='M5 12.500l4.500 4.500L19 7.500' stroke='{c}' stroke-width='3' fill='none' stroke-linecap='round' stroke-linejoin='round'/>",
    x: "<path d='M6 6l12 12M18 6L6 18' stroke='{c}' stroke-width='3' fill='none' stroke-linecap='round'/>",
    plus: "<path d='M12 5v14M5 12h14' stroke='{c}' stroke-width='3' fill='none' stroke-linecap='round'/>",
    minus: "<path d='M5 12h14' stroke='{c}' stroke-width='3' fill='none' stroke-linecap='round'/>",
    house: "<path d='M12 3.200 2.800 11h2.700v9h4.700v-5.600h3.600V20h4.700v-9h2.700z' fill='{c}'/>",
    map: "<path d='M3 6.200 8.800 4l6.400 2.200L21 4v13.800L15.200 20l-6.400-2.200L3 20zM8.800 4v13.800M15.200 6.200V20' fill='{c}' stroke='#0A1422' stroke-opacity='.5' stroke-width='1.1'/>",
    trash: "<path d='M9 3h6l.8 1.800H20v2H4v-2h4.200zM5.800 8.500h12.400l-.9 12H6.700z' fill='{c}'/>"
  };

  function icon(name, size, colour) {
    return "<svg class='ic' width='" + size + "' height='" + size + "' viewBox='0 0 24 24' aria-hidden='true'>" + ICONS[name].replace(/\{c\}/g, colour || 'currentColor') + '</svg>';
  }

  var made = 0;

  /// The airline badge, as the app's BadgeView draws it: a shape, a pattern or the player's own picture,
  /// and letters on top.
  function badge(b, size, photo) {
    made += 1;
    var w = size, id = 'bd' + made;
    function at(x, y) { return (w * x).toFixed(2) + ',' + (w * y).toFixed(2); }
    var out;
    if (b.shape === 1) {
      out = 'M' + at(0, 0.06) + 'Q' + at(0, 0) + ' ' + at(0.06, 0) + 'L' + at(0.94, 0) + 'Q' + at(1, 0) + ' ' + at(1, 0.06) + 'L' + at(1, 0.55) + 'Q' + at(1, 0.88) + ' ' + at(0.5, 1) + 'Q' + at(0, 0.88) + ' ' + at(0, 0.55) + 'Z';
    } else if (b.shape === 2) {
      var i = w * 0.03, r = w * 0.22, s = w - 2 * i;
      out = 'M' + (i + r) + ',' + i + 'h' + (s - 2 * r) + 'a' + r + ',' + r + ' 0 0 1 ' + r + ',' + r + 'v' + (s - 2 * r) + 'a' + r + ',' + r + ' 0 0 1 ' + (-r) + ',' + r +
        'h' + (-(s - 2 * r)) + 'a' + r + ',' + r + ' 0 0 1 ' + (-r) + ',' + (-r) + 'v' + (-(s - 2 * r)) + 'a' + r + ',' + r + ' 0 0 1 ' + r + ',' + (-r) + 'Z';
    } else if (b.shape === 3) {
      out = 'M' + at(0.5, 0) + 'L' + at(1, 0.5) + 'L' + at(0.5, 1) + 'L' + at(0, 0.5) + 'Z';
    } else {
      out = 'M0,' + w / 2 + 'a' + w / 2 + ',' + w / 2 + ' 0 1,0 ' + w + ',0a' + w / 2 + ',' + w / 2 + ' 0 1,0 ' + (-w) + ',0Z';
    }
    var pats = [
      '', 'M' + at(0, 0.70) + 'L' + at(1, 0.70) + 'L' + at(1, 0.84) + 'L' + at(0, 0.84) + 'Z',
      'M' + at(0.62, 0) + 'L' + at(0.84, 0) + 'L' + at(0.38, 1) + 'L' + at(0.16, 1) + 'Z',
      'M' + at(0, 0.62) + 'L' + at(0.5, 0.80) + 'L' + at(1, 0.62) + 'L' + at(1, 0.80) + 'L' + at(0.5, 0.98) + 'L' + at(0, 0.80) + 'Z',
      'M' + at(0.2, 0.92) + 'a' + w * 0.3 + ',' + w * 0.3 + ' 0 1,0 ' + w * 0.6 + ',0a' + w * 0.3 + ',' + w * 0.3 + ' 0 1,0 ' + (-w * 0.6) + ',0Z',
      'M' + at(0, 0.16) + 'L' + at(1, 0.16) + 'L' + at(1, 0.24) + 'L' + at(0, 0.24) + 'ZM' + at(0, 0.76) + 'L' + at(1, 0.76) + 'L' + at(1, 0.84) + 'L' + at(0, 0.84) + 'Z',
      'M0,0h' + w / 2 + 'v' + w / 2 + 'h' + (-w / 2) + 'ZM' + w / 2 + ',' + w / 2 + 'h' + w / 2 + 'v' + w / 2 + 'h' + (-w / 2) + 'Z'
    ];
    var cols = b.colours || [];
    var field = cols[0] || '1D4E89', mark = cols[1] || 'F2C14E', ink = cols[2] || 'FFFFFF';
    var words = b.words || '';
    var fs = w * Math.min(0.44, 1.05 / Math.max(words.length, 2)) * 0.82;
    var s = "<svg class='badge' width='" + w + "' height='" + w + "' viewBox='0 0 " + w + ' ' + w + "' aria-hidden='true'><defs><clipPath id='" + id + "'><path d='" + out + "'/></clipPath></defs>";
    if (photo) {
      s += "<image href='" + photo + "' x='0' y='0' width='" + w + "' height='" + w + "' preserveAspectRatio='xMidYMid slice' clip-path='url(#" + id + ")'/>";
    } else {
      s += "<path d='" + out + "' fill='#" + e(field) + "'/>";
      if (pats[b.pattern]) s += "<path d='" + pats[b.pattern] + "' fill='#" + e(mark) + "' clip-path='url(#" + id + ")'/>";
    }
    s += "<path d='" + out + "' fill='none' stroke='rgba(255,255,255,.28)'/>";
    if (b.letters && words) {
      s += "<text x='" + w / 2 + "' y='" + (w / 2 + fs * 0.43).toFixed(1) + "' text-anchor='middle' font-family='Anton, sans-serif' font-size='" + fs.toFixed(1) + "' fill='#" + e(ink) +
        "' style='filter:drop-shadow(0 .5px " + (photo ? 2 : 1) + 'px rgba(0,0,0,' + (photo ? 0.55 : 0.35) + "))'>" + e(words) + '</text>';
    }
    return s + '</svg>';
  }

  function heading(text, note) {
    return "<div class='heading'><b>" + e(text) + '</b>' + (note ? '<span>' + e(note) + '</span>' : '') + '</div>';
  }

  function solid(text, what, opts) {
    opts = opts || {};
    return "<button class='btn solid" + (opts.small ? ' small' : '') + (opts.off ? ' off' : '') + "'" + (opts.off ? ' disabled' : '') + data(what) + '>' + e(text) + '</button>';
  }

  function quiet(text, what, opts) {
    opts = opts || {};
    return "<button class='btn quiet" + (opts.small ? ' small' : '') + (opts.rose ? ' rose' : '') + "'" + data(what) + '>' + e(text) + '</button>';
  }

  function chip(text, on, what, sky) {
    return "<button class='chip" + (on ? ' on' : '') + (sky ? ' sky' : '') + "' aria-pressed='" + (on ? 'true' : 'false') + "'" + data(what) + '>' + e(text) + '</button>';
  }

  function round(name, label, what) {
    return "<button class='rnd' aria-label='" + e(label) + "'" + data(what) + '>' + icon(name, 14) + '</button>';
  }

  function lever(title, note, on, what) {
    return "<button class='lever' role='switch' aria-checked='" + (on ? 'true' : 'false') + "'" + data(what) + "><span class='grow'><span class='t16 w5' style='display:block'>" + e(title) + '</span>' +
      (note ? "<span class='t13 soft' style='display:block'>" + e(note) + '</span>' : '') + "</span><span class='sw" + (on ? ' on' : '') + "'><i></i></span></button>";
  }

  function plusMinus(value, down, up, label) {
    return "<span class='pm'><button class='knob' aria-label='" + e(label) + " down'" + data(down) + '>' + icon('minus', 14) + '</button><b>' + e(value) +
      "</b><button class='knob' aria-label='" + e(label) + " up'" + data(up) + '>' + icon('plus', 14) + '</button></span>';
  }

  function fact(f) {
    return "<div class='fact'><div class='t12 soft one'>" + e(f.l) + "</div><div class='h22 " + e(f.c || '') + "'>" + e(f.v) + '</div></div>';
  }

  function facts(list) {
    return "<div class='row top'>" + list.map(fact).join('') + '</div>';
  }

  function swatch(hex, on, what) {
    return "<button class='swatch" + (on ? ' on' : '') + "' aria-label='Colour " + e(hex) + "' aria-pressed='" + (on ? 'true' : 'false') + "'" + data(what) + "><i style='background:#" + e(hex) + "'></i></button>";
  }

  function loadBar(v) {
    var colour = v > 0.75 ? '#5ADB93' : v > 0.55 ? '#FFD666' : '#FF6480';
    return "<span class='load'><i style='width:" + Math.max(5, 54 * Math.min(v, 1)).toFixed(0) + 'px;background:' + colour + "'></i></span>";
  }

  /// A line to type in. `name` says which thing it changes.
  function type(name, value, hint, opts) {
    opts = opts || {};
    return "<input class='type" + (opts.code ? ' code' : '') + (opts.caps ? ' caps' : '') + "' id='in-" + e(name) + "' data-in='" + e(name) + "' value='" + e(value || '') + "' placeholder='" + e(hint || '') +
      "' aria-label='" + e(opts.label || hint || name) + "' autocomplete='off' autocorrect='off' spellcheck='false'" + (opts.caps ? " autocapitalize='characters'" : " autocapitalize='" + (opts.words ? 'words' : 'off') + "'") +
      (opts.max ? " maxlength='" + opts.max + "'" : '') + '>';
  }

  function wordmark() {
    return "<div class='word' role='img' aria-label='Redeye'><span class='red'>RED</span><span class='eye'>eye</span></div>";
  }

  root.Parts = {
    e: e, data: data, icon: icon, badge: badge, heading: heading, solid: solid, quiet: quiet, chip: chip, round: round, lever: lever,
    plusMinus: plusMinus, fact: fact, facts: facts, swatch: swatch, loadBar: loadBar, type: type, wordmark: wordmark
  };
})(window);
