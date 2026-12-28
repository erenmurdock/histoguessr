/* PastPin home page (A12.4a): the one-photo mini game and the daily countdown.
 *
 * Runs entirely in the browser: no request to a server, no cookie, no storage.
 * Served from our own domain (CSP script-src 'self'); no library.
 * The pure part ("core") is exported for the offline tests
 * (landing/tests/test_home_js.py runs it with Node).
 */
(function () {
  'use strict';

  // ---- pure core ---------------------------------------------------------

  var CURRENT_YEAR = 2026; // the game's scoring constant (CLAUDE.md, Puanlama)
  var MAX_POINTS = 5000;
  var ACTION_LOCK_MS = 600;
  var DAY = 86400;
  var ISTANBUL_OFFSET = 3 * 3600; // Turkey has kept UTC+3 all year since 2016

  /** k of the game's year score (A3.5): max(12, (2026 - year) * 0.10). */
  function scoreK(year) {
    return Math.max(12, (CURRENT_YEAR - year) * 0.10);
  }

  /** The game's year score for a one-year answer, with x = diff / k:
   *  round(5000 * e^(-(x * sqrt(x)))). */
  function roundScore(answer, guess) {
    var diff = Math.abs(guess - answer);
    var x = diff / scoreK(answer);
    return Math.round(MAX_POINTS * Math.exp(-(x * Math.sqrt(x))));
  }

  function verdict(diff) {
    if (diff === 0) return 'Tam isabet!';
    if (diff <= 3) return 'Çok yaklaştın!';
    if (diff <= 12) return 'Fena değil.';
    return 'Zor kareydi. Oyunda ipuçların da var.';
  }

  function diffText(diff) {
    return diff === 0 ? 'Fark yok' : diff + ' yıl fark';
  }

  /** 1839 -> "1.839" (Turkish thousands separator). */
  function formatThousands(n) {
    return String(n).replace(/\B(?=(\d{3})+$)/g, '.');
  }

  /** Right after the result shows, its actions ignore clicks and Enter
   *  (a double click on "Tahmin et" must not leave the page). */
  function actionsLocked(shownAt, now) {
    return shownAt !== null && now - shownAt < ACTION_LOCK_MS;
  }

  var istanbulFormat = null;

  /** Seconds since 00:00 in Istanbul at [ms] (Unix ms). Without the time
   *  zone data in Intl (or with useIntl false) it falls back to UTC+3. */
  function istanbulSecondsOfDay(ms, useIntl) {
    if (useIntl !== false && typeof Intl === 'object') {
      try {
        if (!istanbulFormat) {
          istanbulFormat = new Intl.DateTimeFormat('en-GB', {
            timeZone: 'Europe/Istanbul',
            hourCycle: 'h23',
            hour: '2-digit',
            minute: '2-digit',
            second: '2-digit'
          });
        }
        var h = 0, m = 0, s = 0;
        istanbulFormat.formatToParts(new Date(ms)).forEach(function (p) {
          if (p.type === 'hour') h = Number(p.value) % 24;
          else if (p.type === 'minute') m = Number(p.value);
          else if (p.type === 'second') s = Number(p.value);
        });
        return h * 3600 + m * 60 + s;
      } catch (e) {
        istanbulFormat = null;
      }
    }
    var t = Math.floor(ms / 1000) + ISTANBUL_OFFSET;
    return ((t % DAY) + DAY) % DAY;
  }

  /** Whole seconds until the next 00:00 in Istanbul (1..86400). */
  function secondsToIstanbulMidnight(ms, useIntl) {
    return DAY - istanbulSecondsOfDay(ms, useIntl);
  }

  function pad2(n) {
    return (n < 10 ? '0' : '') + n;
  }

  /** 34875 -> "09:41:15". */
  function formatCountdown(seconds) {
    var h = Math.floor(seconds / 3600);
    var m = Math.floor((seconds % 3600) / 60);
    return pad2(h) + ':' + pad2(m) + ':' + pad2(seconds % 60);
  }

  /** What a screen reader hears (minutes only; no live region). */
  function countdownLabel(seconds) {
    var h = Math.floor(seconds / 3600);
    var m = Math.floor((seconds % 3600) / 60);
    var parts = [];
    if (h > 0) parts.push(h + ' saat');
    if (m > 0 || h === 0) parts.push(m + ' dakika');
    return 'Sonraki oyuna ' + parts.join(' ') + ' kaldı';
  }

  /** Loads and decodes [url] with [ImageCtor]; rejects on error or after
   *  [timeoutMs]. The shown photo is swapped only after this resolves, so the
   *  frame never goes blank. */
  function loadPhoto(ImageCtor, url, timeoutMs, setTimer) {
    return new Promise(function (resolve, reject) {
      var done = false;
      var finish = function (ok, value) {
        if (done) return;
        done = true;
        (ok ? resolve : reject)(value);
      };
      var img = new ImageCtor();
      (setTimer || setTimeout)(function () {
        finish(false, new Error('timeout'));
      }, timeoutMs);
      img.src = url;
      var decoding = typeof img.decode === 'function'
        ? img.decode()
        : new Promise(function (res, rej) {
          img.onload = res;
          img.onerror = rej;
        });
      decoding.then(function () {
        finish(true, img);
      }, function (e) {
        finish(false, e || new Error('decode'));
      });
    });
  }

  var core = {
    scoreK: scoreK,
    roundScore: roundScore,
    verdict: verdict,
    diffText: diffText,
    formatThousands: formatThousands,
    actionsLocked: actionsLocked,
    istanbulSecondsOfDay: istanbulSecondsOfDay,
    secondsToIstanbulMidnight: secondsToIstanbulMidnight,
    formatCountdown: formatCountdown,
    countdownLabel: countdownLabel,
    loadPhoto: loadPhoto,
    ACTION_LOCK_MS: ACTION_LOCK_MS
  };

  if (typeof module === 'object' && module.exports) {
    module.exports = core;
  }
  if (typeof document === 'undefined') return;

  // ---- page --------------------------------------------------------------

  // These three photos never enter the game pool (their answers are here).
  var SHOTS = [
    {
      small: 'home/ny-800.webp',
      large: 'home/ny-1600.webp',
      alt: 'Kalabalık bir caddede sarı taksi ve motosikletli polis',
      year: 1973,
      title: 'New York · 1973',
      hint: 'Arabalara, kıyafetlere, tabelalara bak. ',
      credit: 'Fotoğraf: Dan McCoy, EPA / NARA · Kamu malı'
    },
    {
      small: 'home/sidney-800.webp',
      large: 'home/sidney-1600.webp',
      alt: 'Yapımı süren çelik kemer köprü ve önünde vapurlar',
      year: 1930,
      title: 'Sidney Limanı · 1930',
      hint: 'Köprüye ve gemilere bak. ',
      credit: 'Köprü yapılırken, 1 Ekim 1930 · Kamu malı'
    }
  ];
  var START_YEAR = 1950;
  var PHONE_PHOTO = '(max-width: 899px)'; // same as the <source media>
  var PHOTO_TIMEOUT_MS = 15000;

  var root = document.documentElement;
  root.classList.add('js-ready');

  var reduceMotion = window.matchMedia
    ? window.matchMedia('(prefers-reduced-motion: reduce)')
    : { matches: false };

  function $(id) {
    return document.getElementById(id);
  }

  function now() {
    return window.performance && performance.now ? performance.now() : Date.now();
  }

  /** Writes [text] into a row of flaps; only the digits that change turn
   *  (rotateX -88deg -> 0, 220 ms, like the game's FlapNumber). */
  function setFlaps(flaps, text) {
    for (var i = 0; i < flaps.length && i < text.length; i++) {
      var face = flaps[i].firstElementChild;
      if (face.textContent === text[i]) continue;
      face.textContent = text[i];
      if (reduceMotion.matches || typeof flaps[i].animate !== 'function') continue;
      if (flaps[i]._turn) flaps[i]._turn.cancel();
      flaps[i]._turn = flaps[i].animate(
        [{ transform: 'rotateX(-88deg)' }, { transform: 'rotateX(0deg)' }],
        { duration: 220, easing: 'ease-out' }
      );
    }
  }

  function develop(img) {
    if (reduceMotion.matches || typeof img.animate !== 'function') return;
    img.animate(
      [{ filter: 'brightness(0) contrast(0.4)' }, { filter: 'none' }],
      { duration: 700, easing: 'ease-out' }
    );
  }

  // ---- mini game ---------------------------------------------------------

  function setupGame() {
    var form = $('play-form');
    if (!form) return;
    var img = $('play-img');
    var source = $('play-source');
    var input = $('year-input');
    var flapsBox = $('year-flaps');
    var flaps = flapsBox.querySelectorAll('.flap');
    var guessBox = $('play-guess');
    var resultBox = $('play-result');
    var verdictEl = $('result-verdict');
    var more = $('play-more');
    var real = $('play-real');
    var errorEl = $('result-error');
    var status = $('play-status');
    var card = $('answer-card');

    var state = { i: 0, year: START_YEAR, done: false, shownAt: null, loading: false };

    function showYear(year, label) {
      setFlaps(flaps, String(year));
      flapsBox.setAttribute('aria-label', label + ': ' + year);
    }

    function onSlide() {
      state.year = Number(input.value);
      input.setAttribute('aria-valuetext', String(state.year));
      showYear(state.year, 'Tahminin');
    }

    function guess(event) {
      event.preventDefault();
      if (state.done) return;
      var shot = SHOTS[state.i];
      var diff = Math.abs(state.year - shot.year);
      var points = roundScore(shot.year, state.year);
      state.done = true;

      $('panel-title').textContent = 'Doğru yıl';
      $('panel-side').textContent = 'Sen ' + state.year + ' dedin';
      showYear(shot.year, 'Doğru yıl');
      verdictEl.textContent = verdict(diff);
      $('result-diff').textContent = diffText(diff);
      $('result-score').textContent = formatThousands(points) + ' / 5.000 puan';
      $('score-bar').style.setProperty('--score', Math.max(1, points / 50) + '%');
      $('answer-title').textContent = shot.title;
      $('answer-credit').textContent = shot.credit;
      errorEl.hidden = true;
      more.hidden = state.i >= SHOTS.length - 1;
      guessBox.hidden = true;
      resultBox.hidden = false;
      card.hidden = false;
      status.textContent = verdict(diff) + ' ' + diffText(diff) + ', ' +
        formatThousands(points) + ' / 5.000 puan. Doğru cevap: ' + shot.title + '.';

      state.shownAt = now();
      // Focus the result title, not "Gerçek oyuna geç" (a second click or
      // Enter would leave the page before the result is read).
      verdictEl.focus({ preventScroll: true });
      var actions = resultBox.querySelector('.result-actions');
      var box = resultBox.getBoundingClientRect();
      var end = actions.getBoundingClientRect();
      var viewport = window.innerHeight || root.clientHeight;
      if (box.top < 0 || end.bottom > viewport) {
        resultBox.scrollIntoView({ block: 'nearest' });
      }
    }

    function guardAction(event) {
      if (actionsLocked(state.shownAt, now())) {
        event.preventDefault();
        event.stopImmediatePropagation();
        return true;
      }
      return false;
    }

    function nextPhoto(event) {
      if (guardAction(event) || state.loading) return;
      var next = SHOTS[state.i + 1];
      if (!next) return;
      state.loading = true;
      more.textContent = 'Yükleniyor';
      more.setAttribute('aria-disabled', 'true');
      var phone = window.matchMedia && window.matchMedia(PHONE_PHOTO).matches;
      loadPhoto(window.Image, phone ? next.small : next.large, PHOTO_TIMEOUT_MS)
        .then(function () {
          state.loading = false;
          state.i += 1;
          state.done = false;
          state.shownAt = null;
          source.srcset = next.small;
          img.src = next.large;
          img.alt = next.alt;
          $('play-hint').textContent = next.hint;
          develop(img);
          card.hidden = true;
          resultBox.hidden = true;
          guessBox.hidden = false;
          more.hidden = true;
          more.textContent = 'Bir fotoğraf daha';
          more.removeAttribute('aria-disabled');
          $('panel-title').textContent = 'Tahminin';
          $('panel-side').textContent = 'Ne zaman?';
          state.year = START_YEAR;
          input.value = String(START_YEAR);
          input.setAttribute('aria-valuetext', String(START_YEAR));
          showYear(START_YEAR, 'Tahminin');
          status.textContent = 'Yeni fotoğraf. Yılı tahmin et.';
          input.focus();
        }, function () {
          state.loading = false;
          more.hidden = true;
          more.textContent = 'Bir fotoğraf daha';
          more.removeAttribute('aria-disabled');
          errorEl.hidden = false;
          status.textContent = 'Fotoğraf yüklenemedi.';
          real.focus();
        });
    }

    input.addEventListener('input', onSlide);
    input.addEventListener('change', onSlide);
    form.addEventListener('submit', guess);
    real.addEventListener('click', guardAction);
    more.addEventListener('click', nextPhoto);
    // A page restored from the back/forward cache keeps its state; the
    // slider may carry a restored value, so read it once.
    onSlide();
  }

  // ---- countdown ---------------------------------------------------------

  function setupCountdown() {
    var box = $('countdown');
    if (!box) return;
    var flaps = box.querySelectorAll('.flap');
    var lastLabel = '';

    function tick() {
      var left = secondsToIstanbulMidnight(Date.now());
      setFlaps(flaps, formatCountdown(left).replace(/:/g, ''));
      var label = countdownLabel(left);
      if (label !== lastLabel) {
        box.setAttribute('aria-label', label);
        lastLabel = label;
      }
      setTimeout(tick, 1000 - (Date.now() % 1000) + 20);
    }
    tick();
  }

  setupGame();
  setupCountdown();
})();
