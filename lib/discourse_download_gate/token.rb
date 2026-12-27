# frozen_string_literal: true

module DiscourseDownloadGate
  class Token
    VERSION = "v1"
    SANITY_MAX_TTL = 3600

    def self.secret
      DiscourseDownloadGate::Secret.hmac_secret
    end

    def self.sign(payload)
      raw_secret = secret
      raise MissingSecret, "download_gate_secret is missing or too short" if raw_secret.blank?

      body = Base64.urlsafe_encode64(JSON.generate(payload), padding: false)
      sig = OpenSSL::HMAC.hexdigest("SHA256", raw_secret, body)
      [VERSION, body, sig].join(".")
    end

    def self.verify(token)
      raw_secret = secret
      return nil if raw_secret.blank?

      parts = token.to_s.split(".")
      return nil if parts.length != 3 || parts[0] != VERSION

      body = parts[1]
      given = parts[2]
      expected = OpenSSL::HMAC.hexdigest("SHA256", raw_secret, body)
      return nil if given.bytesize != expected.bytesize
      return nil unless ActiveSupport::SecurityUtils.secure_compare(given, expected)

      payload = JSON.parse(Base64.urlsafe_decode64(body))
      exp = payload["exp"].to_i
      now = Time.current.to_i
      iat = payload["iat"].to_i
      return nil if exp <= now
      return nil if exp > now + SANITY_MAX_TTL
      return nil if iat <= 0 || iat > now + 60 || iat > exp

      payload
    rescue StandardError
      nil
    end
  end
end
