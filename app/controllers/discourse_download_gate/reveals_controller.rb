# frozen_string_literal: true

module DiscourseDownloadGate
  class RevealsController < BaseController
    def create
      key = params[:resource_key].to_s
      return render json: { ok: false, error: "forbidden" }, status: :forbidden if grants.exclude?(key)

      resource = DownloadGateResource.active.find_by(resource_key: key)
      return render json: { ok: false, error: "not_found" }, status: :not_found if resource.nil?

      session_limit = SiteSetting.download_gate_max_reveals_per_session.to_i
      unless DiscourseDownloadGate::Throttle.allowed?("reveal:sess:#{session_id}", session_limit, 24.hours.to_i)
        return render json: { ok: false, error: "rate_limited" }, status: :too_many_requests
      end
      unless DiscourseDownloadGate::Throttle.allowed?("reveal:ip:#{ip_hash}", 60, 1.hour.to_i)
        return render json: { ok: false, error: "rate_limited" }, status: :too_many_requests
      end

      resource_limit = SiteSetting.download_gate_max_reveals_per_resource_hour.to_i
      unless DiscourseDownloadGate::Throttle.allowed?("reveal:res:#{resource.id}", resource_limit, 1.hour.to_i)
        return render json: { ok: false, error: "rate_limited" }, status: :too_many_requests
      end

      mirrors =
        resource
          .mirrors
          .usable
          .map do |mirror|
            {
              provider: mirror.provider,
              label: mirror.label.presence || mirror.provider,
              url: mirror.url,
              code: mirror.code,
            }
          end
          .reject { |m| m[:url].blank? }

      log_event(resource, nil, "reveal")

      render json: { ok: true, mirrors: mirrors }
    end
  end
end
