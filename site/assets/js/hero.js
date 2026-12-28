import { device } from "./lib/device.js";

// On a computer the way in is the catalog, and the app's for later. Inline, so nothing moves once it's drawn.
if (["mac", "windows", "linux"].includes(device())) {
  const calls = document.getElementById("hero-cta");
  const browse = calls.lastElementChild;
  browse.classList.remove("btn-quiet");
  calls.prepend(browse);
}
