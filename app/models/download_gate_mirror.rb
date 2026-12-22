# frozen_string_literal: true

class DownloadGateMirror < ActiveRecord::Base
  self.table_name = "download_gate_mirrors"

  PROVIDERS = %w[baidu quark aliyun lanzou pan123 google mega onedrive other].freeze
  STATUSES = %w[active expired revoked].freeze

  belongs_to :resource, class_name: "DownloadGateResource"

  validates :provider, inclusion: { in: PROVIDERS }
  validates :status, inclusion: { in: STATUSES }
  validate :url_must_be_http

  scope :usable,
        -> {
          where(status: "active").where(
            "expires_at IS NULL OR expires_at > ?",
            Time.current,
          ).order(:position)
        }

  scope :expiring_within,
        ->(days) {
          where(status: "active")
            .where.not(expires_at: nil)
            .where(expires_at: ...(days.to_i.days.from_now))
        }

  def url
    DiscourseDownloadGate::Cipher.decrypt(url_encrypted)
  end

  def code
    DiscourseDownloadGate::Cipher.decrypt(code_encrypted)
  end

  def usable?
    status == "active" && (expires_at.nil? || expires_at > Time.current)
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  private

  def url_must_be_http
    value = DiscourseDownloadGate::Cipher.decrypt(url_encrypted)
    return if value.blank?
    return if value.start_with?("https://", "http://")

    errors.add(:url_encrypted, :invalid)
  end
end
