const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

// Segmented appearance switcher with sliding glass thumb.
const themeOrder = ["auto", "light", "dark"];
const themeControl = document.querySelector(".theme-segmented");
const themeButtons = document.querySelectorAll(".theme-btn");

function applyTheme(theme) {
  if (theme === "auto") {
    delete document.documentElement.dataset.theme;
  } else {
    document.documentElement.dataset.theme = theme;
  }

  const idx = Math.max(0, themeOrder.indexOf(theme));
  if (themeControl) {
    themeControl.style.setProperty("--theme-index", String(idx));
  }

  themeButtons.forEach((btn) => {
    const active = btn.dataset.themeValue === theme;
    btn.classList.toggle("active", active);
    btn.setAttribute("aria-pressed", active ? "true" : "false");
  });
}

let currentTheme = document.documentElement.dataset.theme || "auto";
applyTheme(currentTheme);

themeButtons.forEach((btn) => {
  btn.addEventListener("click", () => {
    currentTheme = btn.dataset.themeValue;
    try {
      if (currentTheme === "auto") {
        localStorage.removeItem("theme");
      } else {
        localStorage.setItem("theme", currentTheme);
      }
    } catch {}
    applyTheme(currentTheme);
  });
});

// Floating glass header elevation on scroll.
const siteHeader = document.getElementById("site-header");
function updateHeaderScroll() {
  if (!siteHeader) return;
  siteHeader.classList.toggle("scrolled", window.scrollY > 24);
}
window.addEventListener("scroll", updateHeaderScroll, { passive: true });
updateHeaderScroll();

// Pointer-following glass spotlight and subtle 3D tilt (fine-pointer desktop only).
if (!reducedMotion && window.matchMedia("(hover: hover) and (pointer: fine)").matches) {
  document.querySelectorAll(".glass").forEach((el) => {
    el.addEventListener("pointermove", (event) => {
      const rect = el.getBoundingClientRect();
      el.style.setProperty("--mx", `${event.clientX - rect.left}px`);
      el.style.setProperty("--my", `${event.clientY - rect.top}px`);
    });
  });

  document.querySelectorAll(".tilt-surface").forEach((el) => {
    el.addEventListener("pointermove", (event) => {
      const rect = el.getBoundingClientRect();
      const px = (event.clientX - rect.left) / rect.width - 0.5;
      const py = (event.clientY - rect.top) / rect.height - 0.5;
      const rx = (-py * 2.4).toFixed(2);
      const ry = (px * 2.4).toFixed(2);
      el.style.transform = `perspective(1200px) rotateX(${rx}deg) rotateY(${ry}deg)`;
    });
    el.addEventListener("pointerleave", () => {
      el.style.transform = "";
    });
  });
}

// Clipboard helper with reliable fallback.
async function copyText(text) {
  if (navigator.clipboard && navigator.clipboard.writeText) {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {}
  }
  const area = document.createElement("textarea");
  area.value = text;
  area.setAttribute("readonly", "");
  area.style.position = "fixed";
  area.style.opacity = "0";
  document.body.appendChild(area);
  area.select();
  let ok = false;
  try {
    ok = document.execCommand("copy");
  } catch {}
  document.body.removeChild(area);
  return ok;
}

// Copy buttons for the Homebrew command.
document.querySelectorAll(".command").forEach((box) => {
  const button = box.querySelector(".copy");
  const label = box.querySelector(".copy-label");
  let timer = null;

  button.addEventListener("click", async () => {
    clearTimeout(timer);
    const copied = await copyText(box.dataset.copy);
    if (copied) {
      label.textContent = "Copied";
      button.classList.add("copied");
    } else {
      label.textContent = "Select the text";
      button.classList.remove("copied");
    }
    timer = setTimeout(() => {
      label.textContent = "Copy";
      button.classList.remove("copied");
    }, 1800);
  });
});

// Latest release version and direct archive URL from GitHub.
fetch("https://api.github.com/repos/SASUKE40/Lexa/releases/latest", {
  headers: { Accept: "application/vnd.github+json" },
})
  .then((response) => (response.ok ? response.json() : null))
  .then((release) => {
    if (!release) return;
    if (release.tag_name) {
      const versionEl = document.getElementById("version");
      if (versionEl) {
        versionEl.textContent = `Version ${release.tag_name.replace(/^v/, "")}`;
      }
    }
    if (Array.isArray(release.assets)) {
      const zipAsset = release.assets.find(
        (asset) => typeof asset.name === "string" && asset.name.endsWith(".zip") && asset.browser_download_url
      );
      if (zipAsset) {
        document.querySelectorAll(".download-link").forEach((link) => {
          link.href = zipAsset.browser_download_url;
        });
      }
    }
  })
  .catch(() => {});

// Interactive Lexa popup preview.
const originalDraft =
  "Hi team, there is a short delay on the release becuase we found a bug in the checkout page. I will send a update tommorow.";

const previewData = {
  correct: {
    showsDiff: true,
    inTokens: 148,
    outTokens: 34,
    cost: 0.0001,
    result:
      "Hi team, there is a short delay on the release because we found a bug on the checkout page. I will send an update tomorrow.",
    segments: [
      { t: "eq", v: "Hi team, there is a short delay on the release " },
      { t: "del", v: "becuase" },
      { t: "add", v: "because" },
      { t: "eq", v: " we found a bug " },
      { t: "del", v: "in" },
      { t: "add", v: "on" },
      { t: "eq", v: " the checkout page. I will send " },
      { t: "del", v: "a" },
      { t: "add", v: "an" },
      { t: "eq", v: " update " },
      { t: "del", v: "tommorow" },
      { t: "add", v: "tomorrow" },
      { t: "eq", v: "." },
    ],
  },
  clear: {
    showsDiff: true,
    inTokens: 312,
    outTokens: 26,
    cost: 0.0002,
    result: "We found a bug on the checkout page. This bug delays the release. I will send an update tomorrow.",
    segments: [
      { t: "del", v: "Hi team, there is a short delay on the release becuase we" },
      { t: "add", v: "We" },
      { t: "eq", v: " found a bug " },
      { t: "del", v: "in" },
      { t: "add", v: "on" },
      { t: "eq", v: " the checkout page. " },
      { t: "add", v: "This bug delays the release. " },
      { t: "eq", v: "I will send " },
      { t: "del", v: "a" },
      { t: "add", v: "an" },
      { t: "eq", v: " update " },
      { t: "del", v: "tommorow" },
      { t: "add", v: "tomorrow" },
      { t: "eq", v: "." },
    ],
  },
  formal: {
    showsDiff: true,
    inTokens: 162,
    outTokens: 28,
    cost: 0.0001,
    result: "Hello team, a bug on the checkout page delays the release. I will send a status update tomorrow.",
    segments: [
      { t: "del", v: "Hi" },
      { t: "add", v: "Hello" },
      { t: "eq", v: " team, " },
      { t: "del", v: "there is a short delay on the release becuase we found a bug in the checkout page." },
      { t: "add", v: "a bug on the checkout page delays the release." },
      { t: "eq", v: " I will send " },
      { t: "del", v: "a" },
      { t: "add", v: "a status" },
      { t: "eq", v: " update " },
      { t: "del", v: "tommorow" },
      { t: "add", v: "tomorrow" },
      { t: "eq", v: "." },
    ],
  },
  short: {
    showsDiff: true,
    inTokens: 158,
    outTokens: 19,
    cost: 0.0001,
    result: "A checkout bug delays the release. I will send an update tomorrow.",
    segments: [
      { t: "del", v: "Hi team, there is a short delay on the release becuase we found a bug in the checkout page." },
      { t: "add", v: "A checkout bug delays the release." },
      { t: "eq", v: " I will send " },
      { t: "del", v: "a" },
      { t: "add", v: "an" },
      { t: "eq", v: " update " },
      { t: "del", v: "tommorow" },
      { t: "add", v: "tomorrow" },
      { t: "eq", v: "." },
    ],
  },
  translate: {
    showsDiff: false,
    inTokens: 164,
    outTokens: 37,
    cost: 0.0001,
    result:
      "Hola equipo, hay un breve retraso en el lanzamiento porque encontramos un error en la página de pago. Enviaré una actualización mañana.",
    segments: [],
  },
};

const actionChips = Array.from(document.querySelectorAll(".action-chip"));
const pillIndicator = document.getElementById("action-pill-indicator");
const previewOutput = document.getElementById("preview-output");
const previewTokens = document.getElementById("preview-tokens");
const previewCost = document.getElementById("preview-cost");
const previewCard = document.getElementById("preview-card");
const previewSelection = document.getElementById("preview-selection");
const modeBtn = document.getElementById("preview-mode-btn");
const copyBtn = document.getElementById("preview-copy-btn");
const retryBtn = document.getElementById("preview-retry-btn");
const replaceBtn = document.getElementById("preview-replace-btn");

let activeAction = "correct";
let showChanges = true;
let replaceTimer = null;
let copyTimer = null;
let lastIn = 148;
let lastOut = 34;
let lastCost = 0.0001;
let metricsFrame = null;

function positionActionIndicator() {
  if (!pillIndicator) return;
  const activeChip = actionChips.find((c) => c.dataset.action === activeAction);
  if (!activeChip) return;
  pillIndicator.style.width = `${activeChip.offsetWidth}px`;
  pillIndicator.style.height = `${activeChip.offsetHeight}px`;
  pillIndicator.style.transform = `translate3d(${activeChip.offsetLeft}px, ${activeChip.offsetTop}px, 0)`;
  pillIndicator.classList.add("ready");
}

function animateMetrics(targetIn, targetOut, targetCost, animate) {
  if (metricsFrame) cancelAnimationFrame(metricsFrame);
  if (!animate || reducedMotion) {
    lastIn = targetIn;
    lastOut = targetOut;
    lastCost = targetCost;
    previewTokens.textContent = `⇄ ${targetIn} in · ${targetOut} out`;
    previewCost.textContent = `$${targetCost.toFixed(4)}`;
    return;
  }

  const startIn = lastIn;
  const startOut = lastOut;
  const startCost = lastCost;
  const start = performance.now();
  const duration = 280;

  function step(now) {
    const t = Math.min(1, (now - start) / duration);
    const ease = 1 - Math.pow(1 - t, 3);
    const curIn = Math.round(startIn + (targetIn - startIn) * ease);
    const curOut = Math.round(startOut + (targetOut - startOut) * ease);
    const curCost = startCost + (targetCost - startCost) * ease;
    previewTokens.textContent = `⇄ ${curIn} in · ${curOut} out`;
    previewCost.textContent = `$${curCost.toFixed(4)}`;
    if (t < 1) {
      metricsFrame = requestAnimationFrame(step);
    } else {
      lastIn = targetIn;
      lastOut = targetOut;
      lastCost = targetCost;
    }
  }
  metricsFrame = requestAnimationFrame(step);
}

function renderPreview(animate = false) {
  const item = previewData[activeAction];
  if (!item || !previewOutput) return;

  actionChips.forEach((chip) => {
    const selected = chip.dataset.action === activeAction;
    chip.classList.toggle("active", selected);
    chip.setAttribute("aria-selected", selected ? "true" : "false");
  });
  positionActionIndicator();

  previewOutput.textContent = "";
  if (item.showsDiff && showChanges) {
    let segIdx = 0;
    item.segments.forEach((seg) => {
      if (seg.t === "eq") {
        previewOutput.appendChild(document.createTextNode(seg.v));
      } else {
        const span = document.createElement("span");
        span.className = seg.t === "del" ? "diff-del" : "diff-add";
        if (animate && !reducedMotion) {
          span.classList.add("diff-anim");
          span.style.setProperty("--seg-i", String(segIdx++));
        }
        span.textContent = seg.v;
        previewOutput.appendChild(span);
      }
    });
  } else {
    const span = document.createElement("span");
    if (animate && !reducedMotion) span.className = "diff-anim";
    span.textContent = item.result;
    previewOutput.appendChild(span);
  }

  animateMetrics(item.inTokens, item.outTokens, item.cost, animate);

  modeBtn.classList.toggle("hidden", !item.showsDiff);
  modeBtn.textContent = showChanges ? "Changes" : "Result";
  modeBtn.setAttribute("aria-pressed", showChanges ? "true" : "false");
}

function resetSelection() {
  clearTimeout(replaceTimer);
  if (!previewSelection) return;
  previewSelection.textContent = originalDraft;
  previewSelection.classList.remove("replaced");
  replaceBtn.textContent = "Replace";
  replaceBtn.classList.remove("success");
}

const popupTablist = document.getElementById("popup-tablist");

actionChips.forEach((chip, index) => {
  chip.addEventListener("click", () => {
    activeAction = chip.dataset.action;
    chip.classList.remove("pressing");
    void chip.offsetWidth;
    chip.classList.add("pressing");
    resetSelection();
    renderPreview(true);
    if (popupTablist && popupTablist.scrollWidth > popupTablist.clientWidth) {
      const targetLeft = Math.max(0, chip.offsetLeft - (popupTablist.clientWidth - chip.offsetWidth) / 2);
      popupTablist.scrollTo({ left: targetLeft, behavior: reducedMotion ? "auto" : "smooth" });
    }
  });

  chip.addEventListener("keydown", (event) => {
    if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
    event.preventDefault();
    const delta = event.key === "ArrowRight" ? 1 : -1;
    const next = actionChips[(index + delta + actionChips.length) % actionChips.length];
    next.focus();
    next.click();
  });
});

if (modeBtn) {
  modeBtn.addEventListener("click", () => {
    showChanges = !showChanges;
    renderPreview(true);
  });
}

if (copyBtn) {
  copyBtn.addEventListener("click", async () => {
    clearTimeout(copyTimer);
    const item = previewData[activeAction];
    const copied = await copyText(item.result);
    if (copied) {
      copyBtn.textContent = "Copied";
      copyBtn.classList.add("success");
    } else {
      copyBtn.textContent = "Select the text";
    }
    copyTimer = setTimeout(() => {
      copyBtn.textContent = "Copy";
      copyBtn.classList.remove("success");
    }, 1600);
  });
}

if (retryBtn) {
  retryBtn.addEventListener("click", () => {
    previewCard.classList.add("refreshing");
    setTimeout(() => {
      previewCard.classList.remove("refreshing");
      renderPreview(true);
    }, 170);
  });
}

if (replaceBtn) {
  replaceBtn.addEventListener("click", () => {
    clearTimeout(replaceTimer);
    const item = previewData[activeAction];
    previewSelection.classList.remove("replaced");
    void previewSelection.offsetWidth;
    previewSelection.textContent = item.result;
    previewSelection.classList.add("replaced");
    replaceBtn.textContent = "Replaced";
    replaceBtn.classList.add("success");
    replaceTimer = setTimeout(resetSelection, 2600);
  });
}

renderPreview(false);

// Interactive "Newest models first" picker synced with the popup header pill.
const modelRows = Array.from(document.querySelectorAll(".model-row"));
const pickerHighlight = document.getElementById("picker-highlight");
const popupModelPill = document.getElementById("popup-model-pill");
const popupModelLabel = document.getElementById("popup-model-label");
const popupModelLogo = document.getElementById("popup-model-logo");

function positionPickerHighlight(row) {
  if (!pickerHighlight || !row) return;
  pickerHighlight.style.height = `${row.offsetHeight}px`;
  pickerHighlight.style.transform = `translate3d(0, ${row.offsetTop}px, 0)`;
}

function selectModelRow(row, announce) {
  modelRows.forEach((r) => {
    const selected = r === row;
    r.classList.toggle("selected", selected);
    r.setAttribute("aria-selected", selected ? "true" : "false");
  });
  positionPickerHighlight(row);

  if (announce && popupModelLabel && popupModelLogo) {
    popupModelLabel.textContent = `OpenRouter · ${row.dataset.model}`;
    const useEl = popupModelLogo.querySelector("use");
    if (useEl) useEl.setAttribute("href", `#${row.dataset.logo}`);
    if (popupModelPill) {
      popupModelPill.classList.remove("pop");
      void popupModelPill.offsetWidth;
      popupModelPill.classList.add("pop");
    }
  }
}

modelRows.forEach((row) => {
  row.addEventListener("click", () => selectModelRow(row, true));
  row.addEventListener("keydown", (event) => {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      selectModelRow(row, true);
    }
  });
});

if (modelRows.length > 0) {
  positionPickerHighlight(modelRows[0]);
}

const commandCodes = Array.from(document.querySelectorAll(".command code"));
function updateCommandScrollFade() {
  commandCodes.forEach((el) => {
    const overflows = el.scrollWidth - el.clientWidth > 2;
    const atEnd = el.scrollLeft + el.clientWidth >= el.scrollWidth - 2;
    el.classList.toggle("is-scrollable", overflows && !atEnd);
  });
}
commandCodes.forEach((el) => el.addEventListener("scroll", updateCommandScrollFade, { passive: true }));
updateCommandScrollFade();

window.addEventListener(
  "resize",
  () => {
    positionActionIndicator();
    updateCommandScrollFade();
    const activeRow = modelRows.find((r) => r.classList.contains("selected"));
    if (activeRow) positionPickerHighlight(activeRow);
  },
  { passive: true }
);

// Animated count-up for usage metric cards on reveal.
let usageAnimated = false;
function animateUsageCounters() {
  if (usageAnimated || reducedMotion) return;
  usageAnimated = true;
  document.querySelectorAll("[data-count-to]").forEach((el) => {
    const target = parseFloat(el.dataset.countTo);
    const decimals = parseInt(el.dataset.countDecimals || "0", 10);
    const prefix = el.dataset.countPrefix || "";
    const suffix = el.dataset.countSuffix || "";
    const start = performance.now();
    const duration = 700;
    function step(now) {
      const t = Math.min(1, (now - start) / duration);
      const ease = 1 - Math.pow(1 - t, 3);
      el.textContent = `${prefix}${(target * ease).toFixed(decimals)}${suffix}`;
      if (t < 1) requestAnimationFrame(step);
      else el.textContent = `${prefix}${target.toFixed(decimals)}${suffix}`;
    }
    requestAnimationFrame(step);
  });
}

// Scroll-triggered staggered reveals (elements already in view stay immediately visible).
const revealNodes = Array.from(document.querySelectorAll(".reveal"));
if (!reducedMotion && "IntersectionObserver" in window) {
  const vh = window.innerHeight;
  const pendingNodes = [];
  revealNodes.forEach((el) => {
    const rect = el.getBoundingClientRect();
    if (rect.top > vh * 0.96) {
      el.classList.add("reveal-pending", "reveal-active");
      pendingNodes.push(el);
    } else if (el.id === "usage-bento") {
      animateUsageCounters();
    }
  });

  if (pendingNodes.length > 0) {
    const observer = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (!entry.isIntersecting) return;
          const target = entry.target;
          target.classList.remove("reveal-pending");
          if (target.id === "usage-bento") animateUsageCounters();
          setTimeout(() => target.classList.remove("reveal-active"), 850);
          observer.unobserve(target);
        });
      },
      { threshold: 0.05, rootMargin: "0px 0px 80px 0px" }
    );
    pendingNodes.forEach((el) => observer.observe(el));
  }
}
