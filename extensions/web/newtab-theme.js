// Runs before the page paints, so a chosen theme never flashes the default.
// localStorage, unlike extension storage, can be read synchronously.
document.documentElement.dataset.theme = localStorage.getItem("theme") || "auto";
