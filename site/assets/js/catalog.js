// The specimen wall: load each row's face when it comes near the viewport, and filter and sort in
// place. 2,193 rows is far too many to download 2,193 fonts for, and far too few to need a server.
import { orders } from "./lib/order.js";
import { sortWall } from "./lib/sort-wall.js";

(function () {

    // Each row carries the file its face lives in. A FontFace is added once and never again, so a
    // row that scrolls out and back costs nothing.
    var loaded = Object.create(null);

    function loadFace(el) {
        var slug = el.dataset.f;
        var file = el.dataset.p;
        if (!slug || !file || loaded[slug]) return;
        loaded[slug] = true;
        try {
            var face = new FontFace("tc-" + slug, 'url("/p/' + encodeURIComponent(file) + '")');
            face.load().then(function (f) {
                document.fonts.add(f);
            }, function () {
                // A preview that won't load leaves the row in the system face, which still reads.
            });
        } catch (e) {
            // No FontFace constructor: every row keeps the fallback, and the page still works.
        }
    }

    var rows = [].slice.call(document.querySelectorAll("[data-f][data-p]"));

    if ("IntersectionObserver" in window) {
        // A generous margin so a face is ready by the time the row is actually on screen.
        var io = new IntersectionObserver(function (entries) {
            entries.forEach(function (entry) {
                if (!entry.isIntersecting) return;
                loadFace(entry.target);
                io.unobserve(entry.target);
            });
        }, { rootMargin: "600px 0px" });
        rows.forEach(function (row) {
            io.observe(row);
        });
    } else {
        rows.forEach(loadFace);
    }

    var pageSort = document.getElementById("page-sort");
    if (pageSort) sortWall(pageSort);

    // ---- filtering and sorting, catalog page only ----

    var wall = document.getElementById("wall");
    var q = document.getElementById("q");
    if (!wall || !q) return;

    var sortSelect = document.getElementById("sort");
    var countEl = document.getElementById("count");
    var emptyEl = document.getElementById("empty");
    var clearEl = document.getElementById("clear");
    var statusEl = document.getElementById("status");
    var activeEl = document.getElementById("active");
    var moreEl = document.getElementById("more");
    var panel = document.getElementById("more-filters");
    var scriptSelect = document.getElementById("script");
    // The design styles, one at a time, and the toggles, any number together: a tag as "tag:rounded", a
    // collection as "has:ligatures", a measured band as "width:condensed". A font has to have every tag and
    // collection that's on, and one of the bands on of each measure, since it's only ever in one.
    var styleChips = [].slice.call(document.querySelectorAll(".chip[data-style]"));
    var toggles = [].slice.call(document.querySelectorAll(".chip[data-toggle]"));
    var labels = Object.create(null);
    toggles.forEach(function (chip) {
        labels[chip.dataset.toggle] = chip.dataset.label || chip.firstChild.textContent.trim();
    });
    var kindOf = function (name) { return name.slice(0, name.indexOf(":")); };
    var toggleKinds = toggles.map(function (chip) { return kindOf(chip.dataset.toggle); })
        .filter(function (kind, i, kinds) { return kinds.indexOf(kind) === i; });
    var measures = toggleKinds.filter(function (kind) { return kind !== "tag" && kind !== "has"; });
    styleChips.forEach(function (chip) {
        labels["style:" + chip.dataset.style] = chip.firstChild.textContent.trim();
    });
    [].forEach.call(scriptSelect.options, function (option) {
        if (option.value) labels["script:" + option.value] = option.dataset.label;
    });
    // What people type for a filter: "rounded" for tag:rounded, "coding" for style:monospaced.
    var filterWords = JSON.parse(document.getElementById("filter-words").textContent);
    var all = [].slice.call(wall.children);
    var total = all.length;

    var state = { q: "", terms: [], style: "", on: [], script: "", sort: "popularity" };

    // Each row's filters, read once: 2,000 rows' attributes on every keystroke would show.
    var facts = new Map();
    all.forEach(function (row) {
        var split = function (name) {
            return row.dataset[name] ? row.dataset[name].split(" ") : [];
        };
        facts.set(row, {
            on: new Set(split("tags").map(function (tag) { return "tag:" + tag; })
                .concat(split("has").map(function (name) { return "has:" + name; }))),
            bands: split("bands"),
            scripts: split("scripts")
        });
    });

    // Each description's distinct words by slug, from the file section.html writes. Fetched the
    // first time someone searches, since it outweighs the page; until it arrives, search reads names.
    var words = null;
    var wordsRequested = false;

    function loadWords() {
        if (wordsRequested || !q.dataset.words || !window.fetch) return;
        wordsRequested = true;
        fetch(q.dataset.words)
            .then(function (response) { return response.ok ? response.json() : null; })
            .then(function (json) {
                if (!json) return;
                words = json;
                if (state.terms.length) apply(false);
            })
            .catch(function () {});
    }

    function setQuery(value) {
        state.q = value.trim().toLowerCase();
        // Words separated by spaces are alternatives, so "rubik gidole" shows both to compare.
        state.terms = state.q.split(/\s+/).filter(function (term, i, terms) {
            return term && terms.indexOf(term) === i;
        });
    }

    function format(n) {
        return n.toLocaleString();
    }

    // Where a row ranks for the search, or -1 when it doesn't match: 0 when its name holds the whole
    // query or is one of the words, so "rubik gidole" leads with Rubik and Gidole before Rubik's
    // dozens of display cuts; 1 when its name holds any of the words; 2 when only its description
    // does. A description match needs three letters, so the first letters typed don't match nearly
    // every description.
    function rank(row) {
        if (!state.terms.length) return 0;
        var name = row.dataset.name;
        if (name.indexOf(state.q) !== -1 || state.terms.indexOf(name) !== -1) return 0;
        var i;
        for (i = 0; i < state.terms.length; i++) {
            if (name.indexOf(state.terms[i]) !== -1) return 1;
        }
        var text = words && words[row.dataset.f];
        if (text) {
            for (i = 0; i < state.terms.length; i++) {
                if (state.terms[i].length > 2 && text.indexOf(state.terms[i]) !== -1) return 2;
            }
        }
        return -1;
    }

    // The wall arrives in popularity order, and stays in the chosen sort's order but for the rows a
    // search lifts above or drops below the rest. Moving rows in the page is what costs: Safari has
    // taken 5 seconds to move the whole wall. So a filter only hides rows, a search moves the fewest
    // it can, and every move happens with the wall out of the document (detached, below). sorted is
    // the rows in the chosen order; above and below are the rows a search moved to the top and the
    // bottom of the wall, in the order they're there.
    var sorted = all;
    var sortedBy = "popularity";
    var above = [];
    var below = [];

    function sameRows(a, b) {
        if (a.length !== b.length) return false;
        for (var i = 0; i < a.length; i++) {
            if (a[i] !== b[i]) return false;
        }
        return true;
    }

    // Puts the rows a search moved back where the sort has them. From the end, so the row each goes
    // before is already in its place.
    function restore() {
        if (!above.length && !below.length) return;
        var moved = new Set(above.concat(below));
        for (var i = sorted.length - 1; i >= 0; i--) {
            if (moved.has(sorted[i])) wall.insertBefore(sorted[i], sorted[i + 1] || null);
        }
        above = [];
        below = [];
    }

    // Runs moves on the wall out of the document. In place, Safari's cost grows with each row moved
    // among rows that show, to seconds for a few hundred; detached, the moves are cheap and putting
    // the wall back costs one layout. Nothing reads layout in between, so the scroll stays put.
    function detached(moves) {
        var parent = wall.parentNode;
        var next = wall.nextSibling;
        parent.removeChild(wall);
        moves();
        parent.insertBefore(wall, next);
    }

    function place(rows, before) {
        if (!rows.length) return;
        var frag = document.createDocumentFragment();
        for (var i = 0; i < rows.length; i++) frag.appendChild(rows[i]);
        wall.insertBefore(frag, before);
    }

    // The kinds of filter that leave a row out: none, for one that shows.
    function misses(row) {
        var fact = facts.get(row);
        var missed = [];
        if (state.style && row.dataset.kind !== state.style) missed.push("style");
        if (state.script && fact.scripts.indexOf(state.script) === -1) missed.push("script");
        var bands = Object.create(null);
        var all = state.on.every(function (name) {
            var kind = kindOf(name);
            if (measures.indexOf(kind) === -1) return fact.on.has(name);
            bands[kind] = bands[kind] || fact.bands.indexOf(name) !== -1;
            return true;
        });
        if (!all) missed.push("all");
        return missed.concat(Object.keys(bands).filter(function (kind) { return !bands[kind]; }));
    }

    // announce is false for the first paint, which only restores what the URL asked for.
    function apply(announce) {
        var i;
        var resorted = state.sort !== sortedBy;
        if (resorted) {
            sorted = all.toSorted(orders[state.sort].compare);
            sortedBy = state.sort;
            above = [];
            below = [];
            detached(function () {
                place(sorted, null);
            });
        }

        // Name matches above description matches, each in the chosen order.
        var tiers = [[], [], []];
        var ranks = new Array(sorted.length);
        // How many fonts each option would leave, counted along the way: for a tag or a collection, those showing that
        // have it; for a style, a writing system or a band, those every other kind of choice leaves.
        var counts = Object.create(null);
        var add = function (name) {
            counts[name] = (counts[name] || 0) + 1;
        };
        for (i = 0; i < sorted.length; i++) {
            var row = sorted[i];
            var fact = facts.get(row);
            var found = rank(row);
            ranks[i] = -1;
            if (found < 0) continue;
            var missed = misses(row);
            if (missed.length > 1) continue;
            var only = missed[0];
            if (!only || only === "style") {
                add("style:");
                add("style:" + row.dataset.kind);
            }
            if (!only || only === "script") fact.scripts.forEach(function (code) { add("script:" + code); });
            fact.bands.forEach(function (name) {
                if (!only || only === kindOf(name)) add(name);
            });
            if (only) continue;
            fact.on.forEach(add);
            ranks[i] = found;
            tiers[found].push(row);
        }
        var shown = tiers[0].length + tiers[1].length + tiers[2].length;

        // The biggest tier stays where the sort has it; the tiers ranked before it go to the top of
        // the wall and the ones after it to the bottom. Hidden rows between them show nothing.
        var keep = 0;
        for (i = 1; i < 3; i++) {
            if (tiers[i].length > tiers[keep].length) keep = i;
        }
        var nextAbove = [].concat.apply([], tiers.slice(0, keep));
        var nextBelow = [].concat.apply([], tiers.slice(keep + 1));
        if (!sameRows(nextAbove, above) || !sameRows(nextBelow, below)) {
            detached(function () {
                restore();
                // Before the first row that stays: a row going to the top can't be what it goes before.
                var lifted = new Set(nextAbove);
                var first = wall.firstChild;
                while (first && lifted.has(first)) first = first.nextSibling;
                place(nextAbove, first);
                place(nextBelow, null);
            });
            above = nextAbove;
            below = nextBelow;
        }

        // Shown and hidden after the moves, and only where that changes.
        for (i = 0; i < sorted.length; i++) {
            var hide = ranks[i] < 0;
            if (sorted[i].hidden !== hide) sorted[i].hidden = hide;
        }

        var count = shown === total
            ? format(total) + " fonts"
            : format(shown) + " of " + format(total) + " fonts";
        countEl.textContent = count;
        if (announce && statusEl) {
            statusEl.textContent = resorted
                ? orders[state.sort].said + ". " + count + "."
                : count + ".";
        }
        emptyEl.hidden = shown !== 0;
        clearEl.hidden = !(state.q || state.style || state.on.length || state.script);
        paint(counts);
        writeURL();
    }

    // The filters as they stand: what's on, what each option would leave, and what's on again beside the count,
    // where each can be taken off with the panel closed.
    function paint(counts) {
        var chip = function (el, name, on) {
            var count = counts[name] || 0;
            var number = el.querySelector(".chip-n");
            if (number) number.textContent = format(count);
            el.classList.toggle("is-on", on);
            el.setAttribute("aria-pressed", String(on));
            el.disabled = !on && !count;
        };
        styleChips.forEach(function (el) {
            chip(el, "style:" + el.dataset.style, el.dataset.style === state.style);
        });
        toggles.forEach(function (el) {
            chip(el, el.dataset.toggle, state.on.indexOf(el.dataset.toggle) !== -1);
        });
        [].forEach.call(scriptSelect.options, function (option) {
            if (!option.value) return;
            var count = counts["script:" + option.value] || 0;
            option.textContent = option.dataset.label + " (" + format(count) + ")";
            option.disabled = !count && option.value !== state.script;
        });
        scriptSelect.value = state.script;

        var focused = activeEl.contains(document.activeElement);
        activeEl.replaceChildren();
        var button = function (text, label, press) {
            var el = document.createElement("button");
            el.type = "button";
            el.className = "chip";
            el.textContent = text;
            el.setAttribute("aria-label", label);
            el.addEventListener("click", press);
            activeEl.append(el);
        };
        state.on.concat(state.script ? ["script:" + state.script] : []).forEach(function (name) {
            button(labels[name] + " ✕", "Remove the " + labels[name] + " filter", function () {
                turn(name, false);
                apply(true);
            });
        });
        offers().forEach(function (names) {
            var words = names.map(function (name) { return labels[name]; });
            button("+ " + words.join(" + ") + " (" + format(leaves(names)) + ")",
                "Filter by " + words.join(" and "), function () {
                    useWords(names);
                    apply(true);
                });
        });
        if (focused) (activeEl.firstChild || q).focus();
        var extra = state.on.length + (state.script ? 1 : 0);
        moreEl.textContent = extra ? "More filters (" + extra + ")" : "More filters";
    }

    // Turns one filter on or off by name.
    function turn(name, on) {
        var kind = kindOf(name);
        var value = name.slice(kind.length + 1);
        if (kind === "style") state.style = on ? value : "";
        else if (kind === "script") state.script = on ? value : "";
        else {
            state.on = state.on.filter(function (other) { return other !== name; });
            if (on) state.on.push(name);
        }
    }

    // The search's words, with the filter each names or none, longest name first so "art deco" isn't deco.
    function parse() {
        var words = state.q.split(/\s+/).filter(Boolean);
        var parts = [];
        while (words.length) {
            var length = Math.min(3, words.length);
            while (length > 1 && !labels[filterWords[words.slice(0, length).join(" ")]]) length--;
            var text = words.splice(0, length).join(" ");
            var name = filterWords[text];
            parts.push({ text: text, name: labels[name] ? name : "" });
        }
        return parts;
    }

    // How many fonts the filters would leave with these on too, whatever the search says.
    function leaves(names) {
        var kept = { style: state.style, script: state.script, on: state.on };
        names.forEach(function (name) { turn(name, true); });
        var count = all.filter(function (row) { return !misses(row).length; }).length;
        state.style = kept.style;
        state.script = kept.script;
        state.on = kept.on;
        return count;
    }

    // The filters to offer for the search: all it names together, or each alone when no font is all of them.
    function offers() {
        var names = parse().map(function (part) { return part.name; }).filter(function (name, i, names) {
            return name && names.indexOf(name) === i && state.on.indexOf(name) === -1 &&
                name !== "style:" + state.style && name !== "script:" + state.script;
        });
        if (!names.length) return [];
        if (leaves(names)) return [names];
        return names.map(function (name) { return [name]; }).filter(leaves);
    }

    // Makes filters of the search's words: "rounded slab" as a search shows what's either, and as filters what's both.
    function useWords(names) {
        var rest = parse().filter(function (part) { return names.indexOf(part.name) === -1; });
        names.forEach(function (name) { turn(name, true); });
        q.value = rest.map(function (part) { return part.text; }).join(" ");
        setQuery(q.value);
    }

    function writeURL() {
        if (!window.history || !window.history.replaceState) return;
        var params = new URLSearchParams();
        if (state.q) params.set("q", state.q);
        if (state.style) params.set("style", state.style);
        toggleKinds.forEach(function (kind) {
            var values = state.on.filter(function (name) { return name.indexOf(kind + ":") === 0; });
            if (values.length) {
                params.set(kind, values.map(function (name) { return name.slice(kind.length + 1); }).join(","));
            }
        });
        if (state.script) params.set("script", state.script);
        if (state.sort !== "popularity") params.set("sort", state.sort);
        var qs = params.toString().replaceAll("%2C", ",");
        history.replaceState(null, "", qs ? "?" + qs : location.pathname);
    }

    function readURL() {
        var params = new URLSearchParams(location.search);
        setQuery(params.get("q") || "");
        // Only what the page offers, since a link can say anything.
        var known = function (name) { return labels[name] ? name : ""; };
        state.style = known("style:" + (params.get("style") || "")).slice(6);
        state.script = known("script:" + (params.get("script") || "")).slice(7);
        state.on = [];
        toggleKinds.forEach(function (kind) {
            (params.get(kind) || "").split(",").forEach(function (value) {
                if (known(kind + ":" + value)) turn(kind + ":" + value, true);
            });
        });
        // As links to the Nerd Fonts were before there were other collections.
        if (params.get("nerd") === "1") turn("has:nerd", true);
        state.sort = Object.hasOwn(orders, params.get("sort") || "") ? params.get("sort") : "popularity";
        q.value = params.get("q") || "";
        if (sortSelect) sortSelect.value = state.sort;
    }

    var typing;
    q.addEventListener("input", function () {
        clearTimeout(typing);
        typing = setTimeout(function () {
            setQuery(q.value);
            if (state.terms.length) loadWords();
            apply(true);
        }, 120);
    });

    q.addEventListener("keydown", function (event) {
        if (event.key !== "Enter") return;
        clearTimeout(typing);
        setQuery(q.value);
        // Only when every word names a filter, since "roboto slab" is a font, and some font is all of them.
        var offered = offers();
        if (offered.length === 1 && parse().every(function (part) { return offered[0].indexOf(part.name) !== -1; })) {
            useWords(offered[0]);
        }
        apply(true);
    });

    styleChips.forEach(function (chip) {
        chip.addEventListener("click", function () {
            state.style = chip.dataset.style;
            apply(true);
        });
    });

    toggles.forEach(function (chip) {
        chip.addEventListener("click", function () {
            turn(chip.dataset.toggle, state.on.indexOf(chip.dataset.toggle) === -1);
            apply(true);
        });
    });

    scriptSelect.addEventListener("change", function () {
        state.script = scriptSelect.value;
        apply(true);
    });

    moreEl.addEventListener("click", function () {
        panel.hidden = !panel.hidden;
        moreEl.setAttribute("aria-expanded", String(!panel.hidden));
    });

    if (sortSelect) {
        sortSelect.addEventListener("change", function () {
            state.sort = sortSelect.value;
            apply(true);
        });
    }

    clearEl.addEventListener("click", function () {
        setQuery("");
        state.style = "";
        state.script = "";
        state.on = [];
        q.value = "";
        apply(true);
        // The button goes with the filters, and the focus with it.
        q.focus({ preventScroll: true });
    });

    q.addEventListener("focus", loadWords);

    readURL();
    if (state.terms.length) loadWords();
    apply(false);
}());
