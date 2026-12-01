/**
 * ScrollRevealObserver — triggers Woday-inspired smooth staggered reveal animations
 * once elements enter the viewport, respecting prefers-reduced-motion.
 */
export class ScrollRevealObserver {
  constructor(selector = ".reveal") {
    this.selector = selector;
  }

  init() {
    const elements = Array.from(document.querySelectorAll(this.selector));
    if (!elements.length) return;

    const prefersReduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (prefersReduced || !("IntersectionObserver" in window)) {
      elements.forEach((el) => el.classList.add("is-visible"));
      return;
    }

    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          entry.target.classList.add("is-visible");
          observer.unobserve(entry.target);
        }
      },
      { threshold: 0.14, rootMargin: "0px 0px -36px 0px" }
    );

    for (const el of elements) {
      const delay = el.getAttribute("data-delay");
      if (delay) {
        el.style.setProperty("--reveal-delay", `${delay}ms`);
      }
      observer.observe(el);
    }
  }
}
