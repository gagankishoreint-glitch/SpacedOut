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

class CaptureTypewriter {
  constructor(root) {
    this.root = root;
    this.text = root?.querySelector("[data-typewriter]");
    this.tooltip = root?.querySelector("[data-capture-tooltip]");
    this.phrases = (this.text?.dataset.phrases || "").split("|").filter(Boolean);
    this.reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  }

  init() {
    if (!this.text || !this.phrases.length || this.reducedMotion) return;
    this.text.textContent = "";
    this.#type(0, 0);
  }

  #type(phraseIndex, characterIndex) {
    const phrase = this.phrases[phraseIndex];
    this.text.textContent = phrase.slice(0, characterIndex);
    if (characterIndex < phrase.length) {
      window.setTimeout(() => this.#type(phraseIndex, characterIndex + 1), 90);
      return;
    }

    this.tooltip?.classList.toggle("is-visible", phraseIndex === 0);
    window.setTimeout(() => this.#erase(phraseIndex, phrase.length), phraseIndex === 0 ? 1700 : 2300);
  }

  #erase(phraseIndex, characterIndex) {
    this.tooltip?.classList.remove("is-visible");
    if (characterIndex > 0) {
      this.text.textContent = this.phrases[phraseIndex].slice(0, characterIndex - 1);
      window.setTimeout(() => this.#erase(phraseIndex, characterIndex - 1), 35);
      return;
    }
    window.setTimeout(() => this.#type((phraseIndex + 1) % this.phrases.length, 0), 350);
  }
}

document.addEventListener("DOMContentLoaded", () => {
  new ThemeController(document.querySelector("[data-theme-toggle]")).init();
  new ScrollRevealObserver(".reveal").init();
  new FAQAccordion(document.querySelector("[data-faq-list]")).init();
  new CaptureTypewriter(document.querySelector("[data-typewriter]")?.closest(".capture-scene")).init();
});
