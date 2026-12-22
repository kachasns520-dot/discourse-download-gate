# 审计与实测记录（2026-12-22）

环境：Discourse dev 23.165.248.117:3000；WordPress 正式站 kpoppann.com。

## 基线

- RSpec：15 examples, 0 failures
- RuboCop：28 files, 0 offenses

## 实测通过

| 场景 | 结果 |
|---|---|
| 直访 HTML / JSON / RSS | 0 命中（按钮、网盘 URL、提取码） |
| 全链路 | ticket 12 位 → entry 302 → status 有项 → reveal 有链接 |
| 短码二次使用 | 410 |
| 短码 TTL 1 秒 | 410 |
| 篡改 HMAC / payload | 403 / 403 |
| 篡改 cookie | items 为空 |
| 越权 reveal / status | 403 / 空 |
| 会话限流 | 5×200，第 6 次 429 |
| IP 上限 | 预置 60 后 429 |
| 并发抢码 | 1×302，9×410 |
| 随机池空 | 404 纯文本，不 500 |
| 回收站帖子 | Topic.find_by 返回 nil，走回退 |
| 手机 390px | scrollWidth 375，无横向溢出 |

## 未通过

| 编号 | 问题 | 证据 |
|---|---|---|
| P0-1 | /dl/sync 与 /dl/ticket 可无限重放 | sync 两次 200；ticket 两次返回不同 code |
| P1-1 | WP 保存被 /dl/sync 阻塞，失败只写日志 | wp-plugin.php:138、165-178 |
| P1-2 | 并发 /dl/sync 返回 500/422 | 10 并发：5×200、2×422、3×500 |
| P1-3 | WP→B 同步只支持一个网盘 | mirrors[] 被忽略，DB 只 1 条 |
| P1-4 | 落地帖不校验分类权限 | entries_controller.rb:59-74 |
| P1-5 | IP 限流可被 X-Forwarded-For 绕过 | 伪造 XFF 后生成新 ip_hash |
| P1-6 | /dlg-go/ 302 无 no-store | wp-plugin.php:207-225 |
| P1-7 | 密钥明文存 wp_options 且回显 | wp-plugin.php:46、64 |
| P2-1 | 过期镜像仍显示按钮 | status 有项，reveal mirrors:[] |
| P2-2 | mirrors 重建窗口偶发空 | 并发 30 次 reveal，1 次空 |
| P2-3 | 同浏览器两资源互相覆盖会话 | 第二个资源进入后第一个 topic 返回空 |
| P2-4 | Throttle incr/expire 非原子 | throttle.rb:5-10 |
| P2-5 | sync 强制 active，覆盖手动暂停 | syncs_controller.rb:18 |
| P2-6 | 清空「指定 B 帖」不生效 | syncs_controller.rb:19 |
| P2-7 | ensure_same_origin 依赖 base_url | base_controller.rb:17-23 |

## 修复优先级

1. P0-1：payload 加 ts + nonce，验签后校验时间窗与 Redis SETNX
2. P1-1/P1-2：WP 改非阻塞 + 重试；sync 改 upsert + 行锁
3. P1-3：sync 支持 mirrors[]
4. P1-4：落地帖用 Guardian.can_see? 过滤
5. P1-5/P1-6/P1-7：反代 XFF、302 no-store、密钥不回显

## 修复记录（2026-12-22）

- P0-1 已修：/dl/sync 与 /dl/ticket 要求 ts + nonce，时间窗 ±300 秒，Redis SETNX 10 分钟；WP 端同步发送 ts/nonce。实测重放 401、时间窗外 401；RSpec 19 例 0 失败。
- P1-6 已修：/dlg-go/ 加 nocache_headers 与 Cache-Control: no-store。实测响应头含 no-store。
- P1-7 部分修：密钥输入改为 password；页面仍包含管理员可见的 value，完整隐藏需改为「不回显、仅在新值时更新」。

## 修复记录二（2026-12-22）

- P1-2 已修：sync 用 pg_advisory_xact_lock + 事务；10 并发（唯一 nonce）全部 200，最终 1 资源 1 mirror。
- P1-3 已修：sync 支持 mirrors[]；3 个网盘入库，reveal 返回 3 条。
- P2-2 已修：mirrors 重建在事务内；并发 5 次 reveal 0 次空。
- P2-5 已修：仅新建资源时置 active，暂停资源 sync 后仍 paused。
- P1-1 已修（代码层）：sync 超时 8→3 秒；失败排 WP cron 重试最多 5 次（5 分钟间隔），成功清除计数；ticket 超时 8→5 秒。

## 修复记录三（2026-12-22）

- P1-4 已修：落地帖选择只接受 regular archetype、非 read_restricted 分类、Guardian.new.can_see? 为真的帖子。实测私密分类帖子匿名访问 404，entry 回退到公开池 872。

## 修复记录四（2026-12-22）

- P1-5：加按资源限流（默认 200 次/小时），IP 被伪造时仍有限；反代需把 X-Forwarded-For 覆盖为 $remote_addr，Cloudflare 用 CF-Connecting-IP。
- P1-7 完整：密钥输入不回显，留空保持原值。
- P2-1：status 过滤无可用 mirror 的资源，过期资源不再显示按钮。
- P2-3：同一浏览器复用 dlg_sid，session 存 topic→resource 映射，两个落地页都保留。
- P2-4：Throttle 改 Lua 原子 INCR+TTL。
- P2-6：payload 带空 topic 时清空 topic_id。
- P2-7：ensure_same_origin 同时接受 request.base_url 与 Discourse.base_url。
- P3：CSV 上限 2MB；log_event 失败写 Rails.logger。
- RSpec 26 例 0 失败，RuboCop 0。

## 交互修正（2026-12-22）

- 复制按钮改为只复制提取码本身（裸码，无“提取码：”前缀、无链接）；没有提取码时隐藏该按钮；链接用“打开”按钮直接打开。

## 数据导出与清理（2026-12-22）

- 后台新增「导出 CSV」：GET /dl/admin/export，解密后导出 wp_post_id、标题、文件名、帖子、网盘、链接、提取码、到期、状态。
- 后台新增「审计日志」：GET /dl/admin/events 最近 100 条，DELETE /dl/admin/events 清空（支持 before 参数按时间清）。
- 资源列表保留单条删除；导出与日志均 admin-only。

## 样式修正（2026-12-22）

- 去掉插件按钮的 hover/focus 多余边框：资源行操作、导出 CSV、审计日志开关、筛选按钮（选中态保留 tertiary 边框）、前台面板的打开/复制按钮。
