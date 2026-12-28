// Puts a finished map picture on the screen. The game (Swift) works out where everything is; this draws it,
// step for step the way the app's MapDrawing does: stars and the glow of the air, sea and land or the
// satellite picture, borders, the edge of night, routes, airports, flights and names.
(function (root) {
  'use strict';

  var INK = {
    deep: '#060C16', dawn: '#FFA23A', sky: '#6CCBF5', seaMid: '#15426B', seaRim: '#0A2440', seaFlat: '#0F3357',
    land: '#2C5B55', coast: '#69AC9F', lights: '#FFE2A6', air: '#6FB8FF'
  };

  function tint(hex, alpha) {
    var h = hex.charAt(0) === '#' ? hex.slice(1) : hex;
    return 'rgba(' + parseInt(h.slice(0, 2), 16) + ',' + parseInt(h.slice(2, 4), 16) + ',' + parseInt(h.slice(4, 6), 16) + ',' + alpha + ')';
  }

  /// Reads the run of numbers the game sends, in the order it wrote them. Lines stay as places in the run.
  function read(f, names) {
    var i = 0;
    function line() {
      var n = f[i++];
      var at = i;
      i += n * 2;
      return { at: at, n: n };
    }
    function lines() {
      var count = f[i++], out = [];
      for (var k = 0; k < count; k++) out.push(line());
      return out;
    }
    var p = { f: f, flat: f[i++] === 1, cx: f[i++], cy: f[i++], r: f[i++], top: f[i++], bottom: f[i++], allNight: f[i++] === 1 };
    p.land = lines();
    p.coast = lines();
    p.borders = lines();
    p.grid = lines();
    p.night = line();
    p.dawn = lines();
    p.routes = [];
    var count = f[i++], k;
    for (k = 0; k < count; k++) {
      var carrier = f[i++];
      p.routes.push({ carrier: carrier, flying: lines(), resting: lines() });
    }
    p.dots = [];
    count = f[i++];
    for (k = 0; k < count; k++) p.dots.push({ x: f[i++], y: f[i++], radius: f[i++], lit: f[i++] === 1 });
    p.rings = [];
    count = f[i++];
    for (k = 0; k < count; k++) p.rings.push({ x: f[i++], y: f[i++], carrier: f[i++] });
    p.hubs = [];
    count = f[i++];
    for (k = 0; k < count; k++) p.hubs.push({ x: f[i++], y: f[i++], carrier: f[i++] });
    var has = f[i++] === 1, px = f[i++], py = f[i++];
    p.pinned = has ? { x: px, y: py } : null;
    p.labels = [];
    count = f[i++];
    for (k = 0; k < count; k++) p.labels.push({ x: f[i++], y: f[i++], strong: f[i++] === 1, text: names[k] || '' });
    p.planes = [];
    count = f[i++];
    for (k = 0; k < count; k++) p.planes.push({ x: f[i++], y: f[i++], heading: f[i++], size: f[i++], carrier: f[i++], picked: f[i++] === 1 });
    p.course = lines();
    p.left = f.length - i;
    return p;
  }

  function trace(ctx, f, list, closed) {
    ctx.beginPath();
    for (var k = 0; k < list.length; k++) {
      var l = list[k];
      if (l.n < 2) continue;
      ctx.moveTo(f[l.at], f[l.at + 1]);
      for (var j = 1; j < l.n; j++) ctx.lineTo(f[l.at + j * 2], f[l.at + j * 2 + 1]);
      if (closed) ctx.closePath();
    }
  }

  function circle(ctx, x, y, r) {
    ctx.moveTo(x + r, y);
    ctx.arc(x, y, r, 0, Math.PI * 2);
  }

  /// The mark for a flight: a small aeroplane seen from above, pointing right until it is turned.
  var PLANE = [[1.8, 1.3], [-3.2, 7.6], [-5.0, 7.6], [-2.6, 1.3], [-6.2, 1.2], [-8.0, 3.6], [-9.2, 3.6], [-8.3, 0.0],
    [-9.2, -3.6], [-8.0, -3.6], [-6.2, -1.2], [-2.6, -1.3], [-5.0, -7.6], [-3.2, -7.6], [1.8, -1.3], [6.0, -1.3]];

  function plane(ctx) {
    ctx.beginPath();
    ctx.moveTo(9, 0);
    ctx.bezierCurveTo(9, 0.9, 7.5, 1.3, 6, 1.3);
    for (var k = 0; k < PLANE.length; k++) ctx.lineTo(PLANE[k][0], PLANE[k][1]);
    ctx.bezierCurveTo(7.5, -1.3, 9, -0.9, 9, 0);
    ctx.closePath();
  }

  function rounded(ctx, x, y, w, h, r) {
    ctx.beginPath();
    if (ctx.roundRect) {
      ctx.roundRect(x, y, w, h, r);
      return;
    }
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + h, r);
    ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r);
    ctx.arcTo(x, y, x + w, y, r);
    ctx.closePath();
  }

  /// How tall a line of Anton stands above and below the line it sits on, as parts of its size.
  var RISE = 1.1763, FALL = 0.3291;

  /// `sat` is a canvas holding the satellite picture, or null for the plain drawn map.
  /// `colours` gives each airline's colour by its number; `stars` is the game's fixed scatter of stars.
  function draw(ctx, p, sat, w, h, colours, player, stars) {
    var f = p.f, k;
    ctx.lineJoin = 'round';
    ctx.lineCap = 'butt';
    ctx.setLineDash([]);

    if (!p.flat) {
      ctx.beginPath();
      for (k = 0; k < stars.length; k++) {
        var sx = stars[k][0] * w, sy = stars[k][1] * h;
        if (Math.hypot(sx - p.cx, sy - p.cy) < p.r) continue;
        circle(ctx, sx, sy, 0.4 + stars[k][2] * 0.7);
      }
      ctx.fillStyle = 'rgba(255,255,255,0.45)';
      ctx.fill();
      var halo = ctx.createRadialGradient(p.cx, p.cy, 0, p.cx, p.cy, p.r * 1.08);
      halo.addColorStop(0, tint(INK.air, 0));
      halo.addColorStop(0.90, tint(INK.air, 0));
      halo.addColorStop(0.926, tint(INK.air, 0.45));
      halo.addColorStop(1, tint(INK.air, 0));
      ctx.beginPath();
      circle(ctx, p.cx, p.cy, p.r * 1.08);
      ctx.fillStyle = halo;
      ctx.fill();
    }

    if (sat) {
      ctx.drawImage(sat, 0, 0, w, h);
    } else {
      if (p.flat) {
        ctx.fillStyle = INK.seaFlat;
        ctx.fillRect(0, p.top, w, p.bottom - p.top);
      } else {
        var sea = ctx.createRadialGradient(p.cx - p.r * 0.16, p.cy - p.r * 0.24, 0, p.cx - p.r * 0.16, p.cy - p.r * 0.24, p.r * 1.5);
        sea.addColorStop(0, INK.seaMid);
        sea.addColorStop(1, INK.seaRim);
        ctx.beginPath();
        circle(ctx, p.cx, p.cy, p.r);
        ctx.fillStyle = sea;
        ctx.fill();
      }
      trace(ctx, f, p.land, true);
      ctx.fillStyle = INK.land;
      ctx.fill();
      trace(ctx, f, p.coast, false);
      ctx.strokeStyle = tint(INK.coast, 0.55);
      ctx.lineWidth = 0.7;
      ctx.stroke();
    }
    trace(ctx, f, p.borders, false);
    ctx.strokeStyle = 'rgba(255,255,255,' + (sat ? 0.26 : 0.16) + ')';
    ctx.lineWidth = 0.6;
    ctx.setLineDash([3, 2]);
    ctx.stroke();
    ctx.setLineDash([]);
    trace(ctx, f, p.grid, false);
    ctx.strokeStyle = 'rgba(255,255,255,0.06)';
    ctx.stroke();
    if (!sat) {
      ctx.fillStyle = tint('#02060C', 0.46);
      if (p.allNight) {
        ctx.beginPath();
        circle(ctx, p.cx, p.cy, p.r);
        ctx.fill();
      } else if (p.night.n > 0) {
        trace(ctx, f, [p.night], true);
        ctx.fill();
      }
      // first light: a warm line where night meets day
      trace(ctx, f, p.dawn, false);
      ctx.strokeStyle = tint(INK.dawn, 0.14);
      ctx.lineWidth = 8;
      ctx.stroke();
      ctx.strokeStyle = tint(INK.dawn, 0.6);
      ctx.lineWidth = 1.4;
      ctx.stroke();
    }
    if (!p.flat) {
      ctx.beginPath();
      circle(ctx, p.cx, p.cy, p.r);
      ctx.strokeStyle = 'rgba(255,255,255,0.22)';
      ctx.lineWidth = 1;
      ctx.stroke();
    }

    for (k = 0; k < p.routes.length; k++) {
      var lines = p.routes[k];
      var colour = colours[lines.carrier] || INK.sky;
      var mine = lines.carrier === player;
      trace(ctx, f, lines.flying, false);
      if (mine) {
        ctx.strokeStyle = tint(colour, 0.16);
        ctx.lineWidth = 5;
        ctx.lineCap = 'round';
        ctx.stroke();
        ctx.lineCap = 'butt';
      }
      ctx.strokeStyle = tint(colour, mine ? 0.95 : 0.5);
      ctx.lineWidth = mine ? 1.6 : 0.9;
      ctx.stroke();
      trace(ctx, f, lines.resting, false);
      ctx.strokeStyle = tint(colour, 0.5);
      ctx.lineWidth = 1;
      ctx.setLineDash([2, 4]);
      ctx.stroke();
      ctx.setLineDash([]);
    }

    // airports: lights where it is night, pale dots by day
    var d;
    ctx.beginPath();
    for (k = 0; k < p.dots.length; k++) { d = p.dots[k]; if (d.lit) circle(ctx, d.x, d.y, d.radius * 1.9); }
    ctx.fillStyle = tint(INK.lights, 0.13);
    ctx.fill();
    ctx.beginPath();
    for (k = 0; k < p.dots.length; k++) { d = p.dots[k]; if (d.lit) circle(ctx, d.x, d.y, d.radius * 0.72); }
    ctx.fillStyle = tint(INK.lights, 0.95);
    ctx.fill();
    ctx.beginPath();
    for (k = 0; k < p.dots.length; k++) { d = p.dots[k]; if (!d.lit) circle(ctx, d.x, d.y, d.radius * 0.72); }
    ctx.fillStyle = 'rgba(255,255,255,0.66)';
    ctx.fill();
    for (k = 0; k < p.rings.length; k++) {
      var ring = p.rings[k];
      ctx.beginPath();
      circle(ctx, ring.x, ring.y, 3.6);
      ctx.fillStyle = INK.deep;
      ctx.fill();
      ctx.strokeStyle = colours[ring.carrier] || INK.sky;
      ctx.lineWidth = 1.8;
      ctx.stroke();
    }
    for (k = 0; k < p.hubs.length; k++) {
      var hub = p.hubs[k];
      var own = hub.carrier === player;
      ctx.beginPath();
      circle(ctx, hub.x, hub.y, own ? 5.5 : 3.6);
      ctx.fillStyle = colours[hub.carrier] || INK.sky;
      ctx.fill();
      ctx.strokeStyle = own ? '#FFFFFF' : INK.deep;
      ctx.lineWidth = own ? 2 : 1;
      ctx.stroke();
    }
    if (p.pinned) {
      ctx.beginPath();
      circle(ctx, p.pinned.x, p.pinned.y, 11);
      ctx.strokeStyle = INK.dawn;
      ctx.lineWidth = 2;
      ctx.stroke();
    }
    var small = 12 * 0.82, large = 14 * 0.82, label;
    ctx.textAlign = 'left';
    ctx.textBaseline = 'alphabetic';
    ctx.font = small + 'px Anton, sans-serif';
    ctx.fillStyle = tint('#C6D2E1', 0.85);
    for (k = 0; k < p.labels.length; k++) {
      label = p.labels[k];
      if (!label.strong) ctx.fillText(label.text, label.x + 6, label.y - 8 + small * (RISE - FALL) / 2);
    }

    trace(ctx, f, p.course, false);
    ctx.strokeStyle = INK.dawn;
    ctx.lineWidth = 2;
    ctx.setLineDash([5, 4]);
    ctx.stroke();
    ctx.setLineDash([]);
    for (k = 0; k < p.planes.length; k++) {
      var a = p.planes[k];
      var scale = a.size * 0.78;
      if (a.picked) {
        ctx.beginPath();
        circle(ctx, a.x, a.y, 15);
        ctx.strokeStyle = INK.dawn;
        ctx.lineWidth = 2;
        ctx.stroke();
      }
      ctx.save();
      ctx.translate(a.x, a.y);
      ctx.rotate(a.heading);
      ctx.scale(scale, scale);
      plane(ctx);
      ctx.restore();
      ctx.fillStyle = a.picked ? INK.dawn : (colours[a.carrier] || INK.sky);
      ctx.fill();
      ctx.strokeStyle = INK.deep;
      ctx.lineWidth = 0.9;
      ctx.stroke();
    }

    // the names of the airline's own airports go on last, each on a dark slip so it can be read
    ctx.font = large + 'px Anton, sans-serif';
    var tall = large * (RISE + FALL);
    for (k = 0; k < p.labels.length; k++) {
      label = p.labels[k];
      if (!label.strong) continue;
      var wide = ctx.measureText(label.text).width;
      rounded(ctx, label.x + 7, label.y - 9 - tall / 2, wide + 9, tall + 2, 4);
      ctx.fillStyle = tint(INK.deep, 0.72);
      ctx.fill();
      ctx.fillStyle = '#FFFFFF';
      ctx.fillText(label.text, label.x + 11.5, label.y - 8 + large * (RISE - FALL) / 2);
    }
  }

  root.RedeyeMap = { read: read, draw: draw, tint: tint };
})(typeof window !== 'undefined' ? window : globalThis);
