# frozen_string_literal: true

module DiscourseDownloadGate
  module TopicResolver
    def self.resolve(query)
      value = query.to_s.strip
      return nil if value.blank?

      if (match = value.match(%r{/t/([^/?#]+)/(\d+)}))
        return Topic.find_by(id: match[2].to_i)
      end

      return Topic.find_by(id: value.to_i) if value.match?(/\A\d+\z/)

      Topic.where("title ILIKE ?", "%#{value}%").order(:id).first
    end

    def self.payload(topic)
      return nil if topic.nil?

      {
        id: topic.id,
        title: topic.title,
        slug: topic.slug,
        category_id: topic.category_id,
        url: "/t/#{topic.slug}/#{topic.id}",
      }
    end
  end
end
