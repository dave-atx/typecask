// The foundries' and designers' indexes: sorts the list A to Z, as the page arrives, or by how many
// fonts each made, most first and A to Z among equals. The choice goes in the address as ?sort=fonts,
// so a link or a reload keeps it.
(function () {
    "use strict";

    var list = document.getElementById("makers");
    var select = document.getElementById("maker-sort");
    if (!list || !select) return;

    // The page's own order is A to Z, as Hugo sorts titles, so Name puts that back rather than
    // sorting again a slightly different way.
    var byName = Array.prototype.slice.call(list.children);
    var byFonts = byName.slice().sort(function (a, b) {
        return Number(b.dataset.count) - Number(a.dataset.count) || byName.indexOf(a) - byName.indexOf(b);
    });
    var orders = { name: byName, fonts: byFonts };
    var said = { name: "A to Z.", fonts: "Most fonts first." };
    var status = document.getElementById("maker-status");

    function show(order) {
        var fragment = document.createDocumentFragment();
        orders[order].forEach(function (item) { fragment.appendChild(item); });
        list.appendChild(fragment);
    }

    var asked = new URLSearchParams(location.search).get("sort");
    if (asked === "fonts") {
        select.value = "fonts";
        show("fonts");
    }
    select.closest(".sort").hidden = false;

    select.addEventListener("change", function () {
        show(select.value);
        if (status) status.textContent = said[select.value];
        var url = new URL(location.href);
        if (select.value === "name") url.searchParams.delete("sort");
        else url.searchParams.set("sort", select.value);
        history.replaceState(null, "", url);
    });
})();
