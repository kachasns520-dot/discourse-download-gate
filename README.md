# discourse-download-gate 1.0.0

WordPress（A 站）→ Discourse（B 站）双站下载导流插件。

A 站发下载帖，B 站只在携带来源凭证的访客面前显示下载操作；直访 B 站的 HTML、JSON、RSS 不含按钮和真实网盘链接，用户点击按钮后由服务端按会话下发链接与提取码。

## 版本与变更

- B 站 Discourse 插件：`plugin.rb` 版本 `1.0.0`，`required_version: 2026.10.0`
- A 站 WordPress 插件：`wordpress/kpann-download-bridge.php` 版本 `1.0.0`
- 变更记录见 `CHANGELOG.md`

## 目录

- 根目录：Discourse 插件（`plugin.rb` 在根，可直接 clone 到 `plugins/`）
- `wordpress/kpann-download-bridge.php`：WordPress 单文件插件
- `docs/AUDIT.md`：2026-12-22 的历史审计记录
- `spec/`：RSpec 测试

## Discourse 端安装

```bash
cd /var/discourse
./launcher rebuild app
```

站点设置：

- `download_gate_secret`：与 WordPress 相同的共享密钥，**至少 32 字符**；也可用环境变量 `DISCOURSE_DOWNLOAD_GATE_SECRET` 覆盖
- `download_gate_landing_topics`：随机落地帖子池（多个帖子 ID，逗号分隔）
- `download_gate_fallback_topic_id`：兜底落地帖子 ID（留空时自动选择可见公开帖）

## WordPress 端安装

放到 `wp-content/plugins/kpann-download-bridge/`，启用后在「设置 → 下载桥接」配置 B 站地址与共享密钥（也可在 `wp-config.php` 定义 `DLG_SECRET` 或设置环境变量 `DLG_SECRET`，至少 32 字符）。

- 只有 **已发布 (`publish`)** 且有网盘链接的文章才会对外开放下载；草稿/私密/回收站不会产生可下载状态。管理员登录后使用文章「预览」可以看到按钮用于检查。
- 保存文章时异步排队同步，不再阻塞编辑页。
- 前台按钮使用 `dlg-ad-isolated` 隔离类与 24px 上下间距，文案为「资料下载（网盘中转）」，不占用大块空白。

## 链路

```
WP 按钮 → /dlg-go/<post_id>/ → B /dl/ticket（HMAC 签名 + 时间窗 + nonce）
        → 12 位一次性短码（5 分钟）
        → B /dl/e/<code> → Redis GETDEL → 302 落地帖
        → 帖子首楼 JS /dl/v1/status → 会话授权按钮
        → 点击 /dl/v1/reveal → 网盘链接 + 提取码
```

## 安全与合规

- HMAC-SHA256：签名覆盖 method + path + query + body，时间窗 ±300 秒，Redis 全局 nonce 防重放；空白或短于 32 字符的密钥 fail-closed。
- 短码一次性、Redis `GETDEL` 原子消费。
- 链接与提取码 AES-256-GCM 加密存库，不下发到 HTML/JSON；仅授权会话 reveal 返回。
- 会话 Cookie `dlg_sid` 使用 Rails 加密 Cookie、`HttpOnly`、`SameSite=Lax`、HTTPS 下 `Secure`；`_bypass_cache` 同步安全属性。
- `download_gate_require_login` 在 entry/status/reveal/claim 全链路生效。
- 文案中性化，按钮与内容/广告位物理隔离；测试站禁止加载真实 Google AdSense，仅用本地 mock 占位验收。

## 测试

```bash
LOAD_PLUGINS=1 bundle exec rspec plugins/discourse-download-gate/spec
bundle exec rubocop plugins/discourse-download-gate
```

2026-12-27 基线：RSpec 33 例 0 失败，RuboCop 0 offense，ESLint/Stylelint 0，PHP `php -l` 通过。
