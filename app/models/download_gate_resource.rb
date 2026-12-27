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

# == Schema Information
#
# Table name: download_gate_resources
#
#  id            :bigint           not null, primary key
#  file_name     :string
#  note          :text
#  resource_key  :string           not null
#  status        :string           default("active"), not null
#  title         :string
#  wp_url        :string
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  created_by_id :integer
#  topic_id      :integer
#  updated_by_id :integer
#  wp_post_id    :integer
#
# Indexes
#
#  index_download_gate_resources_on_resource_key  (resource_key) UNIQUE
#  index_download_gate_resources_on_status        (status)
#  index_download_gate_resources_on_topic_id      (topic_id)
#  index_download_gate_resources_on_wp_post_id    (wp_post_id) UNIQUE
#
