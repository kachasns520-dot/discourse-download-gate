# frozen_string_literal: true

module DiscourseDownloadGate
  class DemosController < BaseController
    before_action :ensure_admin

    def show
      resource = DownloadGateResource.active.find_by(resource_key: params[:resource_key].to_s)
      raise Discourse::NotFound if resource.nil?

      topic = Topic.find_by(id: resource.topic_id)
      raise Discourse::NotFound if topic.nil?

      token =
        DiscourseDownloadGate::Token.sign(
          "r" => resource.resource_key,
          "exp" => (Time.current + SiteSetting.download_gate_token_ttl_seconds.to_i).to_i,
          "iat" => Time.current.to_i,
          "jti" => SecureRandom.hex(12),
        )

      redirect_to "/t/#{topic.slug}/#{topic.id}#dlg=#{token}"
    end

    private

    def ensure_admin
      raise Discourse::InvalidAccess unless current_user&.admin?
    end
  end
end
