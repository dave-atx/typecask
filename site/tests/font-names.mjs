// Looks each name in font-names.json up as /missing-fonts/ does, in the built site's own list:
//   node tests/font-names.mjs public
import { readFileSync, readdirSync } from "node:fs";
import { find, index } from "../assets/js/lib/font-names.js";

const js = `${process.argv[2] ?? "public"}/js/`;
const list = readdirSync(js).find((name) => /^font-names\..*json$/.test(name));
const names = index(JSON.parse(readFileSync(js + list, "utf8")));
const cases = JSON.parse(readFileSync(new URL("font-names.json", import.meta.url), "utf8"));
let wrong = 0;
for (const [name, want] of cases) {
  const { free, standIn } = find(names, name);
  const got = free ?? standIn?.u ?? null;
  if (got === want) continue;
  wrong += 1;
  console.error(`${JSON.stringify(name)}: ${got}, not ${want}`);
}
console.log(`${cases.length - wrong} of ${cases.length} names right`);
process.exit(wrong ? 1 : 0);
