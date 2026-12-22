# frozen_string_literal: true

module DiscourseDownloadGate
  class SessionStore
    PREFIX = "dlg:sess:"

    def self.ttl
      SiteSetting.download_gate_session_ttl_minutes.to_i.minutes.to_i
    end

    def self.create(resource_key, landing_topic_id: nil)
      sid = SecureRandom.hex(24)
      data = { "g" => [resource_key], "t" => landing_topic_id }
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

    def self.landing_topic_id(sid)
      session(sid)["t"]
    end
  end
end
