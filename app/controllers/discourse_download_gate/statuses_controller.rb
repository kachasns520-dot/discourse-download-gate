# frozen_string_literal: true

module DiscourseDownloadGate
  class StatusesController < BaseController
    def create
      topic_id = params[:topic_id].to_i
      return render json: { items: [] } if topic_id <= 0

      keys = grants
      return render json: { items: [] } if keys.empty?

      landing = DiscourseDownloadGate::SessionStore.landing_topic_id(session_id)
      if landing.present? && landing.to_i != topic_id
        return render json: { items: [] }
      end

      resources =
        DownloadGateResource.active.where(resource_key: keys).order(:id)

      items =
        resources.map do |resource|
          {
            resource_key: resource.resource_key,
            label: resource.file_name.presence || resource.title.presence || SiteSetting.download_gate_button_label,
          }
        end

      render json: { items: items }
    end
  end
end
