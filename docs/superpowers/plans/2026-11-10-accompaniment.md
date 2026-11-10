# 服务端伴奏切换 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 接入服务端伴奏匹配接口，并在播放页提供原唱/伴奏切换。

**Architecture:** MusicApi 负责接口请求和 URL 解析；PlayerController 负责当前歌曲的原唱/伴奏状态、地址缓存和进度保持；PlayerPage 负责入口和状态展示。伴奏不可用时保持原唱。

**Tech Stack:** Flutter/Dart、http ApiClient、just_audio、flutter_test。

## Global Constraints

- 不修改现有首页和播放器视觉改动。
- 不新增第三方依赖。
- 不实现本地人声分离。

### Task 1: API response parsing

**Files:**
- Modify: `lib/services/music_api.dart`
- Test: `test/music_api_accompaniment_test.dart`

- [ ] 写测试覆盖顶层 URL、`data.url` 和空响应。
- [ ] 先运行测试确认新方法缺失而失败。
- [ ] 增加 `AccompanimentMatch` 和 `accompanimentMatch(Song)`，解析 URL 并在无 URL 时返回 null。
- [ ] 运行测试确认通过。

### Task 2: Player state and source switching

**Files:**
- Modify: `lib/controllers/player_controller.dart`
- Test: `test/player_accompaniment_test.dart`

- [ ] 写测试覆盖默认原唱、成功切换、失败保持原唱。
- [ ] 先运行测试确认失败。
- [ ] 增加伴奏状态和切换方法，复用当前歌曲加载逻辑并恢复进度。
- [ ] 运行相关测试确认通过。

### Task 3: Playback page entry

**Files:**
- Modify: `lib/ui/pages/player_page.dart`
- Test: `test/player_page_accompaniment_test.dart`

- [ ] 写测试确认匹配成功时显示入口，未匹配时隐藏。
- [ ] 先运行测试确认失败。
- [ ] 接入入口、加载状态和切换反馈。
- [ ] 运行页面测试和静态分析。
