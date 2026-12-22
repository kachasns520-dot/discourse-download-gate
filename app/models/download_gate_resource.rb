# frozen_string_literal: true

class DownloadGateResource < ActiveRecord::Base
  self.table_name = "download_gate_resources"

  KEY_FORMAT = /\A[a-z0-9][a-z0-9\-_]{1,79}\z/
  STATUSES = %w[active paused archived].freeze

  has_many :mirrors,
           -> { order(:position) },
           class_name: "DownloadGateMirror",
           foreign_key: :resource_id,
           dependent: :destroy

  belongs_to :topic, optional: true

  validates :resource_key, presence: true, uniqueness: true, format: { with: KEY_FORMAT }
  validates :status, inclusion: { in: STATUSES }
  validate :topic_must_exist

  scope :active, -> { where(status: "active") }

  def self.by_key(key)
    find_by(resource_key: key.to_s)
  end

  def usable_mirrors
    mirrors.select(&:usable?)
  end

  private

  def topic_must_exist
    return if topic_id.blank?
    errors.add(:topic_id, :invalid) unless Topic.exists?(id: topic_id)
  end
end
