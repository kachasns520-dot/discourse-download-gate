# frozen_string_literal: true

module DiscourseDownloadGate
  module Throttle
    def self.allowed?(key, limit, ttl)
      full = "dlg:throttle:#{key}"
      count = Discourse.redis.incr(full)
      Discourse.redis.expire(full, ttl.to_i) if count == 1
      count <= limit
    end
  end
end
