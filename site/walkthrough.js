"use strict";

// Walk through a unique-label click without requesting any desktop permissions.
(() => {
  const tour = document.querySelector(".walkthrough");
  const stages = tour.querySelectorAll("[data-stage]");
  const advance = tour.querySelector("#advance");
  const decline = tour.querySelector("#decline");
  const frames = {
    ask:      ["On device", "#icon-mic", "“Click Downloads”", "Find label", "match"],
    match:    ["One match", "#icon-focus", "Found Downloads", "Review", "review"],
    review:   ["Review", "#icon-shield", "Click Downloads?", "Allow once", "opened"],
    opened:   ["Done", "#icon-check", "Downloads opened", "Replay", "ask"],
    canceled: ["Stopped", "#icon-cross", "Canceled. No click sent.", "Replay", "ask"],
  };

  function show(phase) {
    const [label, icon, message, action] = frames[phase];
    tour.dataset.phase = phase;
    const stage = phase === "opened" || phase === "canceled" ? "review" : phase;
    for (const step of stages) {
      step.setAttribute("aria-pressed", String(step.dataset.stage === stage));
    }
    tour.querySelector("#phase").textContent = label;
    tour.querySelector("#feedback").textContent = message;
    tour.querySelector(".assistant-line use").setAttribute("href", icon);
    advance.querySelector("span").textContent = action;
    advance.querySelector("use").setAttribute("href", phase === "review" ? "#icon-check" :
      action === "Replay" ? "#icon-reset" : "#icon-arrow");
    decline.hidden = phase !== "review";
  }

  for (const step of stages) {
    step.addEventListener("click", () => show(step.dataset.stage));
  }
  advance.addEventListener("click", () => show(frames[tour.dataset.phase][4]));
  decline.addEventListener("click", () => {
    show("canceled");
    advance.focus({ preventScroll: true });
  });
})();
