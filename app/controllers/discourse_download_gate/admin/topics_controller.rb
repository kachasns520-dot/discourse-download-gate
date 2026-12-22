# frozen_string_literal: true

module DiscourseDownloadGate
  module Admin
    class TopicsController < BaseController
      def show
        topic = DiscourseDownloadGate::TopicResolver.resolve(params[:q])
        return render json: { topic: nil } if topic.nil?

        render json: { topic: DiscourseDownloadGate::TopicResolver.payload(topic) }
      end
    end
  end
end
