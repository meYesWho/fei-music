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
const feedback = document.getElementById('download-feedback');
const downloadButton = document.querySelector('[data-download]');
let siteConfig;
let configError = false;
const configReady = fetch('./site.config.json', { cache: 'no-cache' }).then(response => {
  if (!response.ok) throw new Error('配置加载失败');
  return response.json();
}).then(config => {
  siteConfig = config;
  if (typeof config.version === 'string') document.querySelectorAll('[data-version]').forEach(node => { node.textContent = `v${config.version}`; });
  if (typeof config.android?.size === 'string') document.querySelector('[data-size]').textContent = config.android.size;
  if (typeof config.android?.minimum === 'string') document.querySelector('[data-minimum]').textContent = config.android.minimum;

}).catch(() => { configError = true; });
downloadButton.addEventListener('click', async () => {
  downloadButton.disabled = true;
  feedback.textContent = '正在获取安装包信息…';
  await configReady;
  downloadButton.disabled = false;
  if (configError) { feedback.textContent = '暂时无法读取下载信息，请刷新页面后重试。'; return; }
  const url = httpsUrl(siteConfig?.android?.url);
  if (!url) { feedback.textContent = 'Android 安装包下载入口正在准备中，请稍后再来。'; return; }
  feedback.textContent = '正在前往安装包下载地址…';
  window.location.assign(url);
});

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
