const byId = id => document.getElementById(id);
const catalog = byId('catalog');
const pair = byId('pair');
const modes = ['light', 'dark'];
const effects = byId('effects');
const large = byId('large');
const busy = byId('busy');
const reduceTransparency = matchMedia('(prefers-reduced-transparency: reduce)');
const forcedColors = matchMedia('(forced-colors: active)');
const canTrack = matchMedia('(hover: hover) and (pointer: fine) and (prefers-reduced-motion: no-preference)');
const checked = [true, false];
let userEffects = effects.checked;
let activeTheme;
let activeView = 'workspace';
let litTile;
let frame;
let point;

function clearReflection() {
  cancelAnimationFrame(frame);
  frame = 0;
  if (litTile) delete litTile.dataset.lit;
  litTile = null;
}

function showReflection() {
  frame = 0;
  if (!litTile) return;
  const rect = litTile.getBoundingClientRect();
  litTile.style.setProperty('--mx', ((point.x - rect.left) / rect.width * 100) + '%');
  litTile.style.setProperty('--my', ((point.y - rect.top) / rect.height * 100) + '%');
  litTile.dataset.lit = 'true';
}

pair.addEventListener('pointermove', event => {
  const tile = event.target.closest('.tile');
  if (!tile || !effects.checked || effects.disabled || !canTrack.matches ||
      event.buttons || event.pointerType === 'touch' || !['prism', 'silverline'].includes(activeTheme.id)) {
    clearReflection();
    return;
  }
  if (tile !== litTile) clearReflection();
  litTile = tile;
  point = {x: event.clientX, y: event.clientY};
  if (!frame) frame = requestAnimationFrame(showReflection);
});
pair.addEventListener('pointerout', event => {
  if (litTile && !litTile.contains(event.relatedTarget)) clearReflection();
});
for (const name of ['pointerdown', 'pointercancel', 'pointerleave']) {
  pair.addEventListener(name, clearReflection);
}
window.addEventListener('blur', clearReflection);
window.addEventListener('scroll', clearReflection, {passive: true});

function updateSettings() {
  clearReflection();
  const simplified = reduceTransparency.matches || forcedColors.matches;
  effects.disabled = simplified;
  effects.checked = userEffects && !simplified;
  for (const scene of pair.querySelectorAll('.scene')) {
    scene.dataset.effects = effects.checked && !simplified ? 'on' : 'off';
    scene.dataset.large = String(large.checked);
    scene.dataset.busy = String(busy.checked);
    scene.querySelector('.zone').hidden = activeView !== 'workspace';
    scene.querySelector('.edit-preview').hidden = activeView !== 'editor';
  }
  effects.parentElement.title = simplified ? 'Your system display preference simplifies these materials.' : '';
}
effects.addEventListener('change', () => { userEffects = effects.checked; });
for (const toggle of [effects, large, busy]) toggle.addEventListener('change', updateSettings);
for (const query of [reduceTransparency, forcedColors, canTrack]) query.addEventListener('change', updateSettings);

function themeButton(theme) {
  const button = document.createElement('button');
  button.type = 'button';
  button.className = 'theme-button';
  button.dataset.choice = theme.id;
  button.setAttribute('aria-controls', 'selected');
  const miniature = document.createElement('span');
  miniature.className = 'mini';
  miniature.setAttribute('aria-hidden', 'true');
  for (const mode of modes) {
    const sample = document.createElement('i');
    const palette = theme[mode];
    for (const [key, value] of Object.entries({field: palette.field, face: palette.card, edge: palette.line, tint: palette.accent})) {
      sample.style.setProperty('--' + key, value);
    }
    miniature.append(sample);
  }
  const label = document.createElement('span');
  label.className = 'chip-label';
  label.textContent = theme.name;
  button.append(miniature, label);
  return button;
}

function makePlate(theme, mode) {
  const plate = byId('plate').content.firstElementChild.cloneNode(true);
  const scene = plate.querySelector('.scene');
  const palette = theme[mode];
  scene.dataset.theme = theme.id;
  scene.dataset.mode = mode;
  scene.style.colorScheme = mode;
  for (const [role, value] of Object.entries(palette)) scene.style.setProperty('--' + role, value);
  const name = mode === 'light' ? 'Light' : 'Dark';
  plate.querySelector('.mode-name').textContent = name;
  scene.setAttribute('aria-label', theme.name + ', ' + name.toLowerCase() + ' appearance');
  plate.querySelectorAll('[data-item]').forEach(input => { input.checked = checked[Number(input.dataset.item)]; });
  const swatches = plate.querySelector('.swatches');
  for (const role of ['field', 'panel', 'card', 'accent', 'ink']) {
    const sample = document.createElement('i');
    sample.style.setProperty('--sample', palette[role]);
    swatches.append(sample);
  }
  return plate;
}

function selectTheme(theme) {
  clearReflection();
  activeTheme = theme;
  catalog.querySelectorAll('button').forEach(button => {
    button.setAttribute('aria-pressed', String(button.dataset.choice === theme.id));
  });
  byId('theme-name').textContent = theme.name;
  byId('lineage').textContent = theme.tagline;
  for (const key of ['intent', 'type', 'material', 'modes', 'tradeoff']) byId(key).textContent = theme[key];
  pair.replaceChildren(...modes.map(mode => makePlate(theme, mode)));
  updateSettings();
  byId('announce').textContent = theme.name + ' selected. Light and dark appearances are shown together.';
}

catalog.append(...themeStudies.map(themeButton));
catalog.addEventListener('click', event => {
  const button = event.target.closest('[data-choice]');
  if (!button) return;
  const theme = themeStudies.find(entry => entry.id === button.dataset.choice);
  selectTheme(theme);
  history.replaceState(null, '', '#' + theme.id);
});
function selectFromHash() {
  const theme = themeStudies.find(entry => '#' + entry.id === location.hash);
  if (theme || !activeTheme) selectTheme(theme || themeStudies[0]);
}
window.addEventListener('hashchange', selectFromHash);
selectFromHash();

document.querySelector('.segmented').addEventListener('click', event => {
  const button = event.target.closest('[data-view]');
  if (!button) return;
  activeView = button.dataset.view;
  document.querySelectorAll('[data-view]').forEach(item => {
    item.setAttribute('aria-pressed', String(item === button));
  });
  updateSettings();
});

pair.addEventListener('change', event => {
  const input = event.target.closest('[data-item]');
  if (!input) return;
  const item = Number(input.dataset.item);
  checked[item] = input.checked;
  pair.querySelectorAll('[data-item="' + item + '"]').forEach(other => { other.checked = checked[item]; });
});
