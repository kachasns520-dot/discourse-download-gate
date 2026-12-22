# frozen_string_literal: true

module DiscourseDownloadGate
  module Throttle
    SCRIPT = <<~LUA
      local count = redis.call("INCR", KEYS[1])
      local ttl = redis.call("TTL", KEYS[1])
      if ttl < 0 then
        redis.call("EXPIRE", KEYS[1], ARGV[1])
      end
      return count
    LUA

    def self.allowed?(key, limit, ttl)
      full = "dlg:throttle:#{key}"
      count = Discourse.redis.eval(SCRIPT, keys: [full], argv: [ttl.to_i])
      count.to_i <= limit
    end
  end
end
