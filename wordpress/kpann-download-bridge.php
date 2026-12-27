<?php
/**
 * Plugin Name: Kpann Download Bridge
 * Description: 下载字段、同步到 Discourse、跳转入口
 * Version: 1.0.0
 * Author: kpann
 * Text Domain: kpann-download-bridge
 * Domain Path: /languages
 */

if (!defined('ABSPATH')) {
    exit;
}

define('DLG_META_FILE', '_dlg_file_name');
define('DLG_META_URL', '_dlg_url');
define('DLG_META_CODE', '_dlg_code');
define('DLG_META_EXPIRES', '_dlg_expires_at');
define('DLG_META_TOPIC', '_dlg_topic');
define('DLG_MIN_SECRET_LENGTH', 32);

add_action('init', function () {
    load_plugin_textdomain('kpann-download-bridge', false, dirname(plugin_basename(__FILE__)) . '/languages');
});

function dlg_option($key, $default = '')
{
    return get_option($key, $default);
}

function dlg_base()
{
    return untrailingslashit(dlg_option('dlg_b_base', ''));
}

function dlg_secret()
{
    if (defined('DLG_SECRET') && is_string(DLG_SECRET) && DLG_SECRET !== '') {
        $secret = DLG_SECRET;
    } else {
        $env = getenv('DLG_SECRET');
        $secret = is_string($env) && $env !== '' ? $env : dlg_option('dlg_secret', '');
    }

    return strlen((string) $secret) >= DLG_MIN_SECRET_LENGTH ? (string) $secret : '';
}

function dlg_sign($path, $body, $secret)
{
    return hash_hmac('sha256', "POST\n" . $path . "\n\n" . $body, $secret);
}

add_action('http_api_curl', function ($handle, $args) {
    $base = dlg_base();
    if ($base !== '' && isset($args['url']) && strpos($args['url'], $base) === 0) {
        curl_setopt($handle, CURLOPT_TCP_KEEPALIVE, 1);
        curl_setopt($handle, CURLOPT_FORBID_REUSE, false);
        curl_setopt($handle, CURLOPT_CONNECTTIMEOUT, 2);
    }
}, 10, 2);

add_action('admin_menu', function () {
    add_options_page(__('下载桥接', 'kpann-download-bridge'), __('下载桥接', 'kpann-download-bridge'), 'manage_options', 'dlg-bridge', 'dlg_settings_page');
});

add_action('send_headers', function () {
    $post_id = get_queried_object_id();
    if ($post_id && is_singular('post') && get_post_meta($post_id, DLG_META_URL, true)) {
        header('Referrer-Policy: no-referrer');
    }
});

add_action('wp_head', function () {
    $post_id = get_the_ID();
    if ($post_id && is_singular('post') && get_post_meta($post_id, DLG_META_URL, true)) {
        echo '<meta name="referrer" content="no-referrer">' . "\n";
    }
});

function dlg_settings_page()
{
    if (!current_user_can('manage_options')) {
        return;
    }

    if (isset($_POST['dlg_settings_nonce']) && wp_verify_nonce($_POST['dlg_settings_nonce'], 'dlg_settings')) {
        update_option('dlg_b_base', esc_url_raw(wp_unslash($_POST['dlg_b_base'] ?? '')));

        $new_secret = sanitize_text_field(wp_unslash($_POST['dlg_secret'] ?? ''));
        if ($new_secret !== '' && strlen($new_secret) < DLG_MIN_SECRET_LENGTH) {
            echo '<div class="notice notice-error"><p>' . esc_html__('共享密钥至少需要 32 个字符。', 'kpann-download-bridge') . '</p></div>';
        } else {
            if ($new_secret !== '') {
                update_option('dlg_secret', $new_secret, false);
            }
            echo '<div class="notice notice-success"><p>' . esc_html__('已保存。', 'kpann-download-bridge') . '</p></div>';
        }
    }

    $base = esc_attr(dlg_option('dlg_b_base', ''));
    $has_secret = dlg_secret() !== '';
    ?>
    <div class="wrap">
      <h1><?php echo esc_html__('下载桥接', 'kpann-download-bridge'); ?></h1>
      <form method="post">
        <?php wp_nonce_field('dlg_settings', 'dlg_settings_nonce'); ?>
        <table class="form-table">
          <tr>
            <th><label for="dlg_b_base"><?php echo esc_html__('B 站地址', 'kpann-download-bridge'); ?></label></th>
            <td><input type="url" class="regular-text" id="dlg_b_base" name="dlg_b_base" value="<?php echo $base; ?>" placeholder="https://discourse.example.com"></td>
          </tr>
          <tr>
            <th><label for="dlg_secret"><?php echo esc_html__('共享密钥', 'kpann-download-bridge'); ?></label></th>
            <td><input type="password" class="regular-text" id="dlg_secret" name="dlg_secret" value="" placeholder="<?php echo $has_secret ? esc_attr__('已保存，留空保持不变', 'kpann-download-bridge') : esc_attr__('粘贴至少 32 位共享密钥', 'kpann-download-bridge'); ?>" autocomplete="new-password"></td>
          </tr>
        </table>
        <p class="description"><?php echo esc_html__('密钥保存后不再回显；要更换时直接填新的，留空表示保持原值。也可以在 wp-config.php 中定义 DLG_SECRET 或设置环境变量 DLG_SECRET。', 'kpann-download-bridge'); ?></p>
        <?php submit_button(); ?>
      </form>
    </div>
    <?php
}

add_action('add_meta_boxes', function () {
    add_meta_box('dlg_download_box', __('下载设置', 'kpann-download-bridge'), 'dlg_render_box', 'post', 'normal', 'high');
    foreach (['normal', 'advanced', 'side'] as $context) {
        remove_meta_box('single_post_download', 'post', $context);
    }
}, 99);

function dlg_render_box($post)
{
    wp_nonce_field('dlg_save', 'dlg_nonce');
    $fields = [
        'dlg_file_name' => [__('文件名', 'kpann-download-bridge'), DLG_META_FILE],
        'dlg_url' => [__('网盘链接', 'kpann-download-bridge'), DLG_META_URL],
        'dlg_code' => [__('提取码', 'kpann-download-bridge'), DLG_META_CODE],
        'dlg_expires_at' => [__('到期日', 'kpann-download-bridge'), DLG_META_EXPIRES],
        'dlg_topic' => [__('指定 B 帖（可空）', 'kpann-download-bridge'), DLG_META_TOPIC],
    ];

    echo '<table class="form-table">';
    foreach ($fields as $name => $info) {
        $value = esc_attr(get_post_meta($post->ID, $info[1], true));
        echo '<tr><th><label for="' . esc_attr($name) . '">' . esc_html($info[0]) . '</label></th>';
        echo '<td><input type="text" class="regular-text" id="' . esc_attr($name) . '" name="' . esc_attr($name) . '" value="' . $value . '"></td></tr>';
    }
    echo '</table>';
    echo '<p class="description">' . esc_html__('「指定 B 帖」填完整帖子地址或帖子 ID，留空则从 B 站的随机池里选。填了网盘链接才会同步到 B 站。只有已发布文章才会对外显示下载按钮；草稿和私密文章不对外同步，管理员在预览时可以看到按钮用于检查。', 'kpann-download-bridge') . '</p>';
}

add_action('save_post', function ($post_id) {
    if (!isset($_POST['dlg_nonce']) || !wp_verify_nonce($_POST['dlg_nonce'], 'dlg_save')) {
        return;
    }

    if (defined('DOING_AUTOSAVE') && DOING_AUTOSAVE) {
        return;
    }

    if (wp_is_post_revision($post_id)) {
        return;
    }

    if (!current_user_can('edit_post', $post_id)) {
        return;
    }

    $map = [
        'dlg_file_name' => DLG_META_FILE,
        'dlg_url' => DLG_META_URL,
        'dlg_code' => DLG_META_CODE,
        'dlg_expires_at' => DLG_META_EXPIRES,
        'dlg_topic' => DLG_META_TOPIC,
    ];

    foreach ($map as $field => $meta) {
        $value = isset($_POST[$field]) ? wp_unslash($_POST[$field]) : '';

        if ($field === 'dlg_url') {
            $value = esc_url_raw($value);
        } else {
            $value = sanitize_text_field($value);
        }

        update_post_meta($post_id, $meta, $value);
    }

    dlg_queue_sync($post_id);
}, 20);

function dlg_should_sync($post_id)
{
    if (get_post_meta($post_id, DLG_META_URL, true) === '') {
        return false;
    }

    return get_post_status($post_id) === 'publish' || get_post_meta($post_id, '_dlg_synced', true) === '1';
}

function dlg_queue_sync($post_id)
{
    if (!dlg_should_sync($post_id)) {
        return;
    }

    update_post_meta($post_id, '_dlg_sync_state', 'queued');
    if (!wp_next_scheduled('dlg_retry_sync', [$post_id])) {
        wp_schedule_single_event(time(), 'dlg_retry_sync', [$post_id]);
    }
    if (function_exists('spawn_cron')) {
        spawn_cron();
    }
}

function dlg_sync($post_id)
{
    if (!dlg_should_sync($post_id)) {
        return;
    }

    $url = get_post_meta($post_id, DLG_META_URL, true);
    $base = dlg_base();
    $secret = dlg_secret();

    if (!$url || !$base || !$secret) {
        return;
    }

    $payload = [
        'wp_post_id' => $post_id,
        'wp_url' => get_permalink($post_id),
        'wp_title' => get_the_title($post_id),
        'file_name' => get_post_meta($post_id, DLG_META_FILE, true),
        'download_url' => $url,
        'code' => get_post_meta($post_id, DLG_META_CODE, true),
        'expires_at' => get_post_meta($post_id, DLG_META_EXPIRES, true),
        'topic' => get_post_meta($post_id, DLG_META_TOPIC, true),
        'status' => get_post_status($post_id) === 'publish' ? 'active' : 'paused',
    ];

    $payload['ts'] = time();
    $payload['nonce'] = bin2hex(random_bytes(16));

    $body = wp_json_encode($payload);
    $sig = dlg_sign('/dl/sync', $body, $secret);

    $response = wp_remote_post($base . '/dl/sync', [
        'timeout' => 2,
        'headers' => [
            'Content-Type' => 'application/json',
            'Accept' => 'application/json',
            'X-Requested-With' => 'XMLHttpRequest',
            'X-DLG-Signature' => $sig,
        ],
        'body' => $body,
    ]);

    $ok = !is_wp_error($response) && wp_remote_retrieve_response_code($response) < 300;

    if (!$ok) {
        $retries = (int) get_post_meta($post_id, '_dlg_sync_retries', true);

        if ($retries < 5) {
            update_post_meta($post_id, '_dlg_sync_retries', $retries + 1);
            update_post_meta($post_id, '_dlg_sync_state', 'failed');
            wp_schedule_single_event(time() + 300, 'dlg_retry_sync', [$post_id]);
        }

        error_log('DLG sync failed #' . $post_id . ' retry=' . $retries);
    } else {
        delete_post_meta($post_id, '_dlg_sync_retries');
        update_post_meta($post_id, '_dlg_synced', '1');
        update_post_meta($post_id, '_dlg_sync_state', get_post_status($post_id) === 'publish' ? 'synced' : 'paused');
    }
}

add_action('dlg_retry_sync', function ($post_id) {
    dlg_sync((int) $post_id);
});

add_filter('the_content', function ($content) {
    if (!is_singular('post') || !in_the_loop() || !is_main_query() || is_feed()) {
        return $content;
    }

    $post_id = get_the_ID();
    $can_preview = is_preview() && current_user_can('edit_post', $post_id);
    if ((get_post_status($post_id) !== 'publish' && !$can_preview) || !get_post_meta($post_id, DLG_META_URL, true)) {
        return $content;
    }

    $link = home_url('/dlg-go/' . $post_id . '/');

    return $content . '<div class="dlg-ad-isolated" style="margin:24px 0"><a class="dlg-link" href="' . esc_url($link) . '" style="display:inline-block;padding:12px 28px;background:#111;color:#fff;border-radius:6px;text-decoration:none;font-weight:600">' . esc_html__('资料下载（网盘中转）', 'kpann-download-bridge') . '</a></div>';
}, 20);

add_action('init', function () {
    add_rewrite_rule('^dlg-go/([0-9]+)/?$', 'index.php?dlg_go=$matches[1]', 'top');
});

add_filter('query_vars', function ($vars) {
    $vars[] = 'dlg_go';
    return $vars;
});

add_action('template_redirect', function () {
    $id = get_query_var('dlg_go');
    if (!$id) {
        return;
    }

    $post_id = (int) $id;
    $post = get_post($post_id);
    header('Referrer-Policy: no-referrer');
    $can_preview = current_user_can('edit_post', $post_id);
    if (!$post || ($post->post_status !== 'publish' && !$can_preview) || !get_post_meta($post_id, DLG_META_URL, true)) {
        wp_die(esc_html__('资源不存在。', 'kpann-download-bridge'), esc_html__('下载', 'kpann-download-bridge'), ['response' => 404]);
    }

    $code = dlg_ticket($post_id);
    if (!$code) {
        wp_die(esc_html__('下载暂不可用，请稍后再试。', 'kpann-download-bridge'), esc_html__('下载', 'kpann-download-bridge'), ['response' => 503]);
    }

    nocache_headers();
    header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
    wp_redirect(dlg_base() . '/dl/e/' . rawurlencode($code), 302);
    exit;
});

function dlg_ticket($post_id)
{
    $base = dlg_base();
    $secret = dlg_secret();

    if (!$base || !$secret) {
        return null;
    }

    $body = wp_json_encode([
        'wp_post_id' => $post_id,
        'ts' => time(),
        'nonce' => bin2hex(random_bytes(16)),
    ]);
    $sig = dlg_sign('/dl/ticket', $body, $secret);

    $response = wp_remote_post($base . '/dl/ticket', [
        'timeout' => 3,
        'headers' => [
            'Content-Type' => 'application/json',
            'Accept' => 'application/json',
            'X-Requested-With' => 'XMLHttpRequest',
            'X-DLG-Signature' => $sig,
        ],
        'body' => $body,
    ]);

    if (is_wp_error($response) || (int) wp_remote_retrieve_response_code($response) !== 200) {
        return null;
    }

    $data = json_decode(wp_remote_retrieve_body($response), true);

    return isset($data['code']) ? $data['code'] : null;
}

register_activation_hook(__FILE__, function () {
    flush_rewrite_rules();
});

register_deactivation_hook(__FILE__, function () {
    flush_rewrite_rules();
});
