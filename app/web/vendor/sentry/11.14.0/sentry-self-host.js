/* HistoGuessr (A10.7): serve the Sentry JS SDK from our own origin.
 *
 * sentry_flutter 10.6.0 injects the JS SDK itself, from a fixed CDN address
 * with a fixed Subresource Integrity hash (lib/src/web/sentry_js_bundle.dart)
 * and offers no option to change the address; the app's CSP (script-src
 * 'self') blocks the CDN, and without the JS SDK the web transport drops every
 * event. This file, loaded before Flutter, rewrites exactly that one address
 * to the identical copy in this folder when the plugin sets <script>.src.
 * The plugin still sets its integrity attribute, so the browser verifies that
 * our copy is byte for byte the file the plugin expects.
 * Any other script address is left untouched. See ../README.md.
 */
(function () {
  "use strict";
  var LOCAL = {
    "https://browser.sentry-cdn.com/11.14.0/bundle.tracing.min.js":
      "/vendor/sentry/11.14.0/bundle.tracing.min.js"
  };
  var proto = window.HTMLScriptElement && HTMLScriptElement.prototype;
  var desc = proto && Object.getOwnPropertyDescriptor(proto, "src");
  if (!desc || !desc.set || !desc.get || !desc.configurable) return;
  Object.defineProperty(proto, "src", {
    configurable: true,
    enumerable: desc.enumerable,
    get: desc.get,
    set: function (value) {
      // The plugin may pass a TrustedScriptURL; its string form is the URL.
      var local = Object.prototype.hasOwnProperty.call(LOCAL, String(value))
        ? LOCAL[String(value)]
        : undefined;
      desc.set.call(this, local === undefined ? value : local);
    }
  });
})();
