// The home page's own-text field, over its few fonts.
import { wireTyped } from "./lib/typed.js";

wireTyped(document.getElementById("typed"), () => [...document.querySelectorAll(".wall .spec-row")]);
