# frozen_string_literal: true

module DiscourseDownloadGate
  module Admin
    class EventsController < BaseController
      def index
        events = DownloadGateEvent.order(id: :desc).limit(100)

        render json: {
                 total: DownloadGateEvent.count,
                 events: events.map { |event| serialize(event) },
               }
      end

      def destroy
        scope = DownloadGateEvent.all
        scope = scope.where("created_at < ?", Time.zone.parse(params[:before].to_s)) if params[:before].present?
        deleted = scope.delete_all

        render json: { ok: true, deleted: deleted }
      end

      private

      def serialize(event)
        {
          id: event.id,
          kind: event.kind,
          resource_id: event.resource_id,
          topic_id: event.topic_id,
          user_id: event.user_id,
          ip_hash: event.ip_hash,
          created_at: event.created_at&.iso8601,
        }
      end
    end
  end
end
