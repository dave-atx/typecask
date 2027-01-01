// A font's page: its downloads and commands counted, the code that sends it to a phone, its styles, and Try It Out.
import { wireCopy } from "./lib/copy.js";
import { count } from "./lib/count.js";
import { device } from "./lib/device.js";
import { qrImage } from "./lib/qr.js";
import "./try.js";
import "./styles.js";

wireCopy();

const download = document.getElementById("download");
download?.addEventListener("click", () => {
  count("download", download.dataset.count);
  // What to do with it, once it's on its way. A phone saves it for later, so there's nothing to do there.
  if (device() !== "ios") document.getElementById("steps").open = true;
});

// The Get panel: open for a link to it, as the shortlist has, and closed by Escape or a press outside it.
const get = document.getElementById("get");
const openLinked = () => {
  if (location.hash === "#get") get.open = true;
};
openLinked();
addEventListener("hashchange", openLinked);
// Safari on a phone sends no click for a tap on plain page.
document.addEventListener("pointerdown", (event) => {
  if (!get.contains(event.target)) get.open = false;
});
get.querySelector('a[href="#license"]')?.addEventListener("click", () => (get.open = false));
get.addEventListener("keydown", (event) => {
  if (event.key !== "Escape") return;
  get.open = false;
  get.querySelector("summary").focus();
});

const send = document.getElementById("send");
if (send && device() !== "ios") {
  const code = document.getElementById("send-code");
  send.hidden = false;
  send.addEventListener("click", () => {
    if (!code.querySelector("svg")) {
      const image = qrImage(code.dataset.link, `QR code for ${code.dataset.link}`);
      if (image) code.prepend(image);
      count("qr", code.dataset.count);
    }
    code.hidden = !code.hidden;
    send.setAttribute("aria-expanded", String(!code.hidden));
  });
}
