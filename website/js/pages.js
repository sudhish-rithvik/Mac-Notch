// Every feature: the field finds, the list of parts follows. The details: on a phone the table shows one other app at a time.
(() => {
  const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
  document.documentElement.classList.add("js");

  const other = $("#with");
  if (other) {
    const table = $(".versus"), pick = () => $$("tr", table).forEach((r) => [...r.children].forEach((c, i) => c.classList.toggle("is-with", i === other.selectedIndex + 2)));
    other.addEventListener("change", pick); pick();
  }

  const find = $("#find");
  if (find) {
    const bare = (s) => s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[‘’]/g, "'");
    const rows = $$(".f").map((f) => [f, bare($("h2", f.closest(".cat")).textContent + " " + f.textContent)]), out = $("#found"), cats = $$(".cat");
    find.addEventListener("input", () => {
      const terms = find.value.split(/\s+/).map(bare).filter(Boolean); let n = 0;
      for (const [f, text] of rows) { f.hidden = !terms.every((t) => text.includes(t)); if (!f.hidden) n++; }
      cats.forEach((c) => { c.hidden = !$(".f:not([hidden])", c); });
      // Found things lie open; without a word every fold is as it was.
      document.body.classList.toggle("is-finding", terms.length > 0);
      $$(".fold").forEach((d) => { d.dataset.was ??= d.open; d.open = terms.length ? true : d.dataset.was === "true"; if (!terms.length) delete d.dataset.was; });
      out.textContent = terms.length ? (n ? `${n} ${n === 1 ? "feature" : "features"} found` : "Nothing by that name. Try a shorter word.") : "";
    });
    const links = $$(".toc a"), seen = new IntersectionObserver((all) => {
      for (const e of all) if (e.isIntersecting) links.forEach((a) => {
        const on = a.hash === "#" + e.target.id;
        if (!on) return a.removeAttribute("aria-current");
        a.setAttribute("aria-current", "true");
        const bar = a.parentElement; if (bar.scrollWidth > bar.clientWidth) bar.scrollTo({ left: a.offsetLeft - 20, behavior: "smooth" });
      });
    }, { rootMargin: "-30% 0px -65% 0px" });
    cats.forEach((c) => seen.observe(c));
  }
})();
