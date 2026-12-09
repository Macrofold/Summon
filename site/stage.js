// Only the initial role is bundled. Other examples load when the visitor asks for them.
const INITIAL_STAGE = "<div class=\"stage-scene\" data-role=\"lumen\" data-stage=\"lumen\">\n<div aria-hidden=\"true\" class=\"sm-desk\"><picture><source media=\"(max-width: 600px)\" srcset=\"assets/backgrounds/lumen-mobile.webp\"><source media=\"(max-width: 900px)\" srcset=\"assets/backgrounds/lumen-tablet.webp\"><img alt=\"\" class=\"sm-wallpaper\" decoding=\"async\" width=\"960\" height=\"620\" src=\"assets/backgrounds/lumen-desktop.webp\"></picture></div>\n<div aria-label=\"Example cards in the Summon workspace\" class=\"sm-veil\" id=\"lumen-cards\">\n<div class=\"sm-hud\" data-role=\"lumen\"><span class=\"sm-hud-role\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"14\" viewbox=\"0 0 24 24\" width=\"14\"><path d=\"M7 10l5-5 5 5\"></path><path d=\"M4 14v5h16v-5\"></path></svg><span>Everything</span><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M6 9l6 6 6-6\"></path></svg></span><span class=\"sm-hud-new\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"13\" viewbox=\"0 0 24 24\" width=\"13\"><path d=\"M12 5v14M5 12h14\"></path></svg><span>New card</span></span><span class=\"sm-hud-icon\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><circle cx=\"12\" cy=\"12\" r=\"3\"></circle><path d=\"M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1\"></path></svg></span><span class=\"sm-hud-icon\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><path d=\"M6 12h.01M12 12h.01M18 12h.01\" style=\"stroke-width: 3\"></path></svg></span></div>\n<div aria-describedby=\"lumen-card-0-caption\" aria-label=\"Review a PR\" class=\"sm-placed\" role=\"group\" style=\"left: 56px; top: 96px; width: 300px; animation-delay: 0ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"builder\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-ai\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><path class=\"sm-a1\" d=\"M11 4l1.8 4.7 4.7 1.8-4.7 1.8L11 17l-1.8-4.7-4.7-1.8 4.7-1.8z\"></path><path class=\"sm-a2\" d=\"M18.5 15l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z\"></path></svg><span>AI task</span></span><span class=\"sm-title\">Review a PR</span><span class=\"sm-row\"><span class=\"sm-select\"><span class=\"sm-slot\"></span><span>Claude</span><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M6 9l6 6 6-6\"></path></svg></span><span class=\"sm-select\"><span>Project: self-driving-shopping-cart</span><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M6 9l6 6 6-6\"></path></svg></span><span class=\"sm-select\"><span>Worktree: on</span><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M6 9l6 6 6-6\"></path></svg></span></span><span class=\"sm-input\"><span>Paste a PR link or number</span><span class=\"sm-run\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"11\" viewbox=\"0 0 24 24\" width=\"11\"><path d=\"M8 5l11 7-11 7z\" style=\"fill: currentColor\"></path></svg></span></span></div><span class=\"sm-caption\" id=\"lumen-card-0-caption\">Pick the project, paste a PR link, press run. The agent reviews it in its own worktree and notifies you when it is done or needs approval.</span></div>\n<div aria-describedby=\"lumen-card-1-caption\" aria-label=\"Today\" class=\"sm-placed\" role=\"group\" style=\"left: 380px; top: 104px; width: 270px; animation-delay: 25ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"life\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-web\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><circle cx=\"12\" cy=\"12\" r=\"9\"></circle><path d=\"M3 12h18\"></path><path class=\"sm-a1\" d=\"M12 3c3 3.5 3 14.5 0 18M12 3c-3 3.5-3 14.5 0 18\"></path></svg><span>Browser</span></span><span class=\"sm-title\">Today</span><span class=\"sm-col\"><span class=\"sm-event\"><b>7:15</b><i></i><span>Find the other shoe (any shoe)</span></span><span class=\"sm-event\"><b>8:00</b><i></i><span>School run</span></span><span class=\"sm-event\"><b>12:30</b><i></i><span>Lunch with Maya</span></span><span class=\"sm-event\"><b>17:00</b><i></i><span>Swim lesson</span></span><span class=\"sm-event\"><b>20:30</b><i></i><span>Pretend to work in the home office</span></span></span></div><span class=\"sm-caption\" id=\"lumen-card-1-caption\">Your calendar in a small card, so the plan is one glance away.</span></div>\n<div aria-describedby=\"lumen-card-2-caption\" aria-label=\"Can I eat this?\" class=\"sm-placed\" role=\"group\" style=\"left: 674px; top: 96px; width: 300px; animation-delay: 50ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"life\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-chat\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><path d=\"M4 5h16v11H10l-5 4v-4H4z\"></path><path class=\"sm-a1\" d=\"M8.5 10.5h.01M12 10.5h.01M15.5 10.5h.01\"></path></svg><span>AI quick chat</span></span><span class=\"sm-title\">Can I eat this?</span><span class=\"sm-select\"><span class=\"sm-slot\"></span><span>Local model</span><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M6 9l6 6 6-6\"></path></svg></span><span class=\"sm-bubble sm-me\">Is it okay to eat a rotisserie chicken that has been on the counter for three weeks? It still smells fine.</span><span class=\"sm-bubble sm-ai\">No. Two hours is the limit, not three weeks. Please do not smell it again.</span><span class=\"sm-input\"><span>Ask a follow-up</span><span class=\"sm-run\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M5 12h13M13 6l6 6-6 6\"></path></svg></span></span></div><span class=\"sm-caption\" id=\"lumen-card-2-caption\">A quick question, a straight answer, and you carry on.</span></div>\n<div aria-describedby=\"lumen-card-3-caption\" aria-label=\"Logo files\" class=\"sm-placed sm-iri\" role=\"group\" style=\"left: 1000px; top: 104px; width: 210px; animation-delay: 75ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"designer\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-files\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><path d=\"M3 19V7h7l2 2h9v10z\"></path><path class=\"sm-a1\" d=\"M8 14h8\"></path></svg><span>File board</span></span><span class=\"sm-title\">Logo files</span><span class=\"sm-tiles\"><span class=\"sm-tile\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"14\" viewbox=\"0 0 24 24\" width=\"14\"><path d=\"M6 3h8l4 4v14H6z\"></path><path d=\"M14 3v4h4\"></path></svg><span>logo.svg</span></span><span class=\"sm-tile\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"14\" viewbox=\"0 0 24 24\" width=\"14\"><path d=\"M6 3h8l4 4v14H6z\"></path><path d=\"M14 3v4h4\"></path></svg><span>logo-mono.svg</span></span><span class=\"sm-tile\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"14\" viewbox=\"0 0 24 24\" width=\"14\"><path d=\"M6 3h8l4 4v14H6z\"></path><path d=\"M14 3v4h4\"></path></svg><span>lockup.pdf</span></span><span class=\"sm-tile\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"14\" viewbox=\"0 0 24 24\" width=\"14\"><path d=\"M6 3h8l4 4v14H6z\"></path><path d=\"M14 3v4h4\"></path></svg><span>favicon.png</span></span></span></div><span class=\"sm-caption\" id=\"lumen-card-3-caption\">Drag the right version straight onto the artboard.</span></div>\n<div aria-describedby=\"lumen-card-4-caption\" aria-label=\"Lines I am saving\" class=\"sm-placed\" role=\"group\" style=\"left: 56px; top: 376px; width: 300px; animation-delay: 100ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"writer\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-pad\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><path d=\"M12 20H5V4h10v5\"></path><path d=\"M8 8h4M8 12h3\"></path><path class=\"sm-a1\" d=\"M13 20l1-4 5-5 3 3-5 5z\"></path></svg><span>Scratchpad</span></span><span class=\"sm-title\">Lines I am saving</span><span class=\"sm-note\"><span>Overheard: \"I only lie in winter.\"</span><span>A house remembers who slammed its doors.</span><span>Man to his dog, sternly: \"We have talked about this, Gerald.\"</span><span>We forgive people the day we understand them, usually too late.</span><span>My editor: \"fewer feelings, more plot\"</span><span>Gran: \"Never trust a man who alphabetises his spices.\"</span></span></div><span class=\"sm-caption\" id=\"lumen-card-4-caption\">Paste whatever stops you.</span></div>\n<div aria-describedby=\"lumen-card-5-caption\" aria-label=\"Rewrite in my voice\" class=\"sm-placed\" role=\"group\" style=\"left: 372px; top: 372px; width: 288px; animation-delay: 125ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"marketer\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-ai\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><path class=\"sm-a1\" d=\"M11 4l1.8 4.7 4.7 1.8-4.7 1.8L11 17l-1.8-4.7-4.7-1.8 4.7-1.8z\"></path><path class=\"sm-a2\" d=\"M18.5 15l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z\"></path></svg><span>AI task</span></span><span class=\"sm-title\">Rewrite in my voice</span><span class=\"sm-row\"><span class=\"sm-select\"><span class=\"sm-slot\"></span><span>Local model</span><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M6 9l6 6 6-6\"></path></svg></span><span class=\"sm-select\"><span>Voice: mine</span><svg aria-hidden=\"true\" class=\"sm-i\" height=\"12\" viewbox=\"0 0 24 24\" width=\"12\"><path d=\"M6 9l6 6 6-6\"></path></svg></span></span><span class=\"sm-input\"><span>Paste the draft</span><span class=\"sm-run\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"11\" viewbox=\"0 0 24 24\" width=\"11\"><path d=\"M8 5l11 7-11 7z\" style=\"fill: currentColor\"></path></svg></span></span></div><span class=\"sm-caption\" id=\"lumen-card-5-caption\">Paste any text and press run. It comes back sounding like you.</span></div>\n<div aria-describedby=\"lumen-card-6-caption\" aria-label=\"Deep work\" class=\"sm-placed sm-iri\" role=\"group\" style=\"left: 380px; top: 600px; width: 170px; animation-delay: 150ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"builder\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-timer\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><circle cx=\"12\" cy=\"13\" r=\"8\"></circle><path d=\"M9 2h6\"></path><path class=\"sm-a1\" d=\"M12 13V8.5\"></path></svg><span>Timer</span></span><span class=\"sm-title\">Deep work</span><span class=\"sm-timer\"><span class=\"sm-time\">50:00</span><span class=\"sm-run\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"11\" viewbox=\"0 0 24 24\" width=\"11\"><path d=\"M8 5l11 7-11 7z\" style=\"fill: currentColor\"></path></svg></span></span></div><span class=\"sm-caption\" id=\"lumen-card-6-caption\">One sprint at a time.</span></div>\n<div aria-describedby=\"lumen-card-7-caption\" aria-label=\"Crafting recipes\" class=\"sm-placed\" role=\"group\" style=\"left: 680px; top: 464px; width: 310px; animation-delay: 150ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"gamer\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-web\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><circle cx=\"12\" cy=\"12\" r=\"9\"></circle><path d=\"M3 12h18\"></path><path class=\"sm-a1\" d=\"M12 3c3 3.5 3 14.5 0 18M12 3c-3 3.5-3 14.5 0 18\"></path></svg><span>Browser</span></span><span class=\"sm-title\">Crafting recipes</span><span class=\"sm-webbar\"><span class=\"sm-navdot\"></span><span class=\"sm-navdot\"></span><span class=\"sm-url\">wiki / crafting / halberd-upgrades</span></span><span class=\"sm-banner\"><span class=\"sm-skel\" style=\"width: 46%; height: 12px\"></span><span class=\"sm-skel\" style=\"width: 70%\"></span></span><span class=\"sm-hl\"><span class=\"sm-thumb\"></span><span class=\"sm-col sm-g4\"><span class=\"sm-skel\" style=\"width: 84%\"></span><span class=\"sm-skel\" style=\"width: 56%\"></span></span></span></div><span class=\"sm-caption\" id=\"lumen-card-7-caption\">The recipe page open beside your inventory.</span></div>\n<div aria-describedby=\"lumen-card-8-caption\" aria-label=\"Top 3 this week\" class=\"sm-placed\" role=\"group\" style=\"left: 1016px; top: 356px; width: 200px; animation-delay: 150ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"leader\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-check\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><rect height=\"16\" rx=\"3\" width=\"16\" x=\"4\" y=\"4\"></rect><path class=\"sm-a1\" d=\"M8 12.5l3 3 5-6\"></path></svg><span>Checklist</span><span class=\"sm-tag\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"10\" viewbox=\"0 0 24 24\" width=\"10\"><path d=\"M12 17v5M7 3h10l-1.5 7 3 3h-13l3-3z\"></path></svg><span>Pinned</span></span></span><span class=\"sm-title\">Top 3 this week</span><span class=\"sm-col\"><span class=\"sm-check sm-on\">Close the design hire</span><span class=\"sm-check\">Pilot review</span><span class=\"sm-check\">Budget draft to the board</span></span></div><span class=\"sm-caption\" id=\"lumen-card-8-caption\">Pin it. It stays on your desktop after Summon closes.</span></div>\n<div aria-describedby=\"lumen-card-9-caption\" aria-label=\"Watchlist\" class=\"sm-placed\" role=\"group\" style=\"left: 1024px; top: 580px; width: 180px; animation-delay: 150ms\" tabindex=\"0\"><div class=\"sm-card\" data-role=\"life\"><span class=\"sm-type\"><svg aria-hidden=\"true\" class=\"sm-i sm-ic sm-ic-ref\" height=\"15\" viewbox=\"0 0 24 24\" width=\"15\"><rect height=\"14\" rx=\"2\" width=\"18\" x=\"3\" y=\"5\"></rect><path d=\"M3 16l5-5 4 4 3-3 6 6\"></path><circle class=\"sm-a1\" cx=\"16\" cy=\"9\" r=\"1.5\"></circle></svg><span>Reference</span></span><span class=\"sm-title\">Watchlist</span><span class=\"sm-col\"><span class=\"sm-ticker\"><b>SMMN</b><svg aria-hidden=\"true\" class=\"sm-spark sm-up\" preserveaspectratio=\"none\" viewbox=\"0 0 60 20\"><path d=\"M2 14l8-3 8 4 9-7 9 2 10-6 12-2\"></path></svg><span class=\"sm-change sm-up\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"11\" viewbox=\"0 0 24 24\" width=\"11\"><path d=\"M6 15l6-7 6 7\"></path></svg>2.4%</span></span><span class=\"sm-ticker\"><b>LLMA</b><svg aria-hidden=\"true\" class=\"sm-spark sm-down\" preserveaspectratio=\"none\" viewbox=\"0 0 60 20\"><path d=\"M2 6l9 3 8-2 9 6 10 1 9 4 11 0\"></path></svg><span class=\"sm-change sm-down\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"11\" viewbox=\"0 0 24 24\" width=\"11\"><path d=\"M6 9l6 7 6-7\"></path></svg>1.1%</span></span><span class=\"sm-ticker\"><b>NAPZ</b><svg aria-hidden=\"true\" class=\"sm-spark sm-up\" preserveaspectratio=\"none\" viewbox=\"0 0 60 20\"><path d=\"M2 12l10-2 8 3 9-5 9 1 9-4 11 1\"></path></svg><span class=\"sm-change sm-up\"><svg aria-hidden=\"true\" class=\"sm-i\" height=\"11\" viewbox=\"0 0 24 24\" width=\"11\"><path d=\"M6 15l6-7 6 7\"></path></svg>0.6%</span></span></span></div><span class=\"sm-caption\" id=\"lumen-card-9-caption\">Three symbols you follow, updated while the card is open.</span></div>\n</div>\n</div>";
const ROLE_NAMES = {
  lumen: 'Everything', life: 'Life', builder: 'Builder', marketer: 'Marketer',
  designer: 'Designer', seller: 'Seller', writer: 'Writer', leader: 'Leader', gamer: 'Gamer',
};

/**
 * Mount the illustrative workspace. Only its visible role has live DOM; fetched
 * fragments are trusted, checked-in assets, cached as text for the page lifetime.
 * Intent preparation fetches the fragment and decodes its small background in
 * parallel, without mounting hidden cards or downloading unrelated roles.
 * destroy() releases observers, listeners, fetches and retained decoded images.
 */
export function initStage(container) {
  if (!container) throw new Error('The hero preview needs a stage container.');
  const cache = new Map([['lumen', INITIAL_STAGE]]);
  const pending = new Map();
  const images = new Map();
  const abort = new AbortController();
  let request = 0;
  let currentRole = 'lumen';
  let requestedRole = 'lumen';
  let open = true;
  let destroyed = false;

  container.classList.add('summon-stage');
  container.setAttribute('role', 'region');
  container.setAttribute('aria-label', 'Summon interactive design preview');
  container.innerHTML = `<div class="stage-viewport">${INITIAL_STAGE}</div>
    <div class="stage-controls">
      <span class="stage-note">Explore the workspace</span>
      <div class="stage-actions">
        <button type="button" class="stage-step" data-step="-1" aria-label="Previous example card">‹</button>
        <button type="button" class="stage-step" data-step="1" aria-label="Next example card">›</button>
        <button type="button" class="stage-toggle" aria-expanded="true" aria-controls="lumen-cards">Hide Summon <kbd>⌃ Space</kbd></button>
      </div>
    </div><p class="stage-status" role="status" aria-live="polite"></p>`;
  const viewport = container.querySelector('.stage-viewport');
  const button = container.querySelector('.stage-toggle');
  const status = container.querySelector('.stage-status');

  // ResizeObserver supplies layout's completed measurement; deferring the height
  // property write into requestAnimationFrame avoids synchronous ResizeObserver loop warnings.
  let previousWidth;
  let resizeFrame = 0;
  const observer = new ResizeObserver(([entry]) => {
    const width = Math.round(entry.contentRect.width);
    if (width === previousWidth || width <= 0) return;
    previousWidth = width;
    const scale = Math.min(1, width / 1240);
    if (resizeFrame) cancelAnimationFrame(resizeFrame);
    resizeFrame = requestAnimationFrame(() => {
      resizeFrame = 0;
      container.style.setProperty('--stage-scale', scale);
      container.style.setProperty('--stage-height', `${Math.round(800 * scale)}px`);
    });
  });
  observer.observe(container);

  function updateVisibility() {
    const veil = viewport.querySelector('.sm-veil');
    container.classList.toggle('is-dismissed', !open);
    button.setAttribute('aria-expanded', String(open));
    button.setAttribute('aria-controls', `${currentRole}-cards`);
    button.innerHTML = `${open ? 'Hide' : 'Summon'} ${open ? 'Summon' : 'workspace'} <kbd>⌃ Space</kbd>`;
    if (veil) {
      if (!open && veil.contains(document.activeElement)) button.focus({ preventScroll: true });
      veil.inert = !open;
      veil.setAttribute('aria-hidden', String(!open));
    }
  }

  function toggle(force) {
    open = typeof force === 'boolean' ? force : !open;
    updateVisibility();
    status.textContent = open ? `${ROLE_NAMES[currentRole]} workspace shown.` : 'Workspace hidden. Your desktop stays in place.';
    return open;
  }

  function loadFragment(role) {
    if (cache.has(role)) return Promise.resolve(cache.get(role));
    if (!pending.has(role)) {
      // A relative asset URL also supports deployment beneath a path prefix.
      pending.set(role, fetch(new URL(`./stages/${role}.html`, import.meta.url), { signal: abort.signal })
        .then((response) => {
          if (!response.ok) throw new Error('Preview unavailable');
          return response.text();
        }).then((html) => {
          if (!destroyed) cache.set(role, html);
          return html;
        }).finally(() => pending.delete(role)));
    }
    return pending.get(role);
  }

  function backgroundSource(role) {
    // These breakpoints match each picture's art-directed sources. Keep at most
    // one decoded variant per role; resize can replace it on the next visit.
    const size = role === 'gamer' ? 'desktop'
      : matchMedia('(max-width: 600px)').matches ? 'mobile'
      : matchMedia('(max-width: 900px)').matches ? 'tablet' : 'desktop';
    return new URL(`./assets/backgrounds/${role}-${size}.webp`, import.meta.url).href;
  }

  function loadBackground(role) {
    const src = backgroundSource(role);
    if (images.get(role)?.src === src) return images.get(role).ready;
    const image = new Image();
    image.decoding = 'async';
    image.src = src;
    const entry = { src, image, ready: null };
    entry.ready = image.decode().then(() => src).catch((error) => {
      if (images.get(role) === entry) images.delete(role);
      throw error;
    });
    images.set(role, entry);
    return entry.ready;
  }

  function loadRole(role) {
    return Promise.all([loadFragment(role), loadBackground(role)]);
  }

  function prepare(role) {
    if (destroyed || role === currentRole || !Object.hasOwn(ROLE_NAMES, role)) return;
    // Intent is not a selection: failed preparation stays silent and is retryable
    // on click. Only these two headline faces are absent from Everything's cards.
    const font = role === 'seller' ? '600 16px "Instrument Sans"'
      : role === 'writer' ? 'italic 500 16px "Newsreader"' : null;
    if (font) void document.fonts.load(font).catch(() => {});
    void loadRole(role).catch(() => {});
  }

  async function select(role) {
    if (!Object.hasOwn(ROLE_NAMES, role) || destroyed) return false;
    requestedRole = role;
    const id = ++request;
    if (role === currentRole) {
      container.removeAttribute('aria-busy');
      status.textContent = '';
      return true;
    }
    container.setAttribute('aria-busy', 'true');
    try {
      let [, decodedSource] = await loadRole(role);
      // Rotation can change picture's selected source during a pending decode.
      // Keep the old scene until the variant for the current layout is ready.
      while (decodedSource !== backgroundSource(role)) {
        if (id !== request || destroyed) return false;
        decodedSource = await loadBackground(role);
      }
      if (id !== request || destroyed) return false;
      container.classList.add('has-switched');
      viewport.innerHTML = cache.get(role);
      currentRole = role;
      updateVisibility();
      status.textContent = `${ROLE_NAMES[role]} workspace preview.`;
      return true;
    } catch (error) {
      if (id !== request || destroyed || error.name === 'AbortError') return false;
      status.innerHTML = 'This preview could not load. <button type="button" data-retry>Try again</button>';
      return false;
    } finally {
      if (id === request) container.removeAttribute('aria-busy');
    }
  }

  function onClick(event) {
    if (event.target.closest('.stage-toggle')) toggle();
    if (event.target.closest('[data-retry]')) void select(requestedRole);
    const step = event.target.closest('[data-step]');
    if (step) {
      const veil = viewport.querySelector('.sm-veil');
      if (!open) toggle(true);
      const card = veil.querySelector('.sm-placed');
      veil.scrollBy({
        left: Number(step.dataset.step) * ((card?.offsetWidth || 280) + 20),
        behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth',
      });
    }
  }

  const onRole = (event) => void select(event.detail?.role);
  const onKeyDown = (event) => {
    if (event.key === 'Escape' && open && event.target.closest('.sm-veil')) {
      event.preventDefault();
      event.stopPropagation();
      toggle(false);
    }
  };
  container.addEventListener('click', onClick);
  container.addEventListener('keydown', onKeyDown);
  document.addEventListener('summon:role', onRole);
  updateVisibility();

  return {
    select, toggle, prepare,
    destroy() {
      destroyed = true;
      abort.abort();
      observer.disconnect();
      if (resizeFrame) cancelAnimationFrame(resizeFrame);
      container.removeEventListener('click', onClick);
      container.removeEventListener('keydown', onKeyDown);
      document.removeEventListener('summon:role', onRole);
      cache.clear();
      pending.clear();
      for (const { image } of images.values()) image.removeAttribute('src');
      images.clear();
    },
  };
}
