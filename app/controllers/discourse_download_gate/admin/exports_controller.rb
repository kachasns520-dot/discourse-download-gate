# frozen_string_literal: true

require "csv"

module DiscourseDownloadGate
  module Admin
    class ExportsController < BaseController
      skip_before_action :check_xhr

      def index
        csv = CSV.generate do |rows|
          rows << %w[
            wp_post_id
            title
            file_name
            topic_id
            resource_status
            provider
            label
            url
            code
            expires_at
            mirror_status
          ]

          DownloadGateResource.includes(:mirrors).find_each do |resource|
            if resource.mirrors.empty?
              rows << [
                resource.wp_post_id,
                resource.title,
                resource.file_name,
                resource.topic_id,
                resource.status,
                "",
                "",
                "",
                "",
                "",
                "",
              ]
              next
            end

            resource.mirrors.each do |mirror|
              rows << [
                resource.wp_post_id,
                resource.title,
                resource.file_name,
                resource.topic_id,
                resource.status,
                mirror.provider,
                mirror.label,
                mirror.url,
                mirror.code,
                mirror.expires_at&.iso8601,
                mirror.status,
              ]
            end
          end
        end

        send_data(
          "\uFEFF#{csv}",
          filename: "download-gate-#{Date.current.iso8601}.csv",
          type: "text/csv; charset=utf-8",
        )
      end
    end
  end
end
