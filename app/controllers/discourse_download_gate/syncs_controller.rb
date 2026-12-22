# frozen_string_literal: true

module DiscourseDownloadGate
  class SyncsController < BaseController
    skip_before_action :ensure_same_origin
    before_action :verify_signature

    def create
      payload = JSON.parse(request.raw_post)

      unless fresh_request?(payload)
        return render json: { ok: false, error: "stale_request" }, status: :unauthorized
      end

      wp_id = payload["wp_post_id"].to_i
      return render json: { ok: false, error: "missing_wp_post_id" }, status: :bad_request if wp_id <= 0

      resource = nil

      ActiveRecord::Base.transaction do
        ActiveRecord::Base.connection.select_value("SELECT pg_advisory_xact_lock(#{wp_id})")

        resource = DownloadGateResource.find_or_initialize_by(wp_post_id: wp_id)
        resource.resource_key = "wp-#{wp_id}"
        resource.wp_url = payload["wp_url"]
        resource.title = payload["wp_title"].presence || resource.title
        resource.file_name = payload["file_name"]
        resource.status = "active" if resource.new_record?
        resource.topic_id = parse_topic_id(payload["topic"]) if payload["topic"].present?
        resource.save!

        resource.mirrors.destroy_all
        build_mirrors(resource, payload)
      end

      render json: { ok: true, resource_key: resource.resource_key, topic_id: resource.topic_id }
    rescue JSON::ParserError
      render json: { ok: false, error: "invalid_json" }, status: :bad_request
    end

    private

    def verify_signature
      body = request.raw_post
      given = request.headers["X-DLG-Signature"].to_s
      expected =
        OpenSSL::HMAC.hexdigest("SHA256", SiteSetting.download_gate_secret.to_s, body)

      if given.blank? || !ActiveSupport::SecurityUtils.secure_compare(given, expected)
        raise Discourse::InvalidAccess
      end
    end

    def fresh_request?(payload)
      ts = payload["ts"].to_i
      nonce = payload["nonce"].to_s
      return false if ts <= 0 || nonce.blank?
      return false if (Time.current.to_i - ts).abs > 300

      Discourse.redis.set("dlg:nonce:sync:#{nonce}", "1", nx: true, ex: 600)
    end

    def build_mirrors(resource, payload)
      mirrors = payload["mirrors"]

      if mirrors.is_a?(Array) && mirrors.any?
        mirrors.each_with_index do |mirror, index|
          next if !mirror.is_a?(Hash) || mirror["url"].blank?

          resource.mirrors.create!(
            provider: mirror["provider"].presence || guess_provider(mirror["url"]),
            label: mirror["label"].presence || payload["file_name"].presence || "网盘",
            url_encrypted: DiscourseDownloadGate::Cipher.encrypt(mirror["url"]),
            code_encrypted: DiscourseDownloadGate::Cipher.encrypt(mirror["code"].presence),
            expires_at: parse_time(mirror["expires_at"]),
            position: index,
            status: "active",
          )
        end
      elsif payload["download_url"].present?
        resource.mirrors.create!(
          provider: guess_provider(payload["download_url"]),
          label: payload["file_name"].presence || "网盘",
          url_encrypted: DiscourseDownloadGate::Cipher.encrypt(payload["download_url"]),
          code_encrypted: DiscourseDownloadGate::Cipher.encrypt(payload["code"].presence),
          expires_at: parse_time(payload["expires_at"]),
          position: 0,
          status: "active",
        )
      end
    end

    def parse_topic_id(value)
      raw = value.to_s.strip
      return nil if raw.blank?

      if (match = raw.match(%r{/t/[^/]+/(\d+)}))
        return match[1].to_i
      end

      raw.to_i if raw.match?(/\A\d+\z/)
    end

    def parse_time(value)
      return nil if value.blank?

      Time.zone.parse(value.to_s)
    rescue StandardError
      nil
    end

    def guess_provider(url)
      case url
      when /pan\.baidu\.com/
        "baidu"
      when /pan\.quark\.cn/
        "quark"
      when /aliyundrive|alipan/
        "aliyun"
      when /lanzou/
        "lanzou"
      when /123pan|pan\.123/
        "pan123"
      when /drive\.google/
        "google"
      when /mega\.nz/
        "mega"
      when /1drv|onedrive/
        "onedrive"
      else
        "other"
      end
    end
  end
end
