// Where airlines are kept between visits: this browser's own storage, on this device. Nothing is sent
// anywhere. If the browser won't let the page keep things, they are held until the tab closes instead.
(function (root) {
  'use strict';

  var held = {};
  var real = null;
  try {
    var probe = '__redeye_probe__';
    root.localStorage.setItem(probe, '1');
    root.localStorage.removeItem(probe);
    real = root.localStorage;
  } catch (err) {
    real = null;
  }

  var Store = {
    /// False when the browser refuses to keep anything, so the start screen can say so.
    lasting: real != null,

    get: function (key) {
      if (real) {
        try { return real.getItem(key); } catch (err) { return null; }
      }
      return Object.prototype.hasOwnProperty.call(held, key) ? held[key] : null;
    },

    /// Returns false when the thing could not be kept (the browser's storage is full, say).
    set: function (key, value) {
      if (real) {
        try {
          real.setItem(key, value);
          return true;
        } catch (err) {
          return false;
        }
      }
      held[key] = value;
      return true;
    },

    remove: function (key) {
      if (real) {
        try { real.removeItem(key); } catch (err) { /* nothing to do */ }
      }
      delete held[key];
    },

    keys: function (prefix) {
      var out = [], i;
      if (real) {
        try {
          for (i = 0; i < real.length; i++) {
            var key = real.key(i);
            if (key && key.indexOf(prefix) === 0) out.push(key);
          }
        } catch (err) { /* nothing to list */ }
        return out;
      }
      for (var k in held) if (k.indexOf(prefix) === 0) out.push(k);
      return out;
    }
  };

  root.Store = Store;
})(window);
