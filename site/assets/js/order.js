import { device } from "./lib/device.js";

// Puts the part for the visitor's device first in the Get panel, and leaves out steps for other computers. Moved in
// the page rather than with CSS, so a keyboard and a screen reader meet them in the same order.
const here = device();
const box = document.getElementById("get");
if (here) box.dataset.device = here;
if (here === "ios") box.querySelector(".ways").prepend(box.querySelector('[data-way="app"]'));
// On a phone the files are for some other computer, so every computer's steps stay.
for (const part of box.querySelectorAll("[data-on]")) {
  const { on } = part.dataset;
  part.hidden = on === "ios" ? here !== "ios" : here !== "" && here !== "ios" && on !== here;
}
