/**
 * ThemeController — manages dark/light mode state & persistence.
 * Defaults to dark mode to match SpacedOut's signature dark glass UI.
 */
export class ThemeController {
  constructor(toggleButton, storageKey = "spacedout-theme") {
    this.button = toggleButton;
    this.storageKey = storageKey;
    this.root = document.documentElement;
  }

  init() {
    const initial = this.#resolveInitialTheme();
    this.apply(initial, false);

    if (this.button) {
      this.button.addEventListener("click", () => {
        const next = this.currentTheme === "dark" ? "light" : "dark";
        this.apply(next, true);
      });
    }
  }

  get currentTheme() {
    return this.root.getAttribute("data-theme") === "light" ? "light" : "dark";
  }

  apply(theme, persist = true) {
    const normalized = theme === "light" ? "light" : "dark";
    this.root.setAttribute("data-theme", normalized);
    this.root.style.colorScheme = normalized;

    if (persist) {
      try {
        localStorage.setItem(this.storageKey, normalized);
      } catch {
        // Ignore storage errors in restricted browsing contexts
      }
    }

    this.#syncButton(normalized);
  }

  #resolveInitialTheme() {
    try {
      const saved = localStorage.getItem(this.storageKey);
      if (saved === "light" || saved === "dark") return saved;
    } catch {
      // Ignore storage errors
    }
    return window.matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark";
  }

  #syncButton(theme) {
    if (!this.button) return;
    const isLight = theme === "light";
    this.button.setAttribute("aria-pressed", String(isLight));
    const label = this.button.querySelector("[data-theme-label]");
    if (label) {
      label.textContent = isLight ? "Dark" : "Light";
    }
  }
}
