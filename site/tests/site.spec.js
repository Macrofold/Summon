import { test, expect } from "@playwright/test";
const roles = [
  "lumen",
  "life",
  "builder",
  "marketer",
  "designer",
  "seller",
  "writer",
  "leader",
  "gamer",
];

for (const width of [1440, 768, 390, 320]) {
  test(`all role previews stay usable at ${width}px`, async ({ page }) => {
    // One test visits all nine roles; individual assertions keep their normal timeout.
    test.setTimeout(60_000);
    await page.setViewportSize({ width, height: 900 });
    const errors = [];
    const requests = [];
    const responseTypes = new Map();
    page.on("pageerror", (error) => errors.push(error.message));
    page.on("request", (request) => requests.push(request.url()));
    page.on("response", (response) => {
      responseTypes.set(response.url(), response.headers()["content-type"]);
    });
    await page.goto("/");
    for (const role of roles) {
      await page.locator(`[data-pick="${role}"]`).click();
      await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
        "data-stage",
        role,
      );
      await expect(page.locator(`[data-pick="${role}"]`)).toHaveAttribute(
        "aria-pressed",
        "true",
      );
      await expect(page.locator("#stage .sm-window, #stage .sm-menubar")).toHaveCount(0);
      const image = page.locator("#stage .sm-wallpaper");
      await expect
        .poll(() =>
          image.evaluate((image) => image.complete && image.naturalWidth > 0),
        )
        .toBe(true);
      const currentSource = await image.evaluate((image) => image.currentSrc);
      const size = role === "gamer" ? "desktop"
        : width <= 600 ? "mobile" : width <= 900 ? "tablet" : "desktop";
      expect(new URL(currentSource).pathname).toBe(
        `/assets/backgrounds/${role}-${size}.webp`,
      );
      expect(responseTypes.get(currentSource)).toBe("image/webp");
      const roleRequests = requests.filter((url) =>
        url.includes(`/assets/backgrounds/${role}-`),
      );
      expect(roleRequests).toEqual([currentSource]);
      if (role === "gamer") {
        const imageBounds = await image.boundingBox();
        const viewportBounds = await page.locator("#stage .stage-viewport").boundingBox();
        expect(Math.abs(imageBounds.x - viewportBounds.x)).toBeLessThan(1);
        expect(Math.abs(imageBounds.y - viewportBounds.y)).toBeLessThan(1);
        expect(Math.abs(imageBounds.width - viewportBounds.width)).toBeLessThan(1);
        expect(Math.abs(imageBounds.height - viewportBounds.height)).toBeLessThan(1);
      }
      expect(
        await page.evaluate(
          () => document.documentElement.scrollWidth <= innerWidth,
        ),
      ).toBe(true);
      if (width <= 900) {
        const cards = page.locator("#stage .sm-placed");
        await cards.last().focus();
        await expect(cards.last()).toBeInViewport();
      }
    }
    expect(requests.filter((url) => url.includes("/assets/wallpapers/"))).toEqual([]);
    expect(errors).toEqual([]);
  });
}

test("summon shortcut restores focus and hides cards from interaction", async ({
  page,
}) => {
  await page.goto("/");
  await page.locator("#stage .sm-placed").first().focus();
  await page.keyboard.press("Escape");
  await expect(page.locator(".stage-toggle")).toBeFocused();
  await expect(page.locator(".stage-toggle")).toHaveAttribute(
    "aria-expanded",
    "false",
  );
  await expect(page.locator("#stage .sm-veil")).toHaveAttribute("inert", "");
  await page.keyboard.press("Control+Space");
  await expect(page.locator(".stage-toggle")).toHaveAttribute(
    "aria-expanded",
    "true",
  );
});

test("card explorer, live composition, theme choices and FAQ respond", async ({
  page,
}) => {
  await page.goto("/");
  await page.locator('[data-card="terminal"]').click();
  await expect(page.locator("#card-title")).toContainText("command line");
  await page.locator('[data-voice="warm"]').click();
  await expect(page.locator("#voice-output")).toHaveText(
    await page.locator("#voice-source").textContent(),
  );
  await expect(page.locator("#voice-output")).toContainText("helpful friend");
  await page.locator('[data-theme-pick="gamer"]').click();
  await expect(page.locator("body")).toHaveAttribute("data-role", "gamer");
  const question = page.locator("details").first();
  await question.locator("summary").click();
  await expect(question).toHaveAttribute("open", "");
});

test("failed preview preserves the current cards and retry recovers", async ({
  page,
}) => {
  await page.route("**/stages/writer.html", (route) =>
    route.fulfill({ status: 503, body: "Unavailable" }),
  );
  await page.goto("/");
  await page.locator('[data-pick="writer"]').click();
  await expect(page.getByRole("button", { name: "Try again" })).toBeVisible();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
    "data-stage",
    "lumen",
  );
  await page.unroute("**/stages/writer.html");
  await page.getByRole("button", { name: "Try again" }).click();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
    "data-stage",
    "writer",
  );
});

test("rapid role changes cannot replace the newest selection with stale content", async ({
  page,
}) => {
  let release;
  const pending = new Promise((resolve) => {
    release = resolve;
  });
  await page.route("**/stages/life.html", async (route) => {
    await pending;
    await route.continue();
  });
  await page.goto("/");
  await page.locator('[data-pick="life"]').click();
  await page.locator('[data-pick="builder"]').click();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
    "data-stage",
    "builder",
  );
  const response = page.waitForResponse("**/stages/life.html");
  release();
  await (await response).finished();
  await page.evaluate(() =>
    new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve))),
  );
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
    "data-stage",
    "builder",
  );
});

for (const intent of ["hover", "keyboard focus"]) {
  test(`${intent} prepares a role without selecting it or downloading it again on click`, async ({ page }) => {
    const requests = [];
    page.on("request", (request) => requests.push(request.url()));
    await page.goto("/");
    const button = page.locator('[data-pick="writer"]');
    const prepared = Promise.all([
      page.waitForResponse("**/stages/writer.html"),
      page.waitForResponse("**/assets/backgrounds/writer-desktop.webp"),
    ]);
    if (intent === "hover") await button.hover();
    else await button.focus();
    for (const response of await prepared) {
      expect(response.ok()).toBe(true);
      await response.finished();
    }
    await expect(page.locator("body")).toHaveAttribute("data-role", "lumen");
    await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "lumen");
    await expect(button).toHaveAttribute("aria-pressed", "false");

    await button.click();
    await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "writer");
    await expect(page.locator("#stage .stage-scene")).toHaveCount(1);
    expect(requests.filter((url) => url.endsWith("/stages/writer.html"))).toHaveLength(1);
    expect(requests.filter((url) => url.endsWith("/assets/backgrounds/writer-desktop.webp"))).toHaveLength(1);
  });
}

test("an unavailable background preserves the current stage and retry recovers", async ({ page }) => {
  await page.route("**/assets/backgrounds/writer-desktop.webp", (route) =>
    route.fulfill({ status: 503, body: "Unavailable" }),
  );
  await page.goto("/");
  await page.locator('[data-pick="writer"]').click();
  await expect(page.getByRole("button", { name: "Try again" })).toBeVisible();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "lumen");
  expect(await page.locator("#stage .sm-wallpaper").evaluate((image) =>
    image.complete && image.naturalWidth > 0,
  )).toBe(true);
  await page.unroute("**/assets/backgrounds/writer-desktop.webp");
  await page.getByRole("button", { name: "Try again" }).click();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "writer");
  expect(await page.locator("#stage .sm-wallpaper").evaluate((image) =>
    image.complete && image.naturalWidth > 0,
  )).toBe(true);
});

test("a late image decode cannot replace a newer role selection", async ({ page }) => {
  await page.addInitScript(() => {
    const decode = HTMLImageElement.prototype.decode;
    let release;
    const gate = new Promise((resolve) => { release = resolve; });
    window.releaseLifeBackground = release;
    window.lifeBackgroundDecoded = false;
    // Hold only this browser image operation after its real decode succeeds;
    // the test controls the async boundary without calling the stage internals.
    HTMLImageElement.prototype.decode = function () {
      const result = decode.call(this);
      if (!this.src.endsWith("/assets/backgrounds/life-desktop.webp")) return result;
      return result.then(async () => {
        window.lifeBackgroundDecoded = true;
        await gate;
      });
    };
  });
  await page.goto("/");
  await page.locator('[data-pick="life"]').click();
  await expect.poll(() => page.evaluate(() => window.lifeBackgroundDecoded)).toBe(true);
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "lumen");
  await page.locator('[data-pick="builder"]').click();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "builder");
  await page.evaluate(async () => {
    window.releaseLifeBackground();
    await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
  });
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "builder");
  await expect(page.locator("body")).toHaveAttribute("data-role", "builder");
});

test("resizing during a pending selection waits for the newly matched background", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 1000 });
  await page.addInitScript(() => {
    const decode = HTMLImageElement.prototype.decode;
    const gates = {};
    window.lifeBackgroundDecodes = {};
    for (const variant of ["mobile", "tablet"]) {
      let release;
      const ready = new Promise((resolve) => { release = resolve; });
      gates[variant] = ready;
      window.lifeBackgroundDecodes[variant] = { decoded: false, release };
    }
    // Keep both real decodes pending independently, so resizing cannot pass by
    // mounting a new picture while its newly selected source is still unavailable.
    HTMLImageElement.prototype.decode = function () {
      const result = decode.call(this);
      const variant = this.src.match(/\/assets\/backgrounds\/life-(mobile|tablet)\.webp$/)?.[1];
      if (!variant) return result;
      return result.then(async () => {
        window.lifeBackgroundDecodes[variant].decoded = true;
        await gates[variant];
      });
    };
  });
  const backgrounds = [];
  page.on("request", (request) => {
    if (request.url().includes("/assets/backgrounds/life-")) backgrounds.push(request.url());
  });
  await page.goto("/");
  await page.locator('[data-pick="life"]').click();
  await page.mouse.move(0, 0);
  await expect.poll(() => page.evaluate(() => window.lifeBackgroundDecodes.mobile.decoded)).toBe(true);
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "lumen");

  await page.setViewportSize({ width: 768, height: 1000 });
  await page.evaluate(() => window.lifeBackgroundDecodes.mobile.release());
  await expect.poll(() => page.evaluate(() => window.lifeBackgroundDecodes.tablet.decoded)).toBe(true);
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "lumen");
  await expect(page.locator("#stage")).toHaveAttribute("aria-busy", "true");

  await page.evaluate(() => window.lifeBackgroundDecodes.tablet.release());
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "life");
  expect(await page.locator("#stage .sm-wallpaper").evaluate((image) => ({
    loaded: image.complete && image.naturalWidth > 0,
    source: new URL(image.currentSrc).pathname,
  }))).toEqual({ loaded: true, source: "/assets/backgrounds/life-tablet.webp" });
  expect(backgrounds.map((url) => new URL(url).pathname)).toEqual([
    "/assets/backgrounds/life-mobile.webp",
    "/assets/backgrounds/life-tablet.webp",
  ]);
});

test("role switches use a short unstaggered entrance without a page color transition", async ({ page }) => {
  await page.goto("/");
  await page.locator('[data-pick="life"]').click();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute("data-stage", "life");
  const timing = await page.locator("#stage .sm-placed").evaluateAll((cards) =>
    cards.map((card) => {
      const style = getComputedStyle(card);
      return {
        durations: style.animationDuration.split(",").map(parseFloat),
        delays: style.animationDelay.split(",").map(parseFloat),
      };
    }),
  );
  expect(timing.length).toBeGreaterThan(0);
  for (const card of timing) {
    expect(card.durations.every((seconds) => seconds > 0 && seconds <= 0.15)).toBe(true);
    expect(card.delays.every((seconds) => seconds === 0)).toBe(true);
  }
  await expect(page.locator("body")).toHaveCSS("transition-duration", "0s");
});

test("reduced motion includes page theme transitions and hover effects", async ({
  page,
}) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.goto("/");
  await page.locator('[data-pick="gamer"]').click();
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
    "data-stage",
    "gamer",
  );
  await page.locator('[data-pick="gamer"]').hover();
  expect(
    await page.evaluate(
      () =>
        document
          .getAnimations()
          .filter((animation) => animation.playState === "running").length,
    ),
  ).toBe(0);
});

test("initial page needs no external requests or alternate role downloads", async ({
  page,
}) => {
  const requests = [];
  const failed = [];
  page.on("request", (request) => requests.push(request.url()));
  page.on("response", (response) => {
    if (response.status() >= 400) failed.push(response.url());
  });
  await page.goto("/", { waitUntil: "networkidle" });
  expect(failed).toEqual([]);
  await expect(page.locator('link[rel="stylesheet"]')).toHaveCount(1);
  expect(
    requests.filter((url) => !url.startsWith("http://127.0.0.1:4173/")),
  ).toEqual([]);
  expect(requests.filter((url) => url.includes("/stages/"))).toEqual([]);
  expect(requests.filter((url) => url.includes("/assets/backgrounds/"))).toEqual([
    "http://127.0.0.1:4173/assets/backgrounds/lumen-desktop.webp",
  ]);
  expect(requests.filter((url) => url.includes("/assets/wallpapers/"))).toEqual([]);
});

test("every role passes automated WCAG A and AA checks", async ({ page }) => {
  const { default: AxeBuilder } = await import("@axe-core/playwright");
  test.setTimeout(60_000);
  await page.goto("/");
  for (const role of roles) {
    await page.locator(`[data-pick="${role}"]`).click();
    await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
      "data-stage",
      role,
    );
    await page.mouse.move(0, 0);
    await page.evaluate(async () => {
      await document.fonts.ready;
      await Promise.all(
        document
          .getAnimations()
          .map((animation) => animation.finished.catch(() => {})),
      );
    });
    const results = await new AxeBuilder({ page })
      .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
      .analyze();
    expect
      .soft(
        results.violations.map((issue) => ({
          id: issue.id,
          nodes: issue.nodes.map((node) => ({
            target: node.target,
            summary: node.failureSummary,
          })),
        })),
        role,
      )
      .toEqual([]);
  }
});
