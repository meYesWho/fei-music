# 听书参考项目对齐 Implementation Plan

**Goal:** 复现参考项目听书页面与接口，并保留现有播放器。
**Architecture:** 独立标准签名传输与听书服务；首页、书库、搜索、章节页复用服务与现有播放会话。
**Tech Stack:** Flutter、Dart、http、crypto。

## Global Constraints
- 不修改音乐 API 基址；不修改参考项目；不覆盖现有 dist 和用户文件。
- 使用标准 appid=1005/clientver=20789；收费判断依据章节 fail_process_128 与 fail_process。
- 使用现有播放器与听书跨页会话，不发布、不打包发布版本、不推送。

## Task 1: 接口与数据
- [x] 先添加固定签名、免费书库、标签、搜索聚合、章节过滤分页测试并运行观察失败。
- [x] 新建 lib/services/kugou_audiobook_client.dart，提供 request(path, method, parameters, body, router)；新增 ApiClient.sendExternal，仅发送显式请求头且保留原始 envelope。
- [x] 扩展 AudiobookService：homeSection(String section)、freeLibrary({tagId,sort,gender,status,page,pageSize})、tags()、search(String keyword,{page,pageSize})、detail(Audiobook book)；保留已有 recommendations/freeNovels 兼容入口。chapters 使用标准签名，保留 total、过滤付费、hasMore 依据原始数量。
- [x] 运行 flutter test test/audiobook_service_test.dart test/kugou_audiobook_client_test.dart。

## Task 2: 页面
- [x] 添加首页分区与书库/搜索交互测试并观察原页面不满足需求。
- [x] 修改 lib/ui/pages/audiobook_page.dart，新建 audiobook_library_page.dart、audiobook_search_page.dart、audiobook_widgets.dart。保持 AudiobookSection 的公开 API 与 refresh 兼容首页嵌入。
- [x] 首页四分区横向卡片；书库四种筛选和分页；搜索书名作者，清空/重试和过时响应隔离；详情封面简介、章节搜索排序、顺序/随机播放、当前章节定位和自动分页。
- [x] 运行相关 widget 测试与静态分析。

## Task 3: 集成验证
- [x] 播放链路验证并添加必要听书 128K 支持，运行相关回归测试。
- [x] 实测所有上游接口与播放 URL，构建原生应用并记录可核实的结果。
- [x] 独立代码审查，修复重要问题，更新完成记录。

## 完成验证

- 57 项听书及相关播放/缓存/伴奏 API 回归通过。
- 新增页面、服务、模型、传输与测试静态分析通过；播放器文件仅有既存风格提示。
- 独立审查发现并修复随机队列与显示排序不一致；补充回归覆盖。
- 真实上游接口及正式128K播放地址验证通过，MP3 Range 请求206。临时网络探测测试已移除，避免常规测试依赖外网。
- 章节检索/排序/随机作用于已加载章节；默认顺序播放保留跨页续播。
- 未提交、推送或发布，未安装覆盖设备现有版本，未做设备实际试听。

Android 验证构建成功：`flutter build apk --debug --flavor kugouCompat --target-platform android-arm64`，产物 `build/app/outputs/flutter-apk/app-kugoucompat-debug.apk`。
