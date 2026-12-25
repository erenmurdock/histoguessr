/* Home page (A12.4b): the year board turns to the next year every 2.6 s; only
   the flaps whose digit changes turn. No request, no cookie, no storage.
   With reduced motion the board stands still. */
(function (root) {
  'use strict';

  var YEARS = ['1930', '1989', '1862', '1905', '1973'];
  var EVERY_MS = 2600;
  var TURN_MS = 300;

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

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { YEARS: YEARS, EVERY_MS: EVERY_MS, changed: changed, start: start };
  } else {
    start(root.document, root);
  }
})(typeof window !== 'undefined' ? window : this);
