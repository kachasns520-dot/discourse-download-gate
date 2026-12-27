# frozen_string_literal: true

module DiscourseDownloadGate
  class StatusesController < BaseController
    def create
      topic_id = params[:topic_id].to_i
      return render json: { items: [] } if topic_id <= 0

      keys = grants
      return render json: { items: [] } if keys.empty?

      landing = DiscourseDownloadGate::SessionStore.landing_map(session_id)
      key = landing[topic_id.to_s]
      return render json: { items: [] } if key.blank? || !keys.include?(key)

      resources =
        DownloadGateResource
          .active
          .where(resource_key: key)
          .joins(:mirrors)
          .merge(DownloadGateMirror.usable)
          .reorder(nil)
          .distinct

      label = SiteSetting.download_gate_button_label.presence || I18n.t("download_gate.button")

      items =
        resources.map do |resource|
          {
            resource_key: resource.resource_key,
            label: label,
            file_name: resource.file_name.presence,
          }
        end

      render json: { items: items }
    end
  end
end
