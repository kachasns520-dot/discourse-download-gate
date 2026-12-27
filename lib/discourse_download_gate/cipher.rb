# frozen_string_literal: true

module DiscourseDownloadGate
  module Cipher
    def self.key
      DiscourseDownloadGate::Secret.encryption_key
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
