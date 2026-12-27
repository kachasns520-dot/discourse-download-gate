# frozen_string_literal: true

require "csv"

module DiscourseDownloadGate
  module Admin
    class ImportsController < BaseController
      def create
        text = params[:csv].to_s
        return render json: { ok: false, error: "empty" }, status: :bad_request if text.blank?

        if text.bytesize > 2.megabytes
          return render json: { ok: false, error: "too_large" }, status: :payload_too_large
        end

        created = 0
        updated = 0
        errors = []

        CSV.parse(text, headers: true).each_with_index do |row, index|
          line = index + 2
          key = row["resource_key"].to_s.strip
          topic_id = row["topic_id"].to_i

          if key.blank? || topic_id <= 0
            errors << I18n.t("download_gate.admin.import_errors.missing_fields", line: line)
            next
          end

          resource = DownloadGateResource.find_or_initialize_by(resource_key: key)
          is_new = resource.new_record?
          resource.topic_id = topic_id
          resource.title = row["title"].presence || resource.title
          resource.status = "active"

          mirror_attrs = {
            provider: row["provider"].presence || "other",
            label: row["label"].presence,
            position: resource.mirrors.size,
          }

          begin
            ActiveRecord::Base.transaction do
              resource.save!
              mirror = resource.mirrors.build(mirror_attrs)
              mirror.url_encrypted = DiscourseDownloadGate::Cipher.encrypt(row["url"].to_s.strip)
              mirror.code_encrypted = DiscourseDownloadGate::Cipher.encrypt(row["code"].presence)
              mirror.expires_at = Time.zone.parse(row["expires_at"].to_s) if row["expires_at"].present?
              mirror.status = "active"
              mirror.save!
            end
            is_new ? created += 1 : updated += 1
          rescue ActiveRecord::RecordInvalid => e
            errors << I18n.t("download_gate.admin.import_errors.invalid_row", line: line, message: e.record.errors.full_messages.join(", "))
          end
        end

        render json: { ok: true, created: created, updated: updated, errors: errors }
      end
    end
  end
end
