# frozen_string_literal: true

module DiscourseDownloadGate
  class TicketsController < BaseController
    skip_before_action :ensure_same_origin
    before_action :verify_signature

    def create
      payload = JSON.parse(request.raw_post)
      wp_id = payload["wp_post_id"].to_i

      resource = DownloadGateResource.active.find_by(wp_post_id: wp_id)
      return render json: { ok: false, error: "not_found" }, status: :not_found if resource.nil?

      code = SecureRandom.alphanumeric(12)
      Discourse.redis.setex(
        "dlg:ticket:#{code}",
        SiteSetting.download_gate_ticket_ttl_seconds.to_i,
        wp_id.to_s,
      )

      render json: { ok: true, code: code }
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
  end
end
