import { cp, mkdir, readFile, rm } from 'node:fs/promises';
const root = new URL('./', import.meta.url);
const config = JSON.parse(await readFile(new URL('site.config.json', root), 'utf8'));
for (const url of [config.android.url, config.weather?.url, config.ios.url]) {
  if (url && !/^https:\/\//i.test(url)) throw new Error('下载地址必须为 HTTPS 链接');
}
const dist = new URL('dist/', root);
await rm(dist, { recursive: true, force: true });
await mkdir(dist, { recursive: true });
for (const file of ['index.html', 'styles.css', 'app.js', 'site.config.json', 'assets']) {
  await cp(new URL(file, root), new URL(file, dist), { recursive: true });
}
console.log('官网构建完成：website/dist，可上传至 uniCloud 前端网页托管。');
