// Safari runs this before and after the share extension. `run` hands the
// extension the page as the user sees it; `finalize` is unused.
// A Google Doc's editor draws its text on a canvas, so for a Doc it hands
// over the Doc's plain view instead, fetched with the reader's Google login
// (as extensions/web/content.js does).
var ExtensionPreprocessingJS = {
  run: function (arguments) {
    var done = arguments.completionFunction;
    var page = { url: document.URL, title: document.title, html: document.documentElement.outerHTML };
    var doc = document.URL.match(/^https:\/\/docs\.google\.com\/document\/(?:u\/\d+\/)?d\/[\w-]{25,}/);
    if (!doc) return done(page);

    fetch(doc[0] + "/mobilebasic", { credentials: "include" })
      .then(function (response) { return response.ok ? response.text() : ""; })
      .then(function (html) { if (html.indexOf('class="doc-content') !== -1) page.html = html; })
      .catch(function () {})
      .then(function () { done(page); });
  },
  finalize: function (arguments) {}
};
