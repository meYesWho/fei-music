'use strict';
document.documentElement.classList.add('js');
const menuToggle = document.querySelector('.menu-toggle');
const navigation = document.querySelector('nav');
function closeMenu() { menuToggle.setAttribute('aria-expanded', 'false'); navigation.classList.remove('open'); }
menuToggle.addEventListener('click', () => {
  const open = menuToggle.getAttribute('aria-expanded') !== 'true';
  menuToggle.setAttribute('aria-expanded', String(open));
  navigation.classList.toggle('open', open);
});
navigation.querySelectorAll('a').forEach(link => link.addEventListener('click', closeMenu));
document.addEventListener('keydown', event => { if (event.key === 'Escape') closeMenu(); });
const dialog = document.getElementById('ios-dialog');
document.getElementById('ios-info').addEventListener('click', () => dialog.showModal());
document.querySelector('.dialog-close').addEventListener('click', () => dialog.close());
dialog.addEventListener('click', event => { if (event.target === dialog) { const rect = dialog.getBoundingClientRect(); if (event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom) dialog.close(); } });
document.getElementById('year').textContent = new Date().getFullYear();
const revealElements = document.querySelectorAll('.reveal');
if ('IntersectionObserver' in window) {
  const observer = new IntersectionObserver(entries => entries.forEach(entry => { if (entry.isIntersecting) { entry.target.classList.add('visible'); observer.unobserve(entry.target); } }), { threshold: .08 });
  revealElements.forEach(element => observer.observe(element));
} else revealElements.forEach(element => element.classList.add('visible'));
function httpsUrl(value) {
  try { const url = new URL(value); return url.protocol === 'https:' ? url.href : null; } catch { return null; }
}
const downloadButtons = document.querySelectorAll('[data-app-download]');
let siteConfig;
const configReady = fetch('./site.config.json', { cache: 'no-cache' }).then(response => {
  if (!response.ok) throw new Error('配置加载失败');
  return response.json();
}).then(config => {
  siteConfig = config;
  if (typeof config.version === 'string') document.querySelector('[data-music-version]').textContent = `v${config.version}`;
  if (typeof config.android?.size === 'string') document.querySelector('[data-music-size]').textContent = config.android.size;
  if (typeof config.android?.minimum === 'string') document.querySelector('[data-music-minimum]').textContent = config.android.minimum;
  if (typeof config.weather?.minimum === 'string') document.querySelector('[data-weather-minimum]').textContent = `${config.weather.minimum} · APK`;
  downloadButtons.forEach(button => {
    const app = button.dataset.appDownload;
    const url = httpsUrl(app === 'music' ? config.android?.url : config.weather?.url) || httpsUrl(button.dataset.fallbackUrl);
    button.disabled = !url;
    if (!url) document.querySelector(`[data-download-feedback="${app}"]`).textContent = '安装包暂未提供，请稍后再来。';
  });
}).catch(() => {
  // Local file previews cannot fetch adjacent JSON files in many browsers.
  // Keep the embedded HTTPS download URL usable when config.json is unavailable.
  downloadButtons.forEach(button => {
    button.disabled = !httpsUrl(button.dataset.fallbackUrl);
  });
});
downloadButtons.forEach(button => button.addEventListener('click', async () => {
  button.disabled = true;
  const app = button.dataset.appDownload;
  const feedback = document.querySelector(`[data-download-feedback="${app}"]`);
  feedback.textContent = '正在获取安装包信息…';
  await configReady;
  const url = httpsUrl(app === 'music' ? siteConfig?.android?.url : siteConfig?.weather?.url) || httpsUrl(button.dataset.fallbackUrl);
  button.disabled = !url;
  if (!url) { feedback.textContent = '安装包暂未提供，请稍后再来。'; return; }
  feedback.textContent = '正在前往安装包下载地址…';
  window.location.assign(url);
}));

// Move the specular highlight on interactive glass surfaces, without moving text.
if (matchMedia('(hover: hover) and (prefers-reduced-motion: no-preference)').matches) {
  document.querySelectorAll('.header, .download-card, .tabs, .button-primary').forEach(surface => {
    let frame;
    surface.addEventListener('pointermove', event => {
      if (frame) cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        const rect = surface.getBoundingClientRect();
        surface.style.setProperty('--shine-x', `${(event.clientX - rect.left) / rect.width * 100}%`);
        surface.style.setProperty('--shine-y', `${(event.clientY - rect.top) / rect.height * 100}%`);
      });
    });
    surface.addEventListener('pointerleave', () => {
      if (frame) cancelAnimationFrame(frame);
      surface.style.removeProperty('--shine-x'); surface.style.removeProperty('--shine-y');
    });
  });
}
