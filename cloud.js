// Keeps airlines with the player's Claude account as well as in the browser, when the page is opened from
// Claude by someone signed in. Each player's airlines go in a place only they can read. This is an extra:
// if the account store is not there, or will not take a write, the game carries on with the browser alone.
(function (root) {
  'use strict';

  /// A saved airline is cut into pieces this long, since one stored document may not be much larger.
  var PIECE = 180000;
  var MOST = 12;

  var Cloud = {
    /// The account store answered, and this player has a private place in it.
    on: false,
    /// Something has been read from it or written to it, so it is known to work.
    proven: false,
    /// The first look is still out.
    looking: false,
    box: null,
    sent: {},
    sentStamp: {},
    sentAt: {},
    busy: {}
  };

  function parse(text) {
    try { return JSON.parse(text); } catch (err) { return null; }
  }

  function localInfo(id) {
    var info = parse(Store.get('redeye.info.' + id) || 'null');
    return info && info.id === id && typeof info.savedAt === 'number' ? info : null;
  }

  function soundInfo(info, id) {
    return info && typeof info === 'object' && info.id === id && typeof info.name === 'string' && typeof info.line === 'string' &&
      typeof info.savedAt === 'number' && info.badge && typeof info.badge === 'object' && Array.isArray(info.badge.colours);
  }

  /// Takes what the account holds. Airlines that are newer there than here, or not here at all, are copied
  /// into the browser. Returns true if anything in the browser changed.
  function take(snap, openID) {
    var heads = {}, parts = {}, changed = false;
    (snap.docs || []).forEach(function (doc) {
      var d = doc.exists ? doc.data() : null;
      if (!d) return;
      if (d.kind === 'head') heads[doc.id] = d; else if (d.kind === 'part') parts[doc.id] = d;
    });
    Object.keys(heads).forEach(function (id) {
      var head = heads[id];
      if (!soundInfo(head.info, id) || typeof head.parts !== 'number' || head.parts < 1 || head.parts > MOST) return;
      var text = '';
      for (var i = 0; i < head.parts; i++) {
        var part = parts[id + '_p' + i];
        if (!part || part.rev !== head.rev || typeof part.text !== 'string') return;
        text += part.text;
      }
      Cloud.sent[id] = head.info.savedAt;
      Cloud.proven = true;
      if (id === openID) return;
      var here = localInfo(id);
      if (!here || here.savedAt < head.info.savedAt - 1) {
        if (Store.set('redeye.game.' + id, text)) {
          Store.set('redeye.info.' + id, JSON.stringify(head.info));
          changed = true;
        }
      }
    });
    // airlines the account has never seen, or holds an older copy of, go up to it: but only on the store's
    // own answer, never on a remembered copy of an earlier one
    if (!snap.metadata || snap.metadata.fromCache !== true) {
      Store.keys('redeye.info.').forEach(function (key) {
        var info = parse(Store.get(key) || 'null');
        if (!info || !info.id) return;
        var head = heads[info.id];
        if (!head || !head.info || head.info.savedAt < info.savedAt - 1) send(info.id);
      });
    }
    return changed;
  }

  /// Writes one airline to the account, a piece at a time and then the note that ties the pieces together.
  function send(id) {
    if (!Cloud.on || !Cloud.box || Cloud.busy[id]) return;
    var text = Store.get('redeye.game.' + id), info = localInfo(id);
    if (!text || !info) return;
    if (Cloud.sent[id] != null && info.savedAt <= Cloud.sent[id]) return;
    var pieces = [];
    for (var i = 0; i < text.length; i += PIECE) pieces.push(text.slice(i, i + PIECE));
    if (pieces.length > MOST) return;
    var rev = Math.round(info.savedAt * 1000) + '-' + Math.random().toString(36).slice(2, 8);
    Cloud.busy[id] = true;
    Cloud.sentAt[id] = Date.now();
    var chain = Promise.resolve();
    pieces.forEach(function (piece, n) {
      chain = chain.then(function () { return Cloud.box.doc(id + '_p' + n).set({ kind: 'part', rev: rev, text: piece }); });
    });
    chain.then(function () {
      return Cloud.box.doc(id).set({ kind: 'head', rev: rev, parts: pieces.length, info: info });
    }).then(function () {
      Cloud.sent[id] = info.savedAt;
      Cloud.proven = true;
      Cloud.busy[id] = false;
    }).catch(function (err) {
      Cloud.busy[id] = false;
      // a passing fault is tried again at the next save; anything else means this player cannot keep
      // airlines with the account, and the browser alone goes on keeping them
      if (!err || err.code !== 'unavailable') Cloud.on = false;
    });
  }

  /// Called whenever the game saves. The account copy is written only when something in the airline has
  /// really changed, and not more than once a minute unless the player is leaving.
  Cloud.saved = function (id, stamp, leaving) {
    if (!Cloud.on || !id) return;
    if (Cloud.sentStamp[id] === stamp) return;
    if (!leaving && Cloud.sentAt[id] && Date.now() - Cloud.sentAt[id] < 60000) return;
    if (Cloud.busy[id]) return;
    Cloud.sentStamp[id] = stamp;
    send(id);
  };

  Cloud.remove = function (id) {
    delete Cloud.sent[id];
    delete Cloud.sentStamp[id];
    if (!Cloud.on || !Cloud.box) return;
    var chain = Cloud.box.doc(id).delete();
    for (var i = 0; i < MOST; i++) {
      (function (n) { chain = chain.then(function () { return Cloud.box.doc(id + '_p' + n).delete(); }); })(i);
    }
    chain.catch(function () { /* it stays in the account; nothing more can be done from here */ });
  };

  /// Looks for the account store once the page is up. `changed` is called when the start screen should be
  /// drawn again; `openID` says which airline, if any, is being played and must not be replaced.
  Cloud.start = function (changed, openID) {
    if (!root.claude || typeof root.claude.use !== 'function') return;
    Cloud.looking = true;
    var done = false;
    function finish() {
      if (done) return;
      done = true;
      Cloud.looking = false;
      changed();
    }
    // the look is given ten seconds before the start screen stops waiting for it; a late answer still counts
    setTimeout(finish, 10000);
    Promise.all([root.claude.use('db'), root.claude.use('user')]).then(function (got) {
      var db = got[0], user = got[1];
      if (!db || !user || typeof user.id !== 'function') return null;
      return Promise.resolve(user.id()).then(function (me) {
        if (!me) return null;
        Cloud.box = db.collection('data/users/' + me);
        return Cloud.box.get();
      });
    }).then(function (snap) {
      if (snap) {
        Cloud.on = true;
        take(snap, openID());
      }
      done = false;
      finish();
    }).catch(function () {
      Cloud.on = false;
      finish();
    });
  };

  root.Cloud = Cloud;
})(window);
