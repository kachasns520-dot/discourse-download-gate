# frozen_string_literal: true

module DiscourseDownloadGate
  module Cipher
    def self.key
      raw = SiteSetting.download_gate_secret.presence || Rails.application.secret_key_base
      OpenSSL::Digest::SHA256.digest(raw)[0, 32]
    end

    def self.encryptor
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm")
    end

    def self.encrypt(value)
      value.blank? ? nil : encryptor.encrypt_and_sign(value.to_s)
    end

    def self.decrypt(value)
      value.blank? ? nil : encryptor.decrypt_and_verify(value)
    rescue StandardError
      nil
    end
  end
end
