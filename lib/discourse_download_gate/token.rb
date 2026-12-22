# frozen_string_literal: true

module DiscourseDownloadGate
  class Token
    VERSION = "v1"
    SANITY_MAX_TTL = 3600

    def self.secret
      SiteSetting.download_gate_secret.presence || Rails.application.secret_key_base
    end

    def self.sign(payload)
      body = Base64.urlsafe_encode64(JSON.generate(payload), padding: false)
      sig = OpenSSL::HMAC.hexdigest("SHA256", secret, body)[0, 32]
      [VERSION, body, sig].join(".")
    end

    def self.verify(token)
      parts = token.to_s.split(".")
      return nil if parts.length != 3 || parts[0] != VERSION

      body = parts[1]
      given = parts[2]
      expected = OpenSSL::HMAC.hexdigest("SHA256", secret, body)[0, 32]
      return nil if given.bytesize != expected.bytesize
      return nil unless ActiveSupport::SecurityUtils.secure_compare(given, expected)

      payload = JSON.parse(Base64.urlsafe_decode64(body))
      exp = payload["exp"].to_i
      return nil if exp <= Time.current.to_i
      return nil if exp > Time.current.to_i + SANITY_MAX_TTL

      payload
    rescue StandardError
      nil
    end
  end
end
