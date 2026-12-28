// Loads the game itself. The rules, the map's geometry, the satellite picture and the aircraft drawing are
// the iPhone app's own Swift, built for the browser as redeye.wasm. This file starts it and passes things
// in and out; nothing about the game is decided here.
(function (root) {
  'use strict';

  // The Swift runtime expects a small operating system underneath it. The game never opens a file or a
  // socket, so nearly all of it can answer "not available"; the clock, random numbers and printed
  // messages are the parts that are real.
  function system(memory) {
    var view = function () { return new DataView(memory().buffer); };
    var printed = '';
    var none = function () { return 52; };
    var names = ['fd_advise', 'fd_allocate', 'fd_datasync', 'fd_fdstat_set_flags', 'fd_fdstat_set_rights', 'fd_filestat_get',
      'fd_filestat_set_size', 'fd_filestat_set_times', 'fd_pread', 'fd_pwrite', 'fd_readdir', 'fd_renumber', 'fd_seek', 'fd_sync',
      'fd_tell', 'path_create_directory', 'path_filestat_get', 'path_filestat_set_times', 'path_link', 'path_open', 'path_readlink',
      'path_remove_directory', 'path_rename', 'path_symlink', 'path_unlink_file', 'poll_oneoff', 'proc_raise', 'sock_recv',
      'sock_send', 'sock_shutdown'];
    var sys = {};
    names.forEach(function (n) { sys[n] = none; });
    sys.args_sizes_get = sys.environ_sizes_get = function (count, size) {
      view().setUint32(count, 0, true);
      view().setUint32(size, 0, true);
      return 0;
    };
    sys.args_get = sys.environ_get = function () { return 0; };
    // a 64-bit number, written as its two halves so that older browsers can do it too
    function put64(at, value) {
      var high = Math.floor(value / 4294967296);
      var v = view();
      v.setUint32(at, value - high * 4294967296, true);
      v.setUint32(at + 4, high, true);
    }
    sys.clock_res_get = function (id, at) {
      put64(at, 1000000);
      return 0;
    };
    sys.clock_time_get = function (id, precision, at) {
      var ms = id === 0 ? Date.now() : (typeof performance !== 'undefined' ? performance.now() : Date.now());
      put64(at, Math.floor(ms / 1000) * 1e9 + Math.round((ms % 1000) * 1e6));
      return 0;
    };
    sys.fd_write = function (fd, iovs, count, written) {
      var v = view(), total = 0;
      for (var i = 0; i < count; i++) {
        var at = v.getUint32(iovs + i * 8, true), n = v.getUint32(iovs + i * 8 + 4, true);
        printed += new TextDecoder().decode(new Uint8Array(memory().buffer, at, n).slice());
        total += n;
      }
      var cut = printed.lastIndexOf('\n');
      if (cut >= 0) {
        console.log('[game] ' + printed.slice(0, cut));
        printed = printed.slice(cut + 1);
      }
      v.setUint32(written, total, true);
      return 0;
    };
    sys.fd_read = function (fd, iovs, count, read) {
      view().setUint32(read, 0, true);
      return 0;
    };
    sys.fd_close = function () { return 0; };
    sys.fd_fdstat_get = function (fd, at) {
      if (fd > 2) return 8;
      var v = view();
      v.setUint8(at, 2);
      v.setUint16(at + 2, 0, true);
      put64(at + 8, 0);
      put64(at + 16, 0);
      return 0;
    };
    sys.fd_prestat_get = function () { return 8; };
    sys.fd_prestat_dir_name = function () { return 28; };
    sys.random_get = function (at, n) {
      var bytes = new Uint8Array(memory().buffer, at, n);
      if (root.crypto && root.crypto.getRandomValues) {
        for (var i = 0; i < n; i += 65536) root.crypto.getRandomValues(bytes.subarray(i, Math.min(n, i + 65536)));
      } else {
        for (var j = 0; j < n; j++) bytes[j] = Math.floor(Math.random() * 256);
      }
      return 0;
    };
    sys.sched_yield = function () { return 0; };
    sys.proc_exit = function (code) { throw new Error('The game stopped (' + code + ').'); };
    return sys;
  }

  function Engine(instance) {
    this.ex = instance.exports;
    this.enc = new TextEncoder();
    this.dec = new TextDecoder();
  }

  Engine.prototype.bytes = function () { return new Uint8Array(this.ex.memory.buffer); };

  /// Copies bytes into the game's memory and returns where they went. The caller frees it.
  Engine.prototype.give = function (data) {
    var at = this.ex.rd_alloc(data.length);
    this.bytes().set(data, at);
    return at;
  };

  Engine.prototype.text = function (n) {
    if (n <= 0) return '';
    var at = this.ex.rd_out();
    return this.dec.decode(new Uint8Array(this.ex.memory.buffer, at, n).slice());
  };

  /// Asks the game something, or tells it to do something, and gets its answer back.
  Engine.prototype.call = function (ask) {
    var data = this.enc.encode(JSON.stringify(ask));
    var at = this.give(data);
    var n = this.ex.rd_call(at, data.length);
    this.ex.rd_free(at);
    return JSON.parse(this.text(n));
  };

  Engine.prototype.boot = function (airports, coarse, fine) {
    var a = this.give(airports), c = this.give(coarse), f = this.give(fine);
    var count = this.ex.rd_boot(a, airports.length, c, coarse.length, f, fine.length);
    this.ex.rd_free(a);
    this.ex.rd_free(c);
    this.ex.rd_free(f);
    return count;
  };

  /// One of the two pictures of the whole world, four bytes a dot. 0 is day, 1 is night.
  Engine.prototype.texture = function (which, rgba, w, h) {
    var at = this.give(rgba);
    this.ex.rd_texture(which, at, w, h);
    this.ex.rd_free(at);
  };

  function picture(engine, count) {
    if (count <= 0) return null;
    var names = engine.text(engine.ex.rd_out_len());
    return {
      f: new Float32Array(engine.ex.memory.buffer, engine.ex.rd_floats(), count),
      names: names ? names.split('\n') : []
    };
  }

  /// The map for one position, as the run of numbers map.js draws from.
  Engine.prototype.map = function (c, w, h, shapes) {
    return picture(this, this.ex.rd_map(c.lat, c.lon, c.zoom, w, h, c.flat ? 1 : 0, c.only == null ? -1 : c.only, c.size, shapes ? 1 : 0));
  };

  Engine.prototype.hero = function (lat, lon, zoom, w, h, shapes) {
    return picture(this, this.ex.rd_hero(lat, lon, zoom, w, h, shapes ? 1 : 0));
  };

  /// The satellite layer. Gives back the dots when a new picture was painted, "same" when the last one
  /// still stands, and null when the world pictures have not arrived yet.
  Engine.prototype.sat = function (lat, lon, zoom, w, h, flat, scale, time) {
    var made = this.ex.rd_sat(lat, lon, zoom, w, h, flat ? 1 : 0, scale, time);
    if (made < 0) return null;
    if (made === 0) return 'same';
    var pw = this.ex.rd_sat_w(), ph = this.ex.rd_sat_h();
    return { w: pw, h: ph, dots: new Uint8ClampedArray(this.ex.memory.buffer, this.ex.rd_sat_ptr(), pw * ph * 4) };
  };

  Engine.prototype.pick = function (x, y, c, w, h) {
    return this.ex.rd_pick(x, y, c.lat, c.lon, c.zoom, w, h, c.flat ? 1 : 0, c.only == null ? -1 : c.only, c.size);
  };

  Engine.prototype.turn = function (c, w, h, what) {
    return this.ex.rd_turn(c.lat, c.lon, c.zoom, w, h, c.flat ? 1 : 0, what);
  };

  Engine.prototype.sunLon = function (time) { return this.ex.rd_sun_lon(time); };

  /// The whole game as text, for keeping.
  Engine.prototype.dump = function () { return this.text(this.ex.rd_dump()); };

  Engine.prototype.load = function (text) {
    var data = this.enc.encode(text);
    var at = this.give(data);
    var ok = this.ex.rd_load(at, data.length);
    this.ex.rd_free(at);
    return ok === 1;
  };

  /// Starts the game from the bytes of redeye.wasm (or a fetch of it).
  function start(source) {
    var memory = null;
    var imports = { wasi_snapshot_preview1: system(function () { return memory; }) };
    var made;
    if (typeof Response !== 'undefined' && source instanceof Response) {
      made = WebAssembly.instantiateStreaming ? WebAssembly.instantiateStreaming(source.clone(), imports).catch(function () {
        return source.arrayBuffer().then(function (b) { return WebAssembly.instantiate(b, imports); });
      }) : source.arrayBuffer().then(function (b) { return WebAssembly.instantiate(b, imports); });
    } else {
      made = WebAssembly.instantiate(source, imports);
    }
    return made.then(function (result) {
      var instance = result.instance || result;
      memory = instance.exports.memory;
      instance.exports._initialize();
      return new Engine(instance);
    });
  }

  root.RedeyeEngine = { start: start };
})(typeof window !== 'undefined' ? window : globalThis);
