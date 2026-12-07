// Safari runs this before and after the share extension. `run` hands the
// extension the page as the user sees it; `finalize` is unused.
var ExtensionPreprocessingJS = {
  run: function (arguments) {
    arguments.completionFunction({
      url: document.URL,
      title: document.title,
      html: document.documentElement.outerHTML
    });
  },
  finalize: function (arguments) {}
};
