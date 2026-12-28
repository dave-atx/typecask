import { device } from "./lib/device.js";

// Puts what suits the visitor's device first in the Get it box, and takes out what can't work there. Moved in the
// page rather than with CSS, so a keyboard and a screen reader meet them in the same order.
const ORDERS = {
  ios: ["app", "download"],
  mac: ["download", "brew", "app"],
  windows: ["download", "app"],
  linux: ["download", "brew", "app"],
};
const here = device();
const box = document.getElementById("get");
if (ORDERS[here]) {
  box.dataset.device = here;
  const ways = box.querySelector(".ways");
  const all = new Map([...ways.children].map((way) => [way.dataset.way, way]));
  ways.replaceChildren(...ORDERS[here].map((name) => all.get(name)).filter(Boolean));
  // On a phone the files are for some other computer, so its steps stay as they are.
  for (const step of box.querySelectorAll("[data-on]")) {
    step.hidden = here === "ios" ? false : step.dataset.on !== here;
  }
} else {
  for (const step of box.querySelectorAll('[data-on="ios"]')) step.hidden = true;
}
