// Youto12: Ergänzungen, damit der Signatur-Löser (yt-dlp/ejs) in JavaScriptCore unter iOS 12 läuft.
(function (g) {
  if (typeof g.globalThis === "undefined") { g.globalThis = g; }
  if (!Object.fromEntries) {
    Object.fromEntries = function (it) {
      var o = {};
      Array.from(it).forEach(function (p) { o[p[0]] = p[1]; });
      return o;
    };
  }
  if (!Object.hasOwn) {
    Object.hasOwn = function (o, k) { return Object.prototype.hasOwnProperty.call(o, k); };
  }
  if (!String.prototype.replaceAll) {
    String.prototype.replaceAll = function (a, b) {
      if (a instanceof RegExp) { return this.replace(a, b); }
      return this.split(a).join(b);
    };
  }
})(this);
