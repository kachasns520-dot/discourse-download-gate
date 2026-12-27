# frozen_string_literal: true

module DiscourseDownloadGate
  class MissingSecret < StandardError; end

  module Secret
    MIN_LENGTH = 32

    def self.raw
      value =
        ENV["DISCOURSE_DOWNLOAD_GATE_SECRET"].presence ||
          SiteSetting.download_gate_secret.presence
      return nil if value.blank? || value.to_s.length < MIN_LENGTH

      value.to_s
    end

    def self.raw!
      raw || raise(MissingSecret, "download_gate_secret is missing or too short")
    end

    def self.available?
      raw.present?
    end

    def self.hmac_secret
      raw
    end

    def self.encryption_key
      OpenSSL::Digest::SHA256.digest(raw!)[0, 32]
    end
  end
end
