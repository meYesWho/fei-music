# 官网双应用下载实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在官网清楚呈现并提供音乐与天气 Android 下载。

**Architecture:** 扩展静态 JSON 配置，HTML 中渲染两个可访问的下载卡片，由现有前端脚本校验 HTTPS 地址并绑定下载按钮。天气介绍区使用同一配置能力并显示可下载状态。

**Tech Stack:** HTML、CSS、原生 JavaScript、JSON、Node.js 静态构建脚本。

## Global Constraints

- 保留音乐 App 首屏主展示。
- 天气 APK 地址仅使用用户提供的 HTTPS 地址。
- 不臆造天气版本和安装包大小。
- 不改其他 Mac 构建或工作区现存内容。
- 不提交本次页面实现，除实现前所需计划文档外。

---

### Task 1: 双应用下载信息与响应式展示

**Files:**
- Modify: `website/site.config.json`
- Modify: `website/index.html`
- Modify: `website/styles.css`
- Modify: `website/app.js`
- Modify: `website/DEPLOY.md`

**Interface:**
- 配置包含 `music`（保留现有 `android` 配置作为音乐兼容来源）和 `weather` 应用下载字段；页面将每个应用卡片的状态、按钮地址与辅助说明映射到各自配置。
- 按钮仅允许有效 HTTPS 地址，链接不可用时显示禁用状态与说明。

- [ ] 更新配置，保留音乐 APK 信息，新增用户提供的天气 APK URL。
- [ ] 把天气产品状态和下载区改为已可下载的双卡片布局。
- [ ] 增加桌面并排、窄屏堆叠的样式和键盘焦点态。
- [ ] 更新脚本以分别校验并导航到音乐、天气地址，同时维持现有 iOS 说明。
- [ ] 更新部署说明中的双应用下载字段。
- [ ] 运行 `node website/build.mjs`，用脚本核对 `dist` 配置、两个 APK 地址和页面状态，并执行 `git diff --check`。
