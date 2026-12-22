# discourse-download-gate

WordPress（A 站）→ Discourse（B 站）双站下载导流插件。

A 站发下载帖，B 站只在「从 A 站带凭证跳转」的访客面前显示下载按钮；直访 B 站的 HTML、JSON、RSS、DOM 里都没有按钮和真实网盘链接，点按钮后服务端才下发链接与提取码。

## 结构

- 根目录：Discourse 插件（`plugin.rb` 在根，可直接 clone 到 `plugins/`）
- `wordpress/kpann-download-bridge.php`：WordPress 插件（单文件，装到 `wp-content/plugins/kpann-download-bridge/`）
- `docs/AUDIT.md`：2026-12-22 的审计与实测记录

## Discourse 端安装

```bash
cd /var/discourse
# app.yml 的 plugins 段加：
#   - git clone https://github.com/kachasns520-dot/discourse-download-gate.git
./launcher rebuild app
```

插件设置里填：

- `download gate secret`：与 WordPress 端相同的 64 位字符串
- `download gate landing topics`：随机落地帖子池（可多个）

## WordPress 端安装

把 `wordpress/kpann-download-bridge.php` 放到 `wp-content/plugins/kpann-download-bridge/`，启用。

设置 → 下载桥接：

- B 站地址：`https://meta.kpoppann.com`
- 共享密钥：与 Discourse 端一致

发文章时在「下载设置」里填文件名、网盘链接、提取码、到期日；「指定 B 帖」可填完整地址或帖子 ID，留空走随机池。正文会自动出现「下载：文件名」按钮，指向 `/dlg-go/<post_id>/`。

## 链路

```
WP 按钮 → /dlg-go/<post_id>/ → 302
        → B /dl/ticket → 12 位短码（5 分钟）
        → B /dl/e/<code> → GETDEL → 302 到落地帖
        → 帖子首楼 JS /dl/v1/status → 按钮
        → 点击 /dl/v1/reveal → 网盘链接 + 提取码
```

## 安全

- HMAC-SHA256 签名，两端共享密钥
- 短码一次性、5 分钟过期、Redis GETDEL 原子消费
- 链接与提取码 AES-256-GCM 加密存库，不下发到 DOM
- 会话 HttpOnly cookie，30 分钟；`_bypass_cache` 绕过 Discourse 匿名缓存
- 会话限流 5 次/24h，IP 限流 60 次/1h

## 测试

```bash
LOAD_PLUGINS=1 bundle exec rspec plugins/discourse-download-gate/spec
bundle exec rubocop plugins/discourse-download-gate
```

2026-12-22 基线：RSpec 15 例 0 失败，RuboCop 0 offense。

## 已知问题

见 `docs/AUDIT.md`，P0 为签名请求可重放，P1 为并发 sync 500、WP 多网盘同步缺失等。
