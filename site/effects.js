/**
 * Adds the handoff's material effects without an idle animation loop. Pointer
 * events share one frame; geometry is read together only after layout changes.
 * Call the returned disposer before replacing the page that owns this instance.
 */
export function initEffects(root = document) {
  const host = root === document ? document.documentElement : root;
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const fine = matchMedia('(hover: hover) and (pointer: fine)');
  const controller = new AbortController();
  const { signal } = controller;
  const foils = new Map();
  const tabs = new Map();
  let frame = 0;
  let geometryDirty = true;
  let pointer = null;
  let disposed = false;

  const observer = new IntersectionObserver((changes) => {
    for (const change of changes) {
      const foil = foils.get(change.target);
      if (foil) {
        foil.visible = change.isIntersecting;
        if (!foil.visible) setNear(foil, 0);
      }
      const tab = tabs.get(change.target);
      if (tab) {
        tab.visible = change.isIntersecting;
        if (!tab.visible) stopTab(tab);
      }
    }
    invalidate();
  });

  function setNear(foil, value) {
    if (foil.near !== value) {
      foil.element.style.setProperty('--near', value);
      foil.near = value;
    }
  }

  function schedule() {
    if (!frame && pointer && fine.matches && !reduced.matches && !document.hidden) {
      frame = requestAnimationFrame(paintFoil);
    }
  }

  function invalidate() {
    geometryDirty = true;
    schedule();
  }

  function paintFoil() {
    frame = 0;
    if (!pointer || document.hidden || reduced.matches || !fine.matches) return;
    // Read every needed box before writing styles, avoiding per-element reflow.
    if (geometryDirty) {
      for (const foil of foils.values()) {
        foil.rect = foil.visible ? foil.element.getBoundingClientRect() : null;
      }
      geometryDirty = false;
    }
    for (const foil of foils.values()) {
      const rect = foil.rect;
      if (!foil.visible || !rect || !rect.width || !rect.height) continue;
      const dx = Math.max(rect.left - pointer.x, 0, pointer.x - rect.right);
      const dy = Math.max(rect.top - pointer.y, 0, pointer.y - rect.bottom);
      const proximity = Math.max(0, 1 - Math.hypot(dx, dy) / 150);
      setNear(foil, proximity.toFixed(3));
      if (!proximity) continue;
      const x = (pointer.x - rect.left) / rect.width;
      const y = (pointer.y - rect.top) / rect.height;
      foil.element.style.setProperty('--mx', `${(x * 100).toFixed(1)}%`);
      foil.element.style.setProperty('--my', `${(y * 100).toFixed(1)}%`);
      foil.element.style.setProperty('--mxn', Math.max(-1, Math.min(1, x * 2 - 1)).toFixed(3));
      foil.element.style.setProperty('--myn', Math.max(-1, Math.min(1, y * 2 - 1)).toFixed(3));
    }
  }

  function resetPointer() {
    pointer = null;
    cancelAnimationFrame(frame);
    frame = 0;
    for (const foil of foils.values()) setNear(foil, 0);
  }

  function typeWriter(button) {
    let delay = 0;
    for (const letter of button.querySelectorAll('.sm-tw')) {
      letter.classList.remove('sm-ti', 'sm-tb', 'sm-tu');
      delay += 45 + Math.random() * 120;
      letter.style.setProperty('--letter-delay', `${Math.round(delay)}ms`);
      const style = Math.random();
      if (style < 0.18) letter.classList.add('sm-ti');
      else if (style < 0.34) letter.classList.add('sm-tb');
      else if (style < 0.48) letter.classList.add('sm-tu');
    }
  }

  // A tiny bitmap replaces hundreds of changing box shadows. It runs for at
  // most 2.4 seconds per deliberate hover/focus and stops immediately on leave.
  function growCells(tab) {
    const well = tab.element.querySelector('.sm-gol');
    if (!well) return;
    const bounds = tab.element.getBoundingClientRect();
    const columns = Math.ceil(bounds.width / 6);
    const rows = Math.ceil(bounds.height / 6);
    const canvas = well.querySelector('canvas') || document.createElement('canvas');
    canvas.width = columns;
    canvas.height = rows;
    canvas.setAttribute('aria-hidden', 'true');
    if (!canvas.parentNode) well.append(canvas);
    const context = canvas.getContext('2d');
    if (!context) return;
    let cells = new Uint8Array(columns * rows);
    let next = new Uint8Array(cells.length);
    const tones = Array.from(cells, () => 0.07 + Math.random() * 0.15);
    for (let seed = 0; seed < 5; seed++) cells[Math.floor(Math.random() * cells.length)] = 1;
    let steps = 0;
    function step() {
      if (!tab.active || document.hidden || reduced.matches) return;
      for (let y = 0; y < rows; y++) {
        for (let x = 0; x < columns; x++) {
          let neighbours = 0;
          for (let dy = -1; dy <= 1; dy++) {
            for (let dx = -1; dx <= 1; dx++) {
              if ((!dx && !dy) || x + dx < 0 || x + dx >= columns || y + dy < 0 || y + dy >= rows) continue;
              neighbours += cells[(y + dy) * columns + x + dx];
            }
          }
          const index = y * columns + x;
          next[index] = cells[index]
            ? Number(!(neighbours >= 7 && Math.random() < 0.25) && Math.random() >= 0.02)
            : Number(Math.random() < neighbours * 0.09);
        }
      }
      [cells, next] = [next, cells];
      context.clearRect(0, 0, columns, rows);
      for (let index = 0; index < cells.length; index++) {
        if (!cells[index]) continue;
        context.fillStyle = `rgba(43,91,255,${tones[index]})`;
        context.fillRect(index % columns, Math.floor(index / columns), 0.84, 0.84);
      }
      if (++steps < 24) tab.timer = setTimeout(step, 100);
      else tab.timer = 0;
    }
    step();
  }

  function startTab(tab) {
    if (tab.active || !tab.visible || reduced.matches || document.hidden) return;
    if (tab.element.dataset.pick === 'writer') typeWriter(tab.element);
    tab.active = true;
    tab.element.classList.add('sm-effect-active');
    if (tab.element.dataset.pick === 'builder') growCells(tab);
  }

  function stopTab(tab) {
    clearTimeout(tab.timer);
    tab.timer = 0;
    tab.active = false;
    tab.element.classList.remove('sm-effect-active');
  }

  function discover() {
    for (const element of root.querySelectorAll('[data-fx]')) {
      if (foils.has(element)) continue;
      foils.set(element, { element, near: null, visible: true, rect: null });
      observer.observe(element);
      resize.observe(element);
    }
    for (const element of root.querySelectorAll('.sm-tab[data-pick]')) {
      if (tabs.has(element)) continue;
      const tab = { element, active: false, visible: true, timer: 0 };
      tabs.set(element, tab);
      observer.observe(element);
      resize.observe(element);
      element.addEventListener('pointerenter', () => {
        if (fine.matches) startTab(tab);
      }, { signal });
      element.addEventListener('pointerleave', () => {
        if (!element.matches(':focus-visible')) stopTab(tab);
      }, { signal });
      element.addEventListener('focus', () => {
        if (element.matches(':focus-visible')) startTab(tab);
      }, { signal });
      element.addEventListener('blur', () => {
        if (!element.matches(':hover') || !fine.matches) stopTab(tab);
      }, { signal });
    }
    for (const [element] of foils) {
      if (element.isConnected) continue;
      observer.unobserve(element);
      resize.unobserve(element);
      foils.delete(element);
    }
    for (const [element, tab] of tabs) {
      if (element.isConnected) continue;
      stopTab(tab);
      observer.unobserve(element);
      resize.unobserve(element);
      tabs.delete(element);
    }
    invalidate();
  }

  function suspend() {
    resetPointer();
    for (const tab of tabs.values()) stopTab(tab);
  }

  root.addEventListener('pointermove', (event) => {
    if (event.pointerType === 'touch') return;
    pointer = { x: event.clientX, y: event.clientY };
    schedule();
  }, { passive: true, signal });
  host.addEventListener('pointerleave', resetPointer, { signal });
  window.addEventListener('scroll', invalidate, { passive: true, capture: true, signal });
  window.addEventListener('resize', invalidate, { passive: true, signal });
  window.addEventListener('blur', suspend, { signal });
  window.addEventListener('pagehide', suspend, { signal });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) suspend();
    else invalidate();
  }, { signal });
  reduced.addEventListener('change', suspend, { signal });
  fine.addEventListener('change', suspend, { signal });

  // Dynamic stage fragments can add foil targets. Attribute writes performed
  // by the effect are deliberately excluded to avoid observing our own work.
  const mutations = new MutationObserver(discover);
  mutations.observe(host, { childList: true, subtree: true });
  const resize = new ResizeObserver(invalidate);
  resize.observe(host);
  document.fonts?.ready.then(() => { if (!disposed) invalidate(); });
  discover();

  return function dispose() {
    disposed = true;
    suspend();
    controller.abort();
    mutations.disconnect();
    resize.disconnect();
    observer.disconnect();
  };
}
