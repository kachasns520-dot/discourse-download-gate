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

# == Schema Information
#
# Table name: download_gate_mirrors
#
#  id                :bigint           not null, primary key
#  code_encrypted    :text
#  expires_at        :datetime
#  label             :string
#  last_check_status :string
#  last_checked_at   :datetime
#  position          :integer          default(0), not null
#  provider          :string           not null
#  status            :string           default("active"), not null
#  url_encrypted     :text
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  resource_id       :integer          not null
#
# Indexes
#
#  index_download_gate_mirrors_on_expires_at   (expires_at)
#  index_download_gate_mirrors_on_resource_id  (resource_id)
#  index_download_gate_mirrors_on_status       (status)
#
