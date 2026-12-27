# frozen_string_literal: true

module DiscourseDownloadGate
  class ClaimsController < BaseController
    def create
      token = params[:token].to_s
      return render json: { ok: false, error: "missing_token" }, status: :bad_request if token.blank?

      unless DiscourseDownloadGate::Throttle.allowed?("claim:ip:#{ip_hash}", 30, 60)
        return render json: { ok: false, error: "rate_limited" }, status: :too_many_requests
      end

      payload = DiscourseDownloadGate::Token.verify(token)
      return render json: { ok: false, error: "invalid_token" }, status: :forbidden if payload.nil?

      resource = DownloadGateResource.active.find_by(resource_key: payload["r"].to_s)
      return render json: { ok: false, error: "not_found" }, status: :not_found if resource.nil?

      remaining = payload["exp"].to_i - Time.current.to_i + 60
      jti_key = "dlg:jti:#{payload["jti"]}"
      unless Discourse.redis.set(jti_key, "1", nx: true, ex: [remaining, 1].max)
        return render json: { ok: false, error: "replayed" }, status: :forbidden
      end

      sid = DiscourseDownloadGate::SessionStore.create(resource.resource_key, landing_topic_id: resource.topic_id)
      set_download_hint_cookie(resource.topic_id)
      expires_at = SiteSetting.download_gate_session_ttl_minutes.to_i.minutes.from_now

      secure_cookie = request.ssl? || SiteSetting.force_https
      cookies.encrypted[:dlg_sid] = {
        value: sid,
        httponly: true,
        secure: secure_cookie,
        same_site: :lax,
        expires: expires_at,
      }
      cookies[:_bypass_cache] = {
        value: "1",
        httponly: true,
        secure: secure_cookie,
        same_site: :lax,
        expires: expires_at,
      }

      log_event(resource, nil, "grant")

      render json: { ok: true, resource_key: resource.resource_key, topic_id: resource.topic_id }
    end
  end
end
