// What the visitor's using: "ios", "mac", "windows", "linux", or "" for anything else. An iPad says it's a Mac,
// but no Mac has a touchscreen. It never says which version, and a page can't know what's installed.
export const device = () => {
  const agent = navigator.userAgent;
  if (/iPhone|iPad|iPod/.test(agent)) return "ios";
  if (/Macintosh/.test(agent)) return navigator.maxTouchPoints > 1 ? "ios" : "mac";
  if (/Windows/.test(agent)) return "windows";
  if (/Android/.test(agent)) return "";
  return /Linux|X11/.test(agent) ? "linux" : "";
};
