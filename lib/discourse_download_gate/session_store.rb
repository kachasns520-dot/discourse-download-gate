# frozen_string_literal: true

module DiscourseDownloadGate
  class SessionStore
    PREFIX = "dlg:sess:"

    def self.ttl
      SiteSetting.download_gate_session_ttl_minutes.to_i.minutes.to_i
    end

    def self.create(resource_key, landing_topic_id: nil)
      sid = SecureRandom.hex(24)
      data = { "g" => [resource_key], "l" => {} }
      data["l"][landing_topic_id.to_s] = resource_key if landing_topic_id.present?
      Discourse.redis.setex(PREFIX + sid, ttl, JSON.generate(data))
      sid
    end

    def self.session(sid)
      return {} if sid.blank?

      raw = Discourse.redis.get(PREFIX + sid)
      raw ? JSON.parse(raw) : {}
    rescue StandardError
      {}
    end

    def self.grants(sid)
      Array(session(sid)["g"])
    end

    def self.landing_map(sid)
      data = session(sid)
      map = data["l"].is_a?(Hash) ? data["l"].dup : {}

      if map.empty? && data["t"].present?
        key = Array(data["g"]).first
        map[data["t"].to_s] = key if key
      end

      map
    end

    def self.grant(sid, resource_key, landing_topic_id)
      data = session(sid)
      return false if data.empty?

      keys = Array(data["g"])
      keys << resource_key if keys.exclude?(resource_key)

      map = landing_map(sid)
      map[landing_topic_id.to_s] = resource_key

      data["g"] = keys
      data["l"] = map
      data.delete("t")

      Discourse.redis.setex(PREFIX + sid, ttl, JSON.generate(data))
      true
    end
  end
end
