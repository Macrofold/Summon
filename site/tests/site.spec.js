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
const wallpapers = {
  lumen: "dawn",
  life: "life-field",
  builder: "ember",
  marketer: "dawn",
  designer: "designer-house",
  seller: "mist",
  writer: "writer-forest",
  leader: "mist",
  gamer: "gamer-rpg",
};
const scenicRoles = ["life", "writer", "designer", "gamer"];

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
      await expect(page.locator("#stage .sm-window")).toHaveCount(
        role === "gamer" ? 0 : 1,
      );
      await expect(page.locator("#stage .sm-menubar")).toHaveCount(
        role === "gamer" ? 0 : 1,
      );
      const image = page.locator("#stage .sm-wallpaper");
      await expect(image).toHaveAttribute(
        "src",
        `assets/wallpapers/${wallpapers[role]}-1280.webp`,
      );
      await expect(image).toHaveAttribute(
        "srcset",
        `assets/wallpapers/${wallpapers[role]}-768.webp 768w, assets/wallpapers/${wallpapers[role]}-1280.webp 1280w`,
      );
      const avifSource = page.locator('#stage picture source[type="image/avif"]');
      const usesAvif = scenicRoles.includes(role);
      await expect(avifSource).toHaveCount(usesAvif ? 1 : 0);
      if (usesAvif) {
        await expect(avifSource).toHaveAttribute(
          "srcset",
          `assets/wallpapers/${wallpapers[role]}-768.avif 768w, assets/wallpapers/${wallpapers[role]}-1280.avif 1280w`,
        );
        await expect(avifSource).toHaveAttribute(
          "sizes",
          await image.getAttribute("sizes"),
        );
      }
      await expect
        .poll(() =>
          image.evaluate((image) => image.complete && image.naturalWidth > 0),
        )
        .toBe(true);
      const currentSource = await image.evaluate((image) => image.currentSrc);
      const extension = usesAvif ? "avif" : "webp";
      expect([
        `/assets/wallpapers/${wallpapers[role]}-768.${extension}`,
        `/assets/wallpapers/${wallpapers[role]}-1280.${extension}`,
      ]).toContain(new URL(currentSource).pathname);
      if (usesAvif) {
        expect(responseTypes.get(currentSource)).toBe("image/avif");
        const roleRequests = requests.filter((url) =>
          url.includes(`/assets/wallpapers/${wallpapers[role]}-`),
        );
        expect(roleRequests).toContain(currentSource);
        expect(roleRequests.filter((url) => url.endsWith(".webp"))).toEqual([]);
      }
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
  await response;
  await expect(page.locator("#stage .stage-scene")).toHaveAttribute(
    "data-stage",
    "builder",
  );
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
  expect(requests.filter((url) => /wallpapers.*webp/.test(url))).toHaveLength(
    1,
  );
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
