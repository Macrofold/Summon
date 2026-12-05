import { chromium } from "@playwright/test";
import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

// Run against an already-built, otherwise-idle preview on port 4173. A fresh
// browser context owns each scenario; no production source or user data changes.
// Usage: node scripts/benchmark-themes.mjs [output.json]
// THEME_BENCH_CASES optionally selects comma-separated scenario names.
// THEME_BENCH_CSS applies a diagnostic-only override, recorded in the output.
const baseURL = "http://127.0.0.1:4173";
const output = resolve(
  process.argv[2] || join(tmpdir(), "summon-theme-results.json"),
);
if (process.argv.length > 3) {
  throw new Error("Usage: node scripts/benchmark-themes.mjs [output.json]");
}
const cssOverride = process.env.THEME_BENCH_CSS || "";
const root = fileURLToPath(new URL("../dist/", import.meta.url));
const files = ["index.html", "styles.css", "main.js", "stage.js", "effects.js"];

// Detect changes to the measured core bundle while a run is in progress. This
// fingerprint does not cover role fragments or images; retain the Git ref too.
async function fingerprint() {
  const hash = createHash("sha256");
  for (const file of files) hash.update(await readFile(join(root, file)));
  return hash.digest("hex");
}

const scenarios = [
  { name: "desktop-normal", width: 1440, cpu: 1, latency: 0 },
  { name: "mobile-normal", width: 390, cpu: 1, latency: 0 },
  { name: "desktop-cpu4", width: 1440, cpu: 4, latency: 0 },
  { name: "mobile-cpu4", width: 390, cpu: 4, latency: 0 },
  { name: "mobile-cpu4-rtt150", width: 390, cpu: 4, latency: 150 },
  { name: "touch-mobile-cpu4-rtt150", width: 390, cpu: 4, latency: 150, touch: true },
];
const requested = process.env.THEME_BENCH_CASES?.split(",");
if (requested?.some((name) => !scenarios.some((item) => item.name === name))) {
  throw new Error(`Unknown THEME_BENCH_CASES value: ${requested.join(",")}`);
}
const cases = scenarios.filter((item) => !requested || requested.includes(item.name));
const roles = [
  "life", "builder", "marketer", "designer", "seller", "writer", "leader", "gamer", "lumen",
];
const result = {
  cssOverride,
  createdAt: new Date().toISOString(),
  baseURL,
  builtFingerprint: await fingerprint(),
  fingerprintFiles: files,
  method: {
    click: "Playwright real pointer click after 40ms hover; timing starts in capture listener and ends after target handlers at document bubble.",
    stage: "MutationObserver detects selected stage after DOM insertion; stagePaintMs is two rAFs after insertion, a paint opportunity rather than a pixel timestamp.",
    image: "img.decode() resolves, then two rAFs estimate its next paint opportunity; decode instrumentation may advance decode scheduling.",
    cards: "Current stage card arrival animations finish, then two rAFs allow presentation.",
    fonts: "document.fonts.ready sampled after two rAFs from click; resources list reveals actual new font requests.",
    cache: "Fresh browser context per case. Initial Everything is fully loaded first; first means first role selection within that page, not an empty global font cache. Lumen is already loaded initially. Repeat is a second pass in the same page.",
    viewport: "1440px and 390px desktop viewports, 1000px high, device scale 1, pointer input. The mobile scenario names mean narrow width; they do not simulate touch input or physical phones.",
    touch: "The separate touch-mobile scenario uses isMobile/hasTouch, taps without pre-hover, and the same 390px width, 4x CPU and 150ms latency. It has no paired touch baseline.",
    cpu: "Chrome CDP CPU throttling, not physical low-end hardware.",
    latency: "150ms CDP request latency, 100Mbps download/upload to isolate latency from bandwidth.",
    metrics: "CDP cumulative metrics delta from immediately before real click until all measured phases finish; includes browser action dispatch overhead. Long tasks and rAF frame gaps limited to measured interval.",
  },
  cases: [],
};

// The production test suite also uses installed Chrome; no machine-specific
// executable path or bundled runtime path is required by this script.
const browser = await chromium.launch({ channel: "chrome", headless: true });
result.browserVersion = browser.version();
try {
  for (const scenario of cases) {
    const context = await browser.newContext({
      viewport: { width: scenario.width, height: 1000 },
      deviceScaleFactor: 1,
      isMobile: Boolean(scenario.touch),
      hasTouch: Boolean(scenario.touch),
    });
    const page = await context.newPage();
    const errors = [];
    page.on("pageerror", (error) => errors.push(error.message));
    const cdp = await context.newCDPSession(page);
    await cdp.send("Performance.enable");
    await cdp.send("Emulation.setCPUThrottlingRate", { rate: scenario.cpu });
    if (scenario.latency) {
      await cdp.send("Network.enable");
      await cdp.send("Network.emulateNetworkConditions", {
        offline: false,
        latency: scenario.latency,
        downloadThroughput: 12_500_000,
        uploadThroughput: 12_500_000,
        connectionType: "wifi",
      });
    }

    await page.addInitScript(() => {
      const longTasks = [];
      new PerformanceObserver((list) => {
        longTasks.push(...list.getEntries().map((entry) => ({
          start: entry.startTime,
          duration: entry.duration,
        })));
      }).observe({ type: "longtask", buffered: true });
      const eventTimings = [];
      try {
        new PerformanceObserver((list) => {
          eventTimings.push(...list.getEntries()
            .filter((entry) => entry.name === "click")
            .map((entry) => ({
              start: entry.startTime,
              duration: entry.duration,
              inputDelay: entry.processingStart - entry.startTime,
              processing: entry.processingEnd - entry.processingStart,
            })));
        }).observe({ type: "event", buffered: true, durationThreshold: 16 });
      } catch {
        // Event Timing is optional; the capture/bubble interval remains measured.
      }
      const paint = () => new Promise((resolvePaint) => {
        requestAnimationFrame(() => requestAnimationFrame(() => {
          resolvePaint(performance.now());
        }));
      });
      const state = { active: null, results: [], longTasks, eventTimings };
      window.__themeBench = state;
      document.addEventListener("click", (event) => {
        const role = event.target.closest("[data-pick]")?.dataset.pick;
        if (!role || !state.armed) return;
        const row = {
          role,
          phase: state.armed,
          start: performance.now(),
          frameGaps: [],
        };
        state.active = row;
        state.armed = null;
        let previous;
        function frame(time) {
          if (state.active !== row) return;
          if (previous !== undefined) row.frameGaps.push(time - previous);
          previous = time;
          requestAnimationFrame(frame);
        }
        requestAnimationFrame(frame);
        row.fontPromise = paint()
          .then(() => document.fonts.ready)
          .then(() => { row.fontReadyMs = performance.now() - row.start; });
      }, true);
      document.addEventListener("click", (event) => {
        const row = state.active;
        if (row && event.target.closest("[data-pick]")?.dataset.pick === row.role) {
          row.handlerMs = performance.now() - row.start;
        }
      });
      document.addEventListener("DOMContentLoaded", () => {
        const viewport = document.querySelector("#stage .stage-viewport");
        new MutationObserver(() => {
          const row = state.active;
          const scene = viewport.querySelector("[data-stage]");
          if (!row || row.stageInsertedMs !== undefined || scene?.dataset.stage !== row.role) return;
          row.stageInsertedMs = performance.now() - row.start;
          row.domNodes = scene.querySelectorAll("*").length;
          const image = scene.querySelector(".sm-wallpaper");
          const imagePromise = image.decode().then(async () => {
            row.imageDecodedMs = performance.now() - row.start;
            row.imageSource = image.currentSrc;
            row.imagePaintMs = (await paint()) - row.start;
          }).catch((error) => { row.imageError = error.message; });
          const cardsPromise = paint().then(async (time) => {
            row.stagePaintMs = time - row.start;
            const animations = [...scene.querySelectorAll(".sm-placed")]
              .flatMap((element) => element.getAnimations());
            row.cardAnimations = animations.map((animation) => {
              const { duration, delay, endTime } = animation.effect.getComputedTiming();
              return { name: animation.animationName, duration, delay, endTime };
            });
            await Promise.all(animations.map((animation) => animation.finished.catch(() => {})));
            row.cardsSettledMs = (await paint()) - row.start;
          });
          Promise.all([imagePromise, cardsPromise, row.fontPromise]).then(() => {
            row.end = performance.now();
            row.totalMs = row.end - row.start;
            row.resources = performance.getEntriesByType("resource")
              .filter((entry) => entry.startTime >= row.start)
              .map((entry) => ({
                name: entry.name.split("/").slice(-2).join("/"),
                type: entry.initiatorType,
                startMs: entry.startTime - row.start,
                endMs: entry.responseEnd - row.start,
                duration: entry.duration,
                transferSize: entry.transferSize,
                decodedBodySize: entry.decodedBodySize,
              }));
            row.longTasks = longTasks
              .filter((entry) => entry.start >= row.start && entry.start < row.end)
              .map((entry) => ({ startMs: entry.start - row.start, duration: entry.duration }));
            row.eventTiming = eventTimings.findLast((entry) =>
              entry.start >= row.start - 20 && entry.start <= row.start + 20) || null;
            row.maxFrameGapMs = Math.max(0, ...row.frameGaps);
            delete row.frameGaps;
            delete row.fontPromise;
            state.results.push(row);
            state.active = null;
          });
        }).observe(viewport, { childList: true, subtree: true });
        state.ready = true;
      });
    });

    await page.goto(baseURL, { waitUntil: "networkidle" });
    if (cssOverride) await page.addStyleTag({ content: cssOverride });
    await page.waitForFunction(() => window.__themeBench?.ready);
    await page.evaluate(() => document.fonts.ready);
    await page.waitForTimeout(450);
    const initialResources = await page.evaluate(() =>
      performance.getEntriesByType("resource").map((entry) => ({
        name: entry.name.split("/").slice(-2).join("/"),
        type: entry.initiatorType,
        transferSize: entry.transferSize,
      })));
    const rows = [];
    let count = 0;
    for (const phase of ["first", "repeat"]) {
      for (const role of roles) {
        const button = page.locator(`[data-pick="${role}"]`);
        if (scenario.touch) {
          await button.scrollIntoViewIfNeeded();
        } else {
          await button.hover();
          await page.waitForTimeout(40);
        }
        await page.evaluate((phase) => { window.__themeBench.armed = phase; }, phase);
        const before = Object.fromEntries((await cdp.send("Performance.getMetrics"))
          .metrics.map((metric) => [metric.name, metric.value]));
        if (scenario.touch) await button.tap({ force: true });
        else await button.click({ force: true });
        await page.waitForFunction((n) => window.__themeBench.results.length > n, count, { timeout: 12_000 });
        const after = Object.fromEntries((await cdp.send("Performance.getMetrics"))
          .metrics.map((metric) => [metric.name, metric.value]));
        const row = await page.evaluate((n) => window.__themeBench.results[n], count++);
        if (row.imageError) {
          throw new Error(`${scenario.name}/${role}: image did not decode: ${row.imageError}`);
        }
        row.metrics = {};
        for (const metric of [
          "LayoutDuration", "RecalcStyleDuration", "ScriptDuration", "TaskDuration", "LayoutCount", "RecalcStyleCount",
        ]) {
          row.metrics[metric] = after[metric] - before[metric];
        }
        rows.push(row);
      }
    }
    result.cases.push({ ...scenario, rows, initialResources, errors });
    const summary = { case: scenario.name };
    for (const phase of ["first", "repeat"]) {
      const selected = rows.filter((row) => row.phase === phase);
      summary[phase] = {
        handlerMax: Math.max(...selected.map((row) => row.handlerMs)),
        stageMax: Math.max(...selected.map((row) => row.stageInsertedMs)),
        imagePaintMax: Math.max(...selected.map((row) => row.imagePaintMs)),
        settledMax: Math.max(...selected.map((row) => row.cardsSettledMs)),
        longTasks: selected.flatMap((row) => row.longTasks).length,
      };
    }
    console.log(JSON.stringify(summary));
    await writeFile(output, JSON.stringify(result, null, 2));
    await context.close();
  }
  result.finishedAt = new Date().toISOString();
  result.finalBuiltFingerprint = await fingerprint();
  result.builtChangedDuringRun = result.builtFingerprint !== result.finalBuiltFingerprint;
  await writeFile(output, JSON.stringify(result, null, 2));
  console.log(`Saved ${output}; builtChangedDuringRun=${result.builtChangedDuringRun}`);
  if (result.builtChangedDuringRun) {
    throw new Error("The core build changed during measurement; saved results are not a stable comparison.");
  }
} finally {
  // A failed assertion or unavailable preview must not leave Chrome running.
  await browser.close();
}
