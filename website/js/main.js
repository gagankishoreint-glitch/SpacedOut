import { ThemeController } from "./theme.js";
import { ScrollRevealObserver } from "./scroll-reveal.js";

/**
 * FAQAccordion — single-responsibility accessible accordion controller.
 */
class FAQAccordion {
  constructor(container) {
    this.container = container;
  }

  init() {
    if (!this.container) return;
    const triggers = Array.from(this.container.querySelectorAll(".faq-trigger"));

    for (const trigger of triggers) {
      trigger.addEventListener("click", () => {
        const expanded = trigger.getAttribute("aria-expanded") === "true";
        const panelId = trigger.getAttribute("aria-controls");
        const panel = panelId ? document.getElementById(panelId) : null;
        if (!panel) return;

        trigger.setAttribute("aria-expanded", String(!expanded));
        panel.hidden = expanded;
      });
    }
  }
}

document.addEventListener("DOMContentLoaded", () => {
  new ThemeController(document.querySelector("[data-theme-toggle]")).init();
  new ScrollRevealObserver(".reveal").init();
  new FAQAccordion(document.querySelector("[data-faq-list]")).init();
});
