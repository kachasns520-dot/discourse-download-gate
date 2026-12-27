# Changelog

## 1.0.0 — 2026-12-27

### AdSense 合规与防作弊
- 下载按钮移出 `.cooked`，放入独立 `.dlg-ad-isolated` 区块；使用 24px 上下间距，避免页面出现大块空白，同时保持与广告区域的独立容器隔离。
- A 站前台按钮改为中性文案「资料下载（网盘中转）」，同样使用 `dlg-ad-isolated` 与 24px 间距。
- 统一按钮/后台/错误提示的中性资源下载文案，减少版权敏感词和误导性 CTA。
- 测试站禁止连接真实 Google AdSense；验收只用本地 mock 广告占位并断言无广告网络请求。

### 安全
- 新增 `DiscourseDownloadGate::Secret`：支持 `DISCOURSE_DOWNLOAD_GATE_SECRET` 环境变量优先，SiteSetting 兜底；空密钥或短于 32 字符时 fail-closed；禁止回退 `secret_key_base`。
- WordPress 支持 `DLG_SECRET` 常量/环境变量优先，wp_options 兜底且不回显。
- HMAC 签名规范升级为 `METHOD\nPATH\nQUERY\nBODY`，阻止跨端点重放；Redis nonce 改为全局命名空间。
- Token HMAC 使用完整 64 位 hex，并校验 `iat/exp` 关系。
- `download_gate_require_login` 在 `/dl/e/:code`、`/dl/v1/status`、`/dl/v1/reveal`、`/dl/v1/claim` 全链路生效。
- Cookie 统一 `HttpOnly`、`SameSite=Lax`，HTTPS/force_https 下 `Secure`；`_bypass_cache` 同步安全属性。
- A 站带下载按钮页面、`/dlg-go/` 跳转及 B 站 `/dl/e` 中转响应增加 `Referrer-Policy: no-referrer`，不把来源域名传给 B 站或 Google。
- WP 草稿/私密/回收站文章不再对外开放下载或同步为 active；`/dlg-go` 对公开访问校验 `publish` 状态；管理员在草稿预览时可看到按钮并验证跳转。

### 性能与稳定性
- WP `save_post` 改为异步排队同步（`wp_schedule_single_event` + `spawn_cron`），保存文章不再阻塞；超时缩短并保留重试。
- WP→B 请求设置连接超时与 TCP keep-alive；ticket 请求校验 HTTP 状态。
- 同步遇到不存在 topic 时清空绑定并走落地池/公开兜底帖，不再 422 拖垮重试；空镜像 payload 保留已有镜像。
- 落地池全失效时按 `download_gate_fallback_topic_id` → 最近可见公开普通帖优雅兜底。
- B 站按钮增加中性标签，文件名只做 title/附加信息，不作为 CTA 文案。

### 移动端与本地化
- 剪贴板复制增加 Clipboard API 失败回退 `execCommand`、返回值校验与手动复制提示，适配微信/iOS 受限 WebView。
- 后台 GJS 修复 ESLint（Discourse template attribute grouping、import 排序、`discourse-i18n`、插件 API 版本）与 Stylelint media range。
- 补齐 en/zh_CN 客户端/服务端语言键，清理控制器/后台硬编码；WP 全部用户可见文案使用 `__()`/`esc_html__()`/`esc_attr__()` 文本域。

### 测试与发版
- 新增 `download_gate_hardening_spec.rb`：空密钥、跨端点重放、require_login 全链路、无效 topic 同步、保留镜像、落地池兜底、中性标签。
- RSpec 33 例全通过；RuboCop、ESLint、Stylelint、PHP 语法 0 报错。
- 两端版本号统一为 `1.0.0`；新增 `README.md` 更新与 `CHANGELOG.md`。
