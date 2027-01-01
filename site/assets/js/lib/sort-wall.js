// The sort menu on a style's, foundry's, or designer's page. The order goes in the address as ?sort=, as on the
// catalog's page, so a link or a reload keeps it.
import { orders } from "./order.js";

export const sortWall = (select) => {
  const wall = document.querySelector(".wall");
  const status = document.getElementById("sort-status");
  const arrived = [...wall.children];

  const show = (name) => wall.replaceChildren(...arrived.toSorted(orders[name].compare));

  const asked = new URLSearchParams(location.search).get("sort");
  if (asked !== "popularity" && Object.hasOwn(orders, asked ?? "")) {
    select.value = asked;
    show(asked);
  }
  select.closest(".sort").hidden = false;

  select.addEventListener("change", () => {
    show(select.value);
    status.textContent = `${orders[select.value].said}.`;
    const url = new URL(location.href);
    if (select.value === "popularity") url.searchParams.delete("sort");
    else url.searchParams.set("sort", select.value);
    history.replaceState(null, "", url);
  });
};
