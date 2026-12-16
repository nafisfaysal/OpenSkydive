"use strict";

const byId = id => document.getElementById(id);
const menu = byId("links");
const toggle = byId("nav-toggle");

function setMenu(open) {
  toggle.setAttribute("aria-expanded", String(open));
  toggle.setAttribute("aria-label", open ? "Close menu" : "Open menu");
  menu.classList.toggle("open", open);
}

toggle.addEventListener("click", event => {
  const opening = !menu.classList.contains("open");
  setMenu(opening);
  if (opening && event.detail === 0) menu.querySelector("a").focus();
});
document.addEventListener("click", event => {
  if (!toggle.contains(event.target)) setMenu(false);
});
document.addEventListener("keydown", event => {
  if (event.key === "Escape" && menu.classList.contains("open")) {
    setMenu(false);
    toggle.focus();
  }
});
document.addEventListener("focusin", event => {
  if (!menu.contains(event.target) && event.target !== toggle) setMenu(false);
});

// If native dialogs are unavailable, every trigger still links to the relevant resource.
const movie = byId("movie");
const video = movie.querySelector("video");
const setup = byId("setup");
const planner = byId("planner");
const copy = byId("copy");
const guide = "https://github.com/nafisfaysal/OpenSkydive/blob/main/docs/GUIDE.md";
const options = {
  apple: {
    name: "Apple Intelligence",
    steps: "Enable Apple Intelligence on a compatible Mac with macOS 26 or later. Choose Apple Intelligence under Settings → Model → Planner.",
    details: "Apple’s on-device model works with text and visible labels. It doesn’t require a separate API key.",
    section: "local-models",
  },
  ollama: {
    name: "Ollama",
    steps: "Start Ollama locally. Run ollama pull qwen3-vl:4b in Terminal. Choose Ollama under Settings → Model → Planner and enter qwen3-vl:4b.",
    details: "The local server receives a screen image, text, and labels. Use a local model and check your Ollama configuration.",
    section: "ollama",
  },
  qwen: {
    name: "Qwen",
    steps: "On Apple silicon, install uv and run ./scripts/setup-qwen.command from the project folder. Reopen the app and choose Qwen under Settings → Model → Planner.",
    details: "Qwen3 4B runs on your Mac with MLX. It uses text, visible labels, and available control roles. You can add Dexter for local visual targeting.",
    section: "local-models",
  },
  openai: { name: "OpenAI", model: "gpt-5.4-mini" },
  claude: { name: "Anthropic Claude", model: "claude-haiku-5-5" },
  gemini: { name: "Google Gemini", model: "gemini-3.5-flash-lite" },
};

function showPlanner(id) {
  const {name, steps, details, section, model} = options[id];
  byId("model-logo").src = "assets/logos/" + id + ".svg";
  byId("planner-title").textContent = name;
  byId("model-intro").textContent = steps ||
    "Choose " + name + " under Settings → Model → Planner. The default model is " + model +
    ". Enter your API key in the Mac app and try sharing just the Practice note first.";
  byId("model-steps").textContent = details ||
    "Cloud planning is optional and may incur costs. With desktop sharing enabled, the provider can receive your entire selected display, instructions, and recent context.";
  byId("model-guide").href = guide + "#" + (section || "cloud-setup");
  planner.showModal();
}

if (typeof setup.showModal === "function") {
  for (const link of document.querySelectorAll("[data-dialog], [data-model]")) {
    link.addEventListener("click", event => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      if (link.dataset.model) {
        showPlanner(link.dataset.model);
      } else if (link.dataset.dialog === "movie") {
        movie.showModal();
        video.currentTime = 0;
        video.play().catch(() => { /* Keep native playback controls available. */ });
      } else {
        setup.showModal();
      }
    });
  }
  for (const dialog of document.querySelectorAll("dialog")) {
    dialog.querySelector("[data-close]").addEventListener("click", () => dialog.close());
    dialog.addEventListener("click", event => {
      const rect = dialog.getBoundingClientRect();
      if (event.target === dialog && (event.clientX < rect.left || event.clientX > rect.right ||
          event.clientY < rect.top || event.clientY > rect.bottom)) dialog.close();
    });
  }
  movie.addEventListener("close", () => video.pause());
}

let clearCopy;
copy.addEventListener("click", async () => {
  const commands = byId("commands");
  const label = copy.querySelector("span");
  clearTimeout(clearCopy);
  try {
    await navigator.clipboard.writeText(commands.textContent);
    label.textContent = "Copied";
    copy.querySelector("use").setAttribute("href", "#icon-check");
  } catch {
    const range = document.createRange();
    range.selectNodeContents(commands);
    const selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    label.textContent = "Selected · copy manually";
  }
  clearCopy = setTimeout(() => {
    label.textContent = "Copy";
    copy.querySelector("use").setAttribute("href", "#icon-copy");
  }, 3000);
});

// This is a self-contained sample, with the same two toggles as PracticeBoard.
const favorite = byId("favorite");
const color = byId("color");
const commands = document.querySelectorAll("[data-command]");
let starred = false;
let blue = false;

function runExample(action) {
  if (action === "reset") starred = blue = false;
  if (action === "favorite" || action === "change") starred = !starred;
  if (action === "color" || action === "change") blue = !blue;
  for (const button of commands) {
    button.setAttribute("aria-pressed", String(action === button.dataset.command));
  }
  favorite.classList.toggle("marked", action === "show");
  color.classList.toggle("marked", action === "point");
  favorite.setAttribute("aria-pressed", String(starred));
  document.querySelector(".summary").classList.toggle("starred", starred);
  const shade = blue ? "Blue" : "Peach";
  const state = starred ? "Starred" : "Unstarred";
  document.querySelector(".note").dataset.color = shade;
  byId("color-state").textContent = shade;
  byId("favorite-state").textContent = state;
  byId("result").textContent = {
    show: "Circled “Star”",
    change: "Two clicks · " + state + " · " + shade,
    point: "Circled “Color”",
    color: "Changed to " + shade.toLowerCase(),
    favorite: state + " the note",
    reset: "Practice note reset",
  }[action];
}

for (const button of commands) {
  button.addEventListener("click", () => runExample(button.dataset.command));
}
for (const button of [favorite, color, byId("reset")]) {
  button.addEventListener("click", () => runExample(button.id));
}
