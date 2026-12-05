import { initEffects } from "./effects.js";
import { initStage } from "./stage.js";

const roles = {
  lumen: [
    "Everything",
    "productivity.",
    "One board, every kind of card. Each of these comes from a different way of working. Pick yours to see the whole set.",
  ],
  life: [
    "Life",
    "game plan.",
    "A full day, laid out before it starts: the plan, the lists, the kid details, and a quick answer when you need one.",
  ],
  builder: [
    "Builder",
    "command center.",
    "Agents, shells, and the long prompt you keep rewriting. Laid out your way, above your editor.",
  ],
  marketer: [
    "Marketer",
    "brand voice.",
    "Your voice, your assets, and a row of AI tasks that already know both.",
  ],
  designer: [
    "Designer",
    "taste.",
    "Palette, type, logo files, and a second pair of eyes. Kept in neat rows above the artwork.",
  ],
  seller: [
    "Seller",
    "talk tracks.",
    "Talking points pinned beside the call. Your link, your deck, and the follow-up one click away.",
  ],
  writer: [
    "Writer",
    "best lines.",
    "An outline, a voice, a drawer of ideas, and someone to ask for the right word.",
  ],
  leader: [
    "Leader",
    "next decision.",
    "Your day, your three priorities, and the context behind each decision. In reach while you are still on the call.",
  ],
  gamer: [
    "Gamer",
    "quest log.",
    "The boss page, the crafting list, your own notes, and a quick second opinion. Over the game, gone in a keystroke.",
  ],
};
const stage = initStage(document.querySelector("#stage"));
const effects = initEffects(document);
const announcement = document.querySelector("#site-announcement");
const roleButtons = [...document.querySelectorAll("[data-pick]")];

// Hover, keyboard focus and touch press are specific intent, not idle preloading.
// Preparation never changes the selected theme or mounts an inactive workspace.
document.querySelectorAll('[data-pick], [data-theme-pick]').forEach((button) => {
  const prepare = () => stage.prepare(button.dataset.pick || button.dataset.themePick);
  button.addEventListener('pointerenter', prepare, { passive: true });
  button.addEventListener('focus', prepare);
  button.addEventListener('pointerdown', prepare, { passive: true });
});

function selectRole(role) {
  if (!roles[role] || document.body.dataset.role === role) return;
  document.body.dataset.role = role;
  const [label, word, pitch] = roles[role];
  const headline = document.querySelector("[data-word]");
  headline.textContent = word;
  headline.classList.toggle("sm-foiltext", role === "lumen");
  document.querySelector("[data-pitch]").textContent = pitch;
  roleButtons.forEach((button) => {
    const active = button.dataset.pick === role;
    button.classList.toggle("sm-on", active);
    button.setAttribute("aria-pressed", String(active));
  });
  document
    .querySelectorAll("[data-theme-pick]")
    .forEach((button) =>
      button.setAttribute(
        "aria-pressed",
        String(button.dataset.themePick === role),
      ),
    );
  document.dispatchEvent(new CustomEvent("summon:role", { detail: { role } }));
  document.querySelector('meta[name="theme-color"]').content =
    role === "marketer" ? "#2747f5" : role === "gamer" ? "#1b201e" : "#ffffff";
  announcement.textContent = `${label} theme selected. ${word}`;
}
roleButtons.forEach((button) =>
  button.addEventListener("click", () => selectRole(button.dataset.pick)),
);
document
  .querySelectorAll("[data-theme-pick]")
  .forEach((button) =>
    button.addEventListener("click", () =>
      selectRole(button.dataset.themePick),
    ),
  );
document.querySelector(".role-tabs").addEventListener("keydown", (event) => {
  const index = roleButtons.indexOf(document.activeElement);
  if (
    index < 0 ||
    !["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)
  )
    return;
  event.preventDefault();
  const next =
    event.key === "Home"
      ? 0
      : event.key === "End"
        ? roleButtons.length - 1
        : (index + (event.key === "ArrowRight" ? 1 : -1) + roleButtons.length) %
          roleButtons.length;
  roleButtons[next].focus();
  selectRole(roleButtons[next].dataset.pick);
});

document
  .querySelector("[data-summon]")
  .addEventListener("click", () => stage.toggle());
document.querySelector("#try-summon").addEventListener("click", () => {
  document
    .querySelector("#stage")
    .scrollIntoView({
      block: "center",
      behavior: matchMedia("(prefers-reduced-motion: reduce)").matches
        ? "instant"
        : "smooth",
    });
  stage.toggle();
});
// This keyboard demo only handles its own shortcut; typing and browser shortcuts stay untouched.
document.addEventListener("keydown", (event) => {
  if (
    event.target.closest('input, textarea, select, [contenteditable="true"]') ||
    event.repeat
  )
    return;
  if (
    event.ctrlKey &&
    !event.altKey &&
    !event.metaKey &&
    event.code === "Space"
  ) {
    event.preventDefault();
    stage.toggle();
  }
});

const examples = {
  snippet: [
    "In the foundation",
    "Good words deserve a second use.",
    "Keep your prompts, replies, and recurring instructions in Snippet cards. Reference another snippet with @, and update the shared words in one place.",
    '<span class="sm-type">Snippet</span><h4 class="sm-title">A thoughtful review</h4><div class="example-well">Review this change using <span class="reference-pill">@Our standards</span>.<br><br>Be specific. Explain the tradeoffs. Start with the most useful finding.</div><span class="sm-type">One source. Every reference stays current.</span>',
  ],
  terminal: [
    "In the Direct editions",
    "Your command line. In the right place.",
    "Keep a real terminal beside the work it supports. Start a dev server, check a build, or run your next command without hunting through terminal tabs.",
    '<span class="sm-type">Terminal · example</span><h4 class="sm-title">The local project</h4><div class="terminal-example"><span>~/projects/good-idea</span><br><b>$ npm run dev</b><br>Server ready.<br><br>Local: localhost:3000<br><b>▍</b></div>',
  ],
  browser: [
    "In the foundation",
    "The page you always come back to.",
    "Keep a persistent browser on your board. Your local preview, your documentation, or the reference you need while you work, without rebuilding a pile of tabs.",
    '<span class="sm-type">Browser · example</span><h4 class="sm-title">Project notes</h4><div class="browser-address">docs / getting-started</div><div class="browser-content"><h5>Pick up where you left off.</h5><p>The useful page, right beside the useful command.</p></div>',
  ],
  ai: [
    "Planned expansion",
    "Give your AI the context once.",
    "The plan: reusable AI tasks and quick chats with your preferred providers, local models, or coding-agent subscriptions. Bring the brief, the project, and the tools together in one card.",
    '<span class="sm-type">AI task · concept preview</span><h4 class="sm-title">A second pair of eyes</h4><div class="example-well"><span class="reference-pill">@Our standards</span><br><br>Review the change. Look for what matters, and explain why.</div><span class="sm-select">Your preferred model</span>',
  ],
  workbench: [
    "Planned expansion",
    "Make room for the rest of your day.",
    "Notes, repeatable checklists, files, launchers, and multi-step macros are designed to share one board. Each card does a small job; together they become your way of working.",
    '<span class="sm-type">Checklist · concept preview</span><h4 class="sm-title">Ready to share</h4><div class="example-well">☑ Make the useful thing<br>☑ Give it a little polish<br>☐ Send it to someone</div><span class="sm-type">Scratchpad · File board · Launcher · Macro</span>',
  ],
};
document.querySelectorAll("[data-card]").forEach((button) =>
  button.addEventListener("click", () => {
    const [status, title, description, example] = examples[button.dataset.card];
    document
      .querySelectorAll("[data-card]")
      .forEach((item) =>
        item.setAttribute("aria-pressed", String(item === button)),
      );
    document.querySelector("#card-status").textContent = status;
    document.querySelector("#card-title").textContent = title;
    document.querySelector("#card-description").textContent = description;
    // Examples are static, authored site content; no visitor or remote HTML enters this boundary.
    document.querySelector("#card-example").innerHTML =
      `<div class="sm-card">${example}</div>`;
  }),
);
const voices = {
  clear: "Keep it simple. Use short sentences. Get to the useful part.",
  warm: "Write like a helpful friend. Be thoughtful, be specific, and leave room for a little warmth.",
};
document.querySelectorAll("[data-voice]").forEach((button) =>
  button.addEventListener("click", () => {
    document
      .querySelectorAll("[data-voice]")
      .forEach((item) =>
        item.setAttribute("aria-pressed", String(item === button)),
      );
    document.querySelector("#voice-source").textContent =
      voices[button.dataset.voice];
    document.querySelector("#voice-output").textContent =
      voices[button.dataset.voice];
    announcement.textContent = "Both snippets now use the updated voice.";
  }),
);
// Restore event-driven effects when returning through the browser's back-forward cache.
window.addEventListener("pagehide", (event) => {
  if (!event.persisted) {
    stage.destroy();
    effects();
  }
});
