// Counts a press, by font: a download, a copied command, a QR code shown. site/worker/index.js writes it
// down with nothing about who pressed. A page that can't send it carries on.
export const count = (event, fonts) => {
  const list = [fonts].flat().join(",").split(",");
  try {
    // The Worker takes 25 at a time.
    for (let i = 0; i < list.length; i += 25) {
      navigator.sendBeacon("/count", new URLSearchParams({ event, fonts: list.slice(i, i + 25).join(",") }));
    }
  } catch {
    // Nothing depends on it.
  }
};
