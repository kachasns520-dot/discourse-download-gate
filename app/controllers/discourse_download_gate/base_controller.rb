# frozen_string_literal: true

module DiscourseDownloadGate
  class BaseController < ::ApplicationController
    requires_plugin DiscourseDownloadGate::PLUGIN_NAME

    skip_before_action :verify_authenticity_token
    before_action :ensure_enabled
    before_action :ensure_same_origin

    private

    def ensure_enabled
      raise Discourse::NotFound unless SiteSetting.download_gate_enabled
    end

    def ensure_same_origin
      origin = request.headers["Origin"]
      return if origin.blank?

      allowed = [request.base_url]
      allowed << Discourse.base_url if Discourse.respond_to?(:base_url)
      allowed = allowed.compact.map { |url| url.to_s.chomp("/") }

      return if allowed.include?(origin.chomp("/"))

      raise Discourse::InvalidAccess
    end

    def verify_hmac_signature!
      body = request.raw_post
      given = request.headers["X-DLG-Signature"].to_s
      expected =
        OpenSSL::HMAC.hexdigest("SHA256", SiteSetting.download_gate_secret.to_s, body)

      return if given.present? && ActiveSupport::SecurityUtils.secure_compare(given, expected)

      raise Discourse::InvalidAccess
    end

    def session_id
      @session_id ||= cookies.encrypted[:dlg_sid]
    end

    def grants
      @grants ||= DiscourseDownloadGate::SessionStore.grants(session_id)
    end

    def ip_hash
      @ip_hash ||= Digest::SHA256.hexdigest("#{request.remote_ip}#{Rails.application.secret_key_base}")[0, 16]
    end

    def ua_hash
      @ua_hash ||= Digest::SHA256.hexdigest(request.user_agent.to_s)[0, 16]
    end

    def log_event(resource, mirror, kind)
      DownloadGateEvent.create!(
        resource_id: resource&.id,
        mirror_id: mirror&.id,
        topic_id: resource&.topic_id,
        user_id: current_user&.id,
        session_hash: session_id.presence && Digest::SHA256.hexdigest(session_id)[0, 16],
        ip_hash: ip_hash,
        ua_hash: ua_hash,
        kind: kind,
      )
    rescue StandardError => e
      Rails.logger.warn("[download_gate] event log failed: #{e.class}: #{e.message}")
    end
  end
end
