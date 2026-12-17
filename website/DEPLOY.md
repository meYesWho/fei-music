# 慧声飞扬官网

独立静态站点，无需安装 npm 依赖。Node.js 18 及以上。

## 预览和构建

```sh
cd website
npm run dev
npm run build
npm run preview
```

预览地址为 http://127.0.0.1:4173。构建结果在 `website/dist/`。

## 配置下载

将 APK 上传到 uniCloud 云存储或其他稳定的 HTTPS 文件托管，获得公开下载地址。编辑 `site.config.json`：

- `android.url`：音乐应用 APK 的 HTTPS 下载地址。页面使用此地址提供慧声飞扬下载。
- `android.size`：实际安装包大小；默认 25.7 MB 对应当前兼容版构建。
- `android.minimum`：音乐应用支持的系统和架构说明。
- `weather.url`：天气应用 APK 的 HTTPS 下载地址。
- `weather.minimum`：天气应用平台说明；未配置时页面使用“Android 版”。
- `version`：实际发布版本号。
- `ios.url`：可选的 IPA 下载地址。提供后在 iPhone 安装说明中显示链接，仍需 SideStore 等签名安装。

不要填写本地文件路径或会失效的临时签名链接。请先验证下载地址可直接获取 APK，更新音乐应用安装包大小和版本号后重新构建；天气应用目前不单独显示未经确认的版本号或包体大小。此官网不自动查询 GitHub，也不在页面加载时下载 APK。

## uniCloud 前端网页托管

1. 启用前端网页托管，上传 **dist 目录里面的文件** 到站点根目录。
2. 确保根目录下有 `index.html`、`site.config.json`、`styles.css`、`app.js` 和 `assets/`。
3. 使用托管平台提供的测试域名验收，按平台要求配置自定义域名和 HTTPS。
4. `index.html`、`site.config.json` 建议不缓存或短缓存，更新版本时刷新 CDN 缓存。资源路径使用相对路径，也能放在子目录。
5. 真机确认下载链接、图片、手机导航和 iOS 安装说明。APK 下载流量单独按云存储或 CDN 套餐计费。

上线前按实际运营主体补充必要的联系方式、域名备案信息等。目前没有填写任何虚构备案号、官方合作或应用商店链接。

## 素材

音乐界面来自仓库 screenshots 的实际截图，已压缩为 WebP。电影专区 cinema-home.svg 与 cinema-detail.svg 是自制概念图，非已上线功能，慧影飞汐标注为正在开发中。SVG 需要以 image/svg+xml 类型返回，普通静态网页托管通常会自动识别。
