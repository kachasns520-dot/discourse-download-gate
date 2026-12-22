# frozen_string_literal: true

module DiscourseDownloadGate
  module Admin
    class ResourcesController < BaseController
      def index
        scope =
          DownloadGateResource.includes(:topic, :mirrors).order(updated_at: :desc)

        if params[:q].present?
          query = "%#{params[:q].to_s.strip}%"
          scope =
            scope.where(
              "download_gate_resources.resource_key ILIKE :q OR download_gate_resources.title ILIKE :q",
              q: query,
            )
        end

        scope = scope.where(status: params[:status]) if params[:status].present?

        case params[:filter].to_s
        when "expiring"
          scope =
            scope
              .joins(:mirrors)
              .merge(DownloadGateMirror.expiring_within(7))
              .distinct
        when "expired"
          scope =
            scope
              .joins(:mirrors)
              .merge(DownloadGateMirror.where(status: "expired"))
              .distinct
        when "empty"
          scope = scope.left_joins(:mirrors).where(download_gate_mirrors: { id: nil })
        end

        total = scope.count
        resources = scope.limit(200).to_a

        render json: {
                 resources: resources.map { |resource| serialize(resource) },
                 total: total,
                 counts: counts,
               }
      end

      def show
        resource = DownloadGateResource.includes(:topic, :mirrors).find_by(id: params[:id])
        raise Discourse::NotFound if resource.nil?

        render json: { resource: serialize(resource) }
      end

      def create
        resource = DownloadGateResource.new(resource_params)
        resource.created_by_id = current_user.id
        resource.updated_by_id = current_user.id

        ActiveRecord::Base.transaction do
          resource.save!
          apply_mirrors(resource, params[:mirrors]) if params.key?(:mirrors)
        end

        render json: { resource: serialize(resource.reload) }
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.full_messages }, status: :unprocessable_entity
      end

      def update
        resource = DownloadGateResource.find_by(id: params[:id])
        raise Discourse::NotFound if resource.nil?

        ActiveRecord::Base.transaction do
          resource.assign_attributes(resource_params)
          resource.updated_by_id = current_user.id
          resource.save!
          apply_mirrors(resource, params[:mirrors]) if params.key?(:mirrors)
        end

        render json: { resource: serialize(resource.reload) }
      rescue ActiveRecord::RecordInvalid => e
        render json: { errors: e.record.errors.full_messages }, status: :unprocessable_entity
      end

      def destroy
        resource = DownloadGateResource.find_by(id: params[:id])
        raise Discourse::NotFound if resource.nil?

        resource.destroy!
        render json: { ok: true }
      end

      def toggle
        resource = DownloadGateResource.find_by(id: params[:id])
        raise Discourse::NotFound if resource.nil?

        resource.update!(status: resource.status == "active" ? "paused" : "active")
        render json: { resource: serialize(resource) }
      end

      private

      def resource_params
        params.permit(:resource_key, :topic_id, :title, :note, :status)
      end

      def serialize(resource)
        {
          id: resource.id,
          wp_post_id: resource.wp_post_id,
          resource_key: resource.resource_key,
          title: resource.title,
          note: resource.note,
          status: resource.status,
          topic:
            resource.topic &&
              {
                id: resource.topic.id,
                title: resource.topic.title,
                slug: resource.topic.slug,
                url: "/t/#{resource.topic.slug}/#{resource.topic.id}",
              },
          mirrors: resource.mirrors.map { |mirror| serialize_mirror(mirror) },
          created_at: resource.created_at&.iso8601,
          updated_at: resource.updated_at&.iso8601,
        }
      end

      def serialize_mirror(mirror)
        {
          id: mirror.id,
          provider: mirror.provider,
          label: mirror.label,
          url: mirror.url,
          code: mirror.code,
          position: mirror.position,
          expires_at: mirror.expires_at&.iso8601,
          status: mirror.status,
          usable: mirror.usable?,
        }
      end

      def apply_mirrors(resource, list)
        kept = []
        items =
          if list.respond_to?(:to_unsafe_h)
            value = list.to_unsafe_h
            value.is_a?(Hash) ? value.values : value
          elsif list.is_a?(Hash)
            list.values
          else
            Array(list)
          end

        items.each_with_index do |raw, index|
          item =
            if raw.respond_to?(:permit)
              raw
                .permit(
                  :id,
                  :provider,
                  :label,
                  :url,
                  :code,
                  :expires_at,
                  :status,
                  :position,
                  :_destroy,
                )
                .to_h
                .with_indifferent_access
            elsif raw.respond_to?(:to_h)
              raw.to_h.with_indifferent_access
            else
              {}
            end
          next if item[:_destroy].to_s == "true" || item[:destroy].to_s == "true"

          mirror =
            if item[:id].present?
              resource.mirrors.find_by(id: item[:id])
            else
              resource.mirrors.build
            end
          next if mirror.nil?

          mirror.provider = item[:provider].presence || "other"
          mirror.label = item[:label]
          mirror.position = index
          mirror.expires_at = parse_time(item[:expires_at])
          mirror.status =
            if mirror.expires_at.present? && mirror.expires_at <= Time.current
              "expired"
            else
              item[:status].presence || "active"
            end

          if item.key?(:url) && item[:url].present?
            mirror.url_encrypted = DiscourseDownloadGate::Cipher.encrypt(item[:url])
          end
          if item.key?(:code)
            mirror.code_encrypted = DiscourseDownloadGate::Cipher.encrypt(item[:code].presence)
          end

          mirror.save!
          kept << mirror.id
        end

        resource.mirrors.where.not(id: kept).destroy_all
        resource.mirrors.where(id: kept).each_with_index do |mirror, index|
          mirror.update_column(:position, index)
        end
      end

      def parse_time(value)
        return nil if value.blank?
        return value if value.is_a?(Time) || value.is_a?(DateTime)

        Time.zone.parse(value.to_s)
      rescue StandardError
        nil
      end

      def counts
        all = DownloadGateResource.all
        {
          total: all.count,
          active: all.where(status: "active").count,
          expiring:
            DownloadGateResource
              .joins(:mirrors)
              .merge(DownloadGateMirror.expiring_within(7))
              .distinct
              .count,
          expired:
            DownloadGateResource
              .joins(:mirrors)
              .merge(DownloadGateMirror.where(status: "expired"))
              .distinct
              .count,
          empty:
            DownloadGateResource.left_joins(:mirrors).where(download_gate_mirrors: { id: nil }).count,
        }
      end
    end
  end
end
