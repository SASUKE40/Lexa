// Segmented appearance switcher: automatic, light, or dark.
const themeButtons = document.querySelectorAll(".theme-btn");

function applyTheme(theme) {
  if (theme === "auto") {
    delete document.documentElement.dataset.theme;
  } else {
    document.documentElement.dataset.theme = theme;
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
    tokens: "⇄ 148 in · 34 out",
    cost: "$0.0001",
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
    tokens: "⇄ 312 in · 26 out",
    cost: "$0.0002",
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
    tokens: "⇄ 162 in · 28 out",
    cost: "$0.0001",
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
    tokens: "⇄ 158 in · 19 out",
    cost: "$0.0001",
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
    tokens: "⇄ 164 in · 37 out",
    cost: "$0.0001",
    result:
      "Hola equipo, hay un breve retraso en el lanzamiento porque encontramos un error en la página de pago. Enviaré una actualización mañana.",
    segments: [],
  },
};

const actionChips = Array.from(document.querySelectorAll(".action-chip"));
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

function renderPreview() {
  const item = previewData[activeAction];
  if (!item || !previewOutput) return;

  actionChips.forEach((chip) => {
    const selected = chip.dataset.action === activeAction;
    chip.classList.toggle("active", selected);
    chip.setAttribute("aria-selected", selected ? "true" : "false");
  });

  previewOutput.textContent = "";
  if (item.showsDiff && showChanges) {
    item.segments.forEach((seg) => {
      if (seg.t === "eq") {
        previewOutput.appendChild(document.createTextNode(seg.v));
      } else {
        const span = document.createElement("span");
        span.className = seg.t === "del" ? "diff-del" : "diff-add";
        span.textContent = seg.v;
        previewOutput.appendChild(span);
      }
    });
  } else {
    previewOutput.textContent = item.result;
  }

  previewTokens.textContent = item.tokens;
  previewCost.textContent = item.cost;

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

actionChips.forEach((chip, index) => {
  chip.addEventListener("click", () => {
    activeAction = chip.dataset.action;
    resetSelection();
    renderPreview();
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
    renderPreview();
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
    }, 180);
  });
}

if (replaceBtn) {
  replaceBtn.addEventListener("click", () => {
    clearTimeout(replaceTimer);
    const item = previewData[activeAction];
    previewSelection.textContent = item.result;
    previewSelection.classList.add("replaced");
    replaceBtn.textContent = "Replaced";
    replaceBtn.classList.add("success");
    replaceTimer = setTimeout(resetSelection, 2600);
  });
}

renderPreview();
