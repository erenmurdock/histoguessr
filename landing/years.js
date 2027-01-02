/* Home page (A12.4b): the year board turns to the next year every 2.6 s; only
   the flaps whose digit changes turn. With reduced motion it stands still.
   Film strip (R1): adds the photos the HTML does not carry, the ones in view
   at once, then one every two seconds for the next two frames to the right,
   so a photo is there before its frame comes in. A photo is added to all of
   its frames together: the end of the loop must look like its start. No
   fetch, no cookie, no storage. */
(function (root) {
  'use strict';

  var YEARS = ['1930', '1989', '1862', '1905', '1973'];
  var EVERY_MS = 2600;
  var TURN_MS = 300;
  var LOOK_MS = 2000;
  var AHEAD = 2;

  /* Positions whose digit differs between two years of equal length. */
  function changed(from, to) {
    var out = [];
    for (var i = 0; i < to.length; i++) {
      if (from[i] !== to[i]) out.push(i);
    }
    return out;
  }

  function start(doc, win) {
    var board = doc.getElementById('years');
    if (!board) return;
    var still = win.matchMedia('(prefers-reduced-motion: reduce)');
    var flaps = board.querySelectorAll('.flap');
    var at = 0;
    win.setInterval(function () {
      if (still.matches || doc.hidden) return;
      var next = (at + 1) % YEARS.length;
      changed(YEARS[at], YEARS[next]).forEach(function (i) {
        flaps[i].firstElementChild.textContent = YEARS[next][i];
        if (flaps[i].animate) {
          flaps[i].animate(
            [{ transform: 'rotateX(-88deg)' }, { transform: 'none' }],
            { duration: TURN_MS, easing: 'ease-out' }
          );
        }
      });
      at = next;
    }, EVERY_MS);
  }

  /* Names to load now: every photo in view, or (none missing there, [ahead]
     given) the nearest one of the next [ahead] frames on the right. */
  function wanted(frames, width, loaded, ahead) {
    var visible = [];
    var next = null;
    frames.forEach(function (f) {
      if (loaded[f.name] || f.right <= 0) return;
      if (f.left < width) {
        if (visible.indexOf(f.name) < 0) visible.push(f.name);
      } else if (f.left < width + ahead * (f.right - f.left)) {
        if (!next || f.left < next.left) next = f;
      }
    });
    return visible.length ? visible : next ? [next.name] : [];
  }

  function startStrip(doc, win) {
    var first = doc.querySelector('.fh-photo img');
    if (!first) return;
    var still = win.matchMedia('(prefers-reduced-motion: reduce)');
    var photos = Array.prototype.slice.call(doc.querySelectorAll('.fh-photo'));
    var loaded = {};

    function add(name) {
      loaded[name] = true;
      photos.forEach(function (box) {
        if (box.getAttribute('data-photo') !== name || box.firstElementChild) return;
        var img = doc.createElement('img');
        img.alt = '';
        img.decoding = 'async';
        img.width = 800;
        img.height = 533;
        img.sizes = first.sizes;
        img.srcset = 'home/' + name + '-800.webp 800w, home/' + name + '-1600.webp 1600w';
        img.src = 'home/' + name + '-800.webp';
        box.appendChild(img);
      });
    }

    function look(ahead) {
      var frames = photos.map(function (box) {
        var r = box.getBoundingClientRect();
        return { name: box.getAttribute('data-photo'), left: r.left, right: r.right };
      });
      wanted(frames, win.innerWidth, loaded, ahead).forEach(add);
    }

    look(0);
    win.addEventListener('resize', function () { look(0); });
    win.setInterval(function () {
      if (!doc.hidden) look(still.matches ? 0 : AHEAD);
    }, LOOK_MS);
  }

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { YEARS: YEARS, EVERY_MS: EVERY_MS, changed: changed, start: start, wanted: wanted, startStrip: startStrip };
  } else {
    start(root.document, root);
    startStrip(root.document, root);
  }
})(typeof window !== 'undefined' ? window : this);
