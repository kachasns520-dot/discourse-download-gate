# frozen_string_literal: true

class DownloadGateEvent < ActiveRecord::Base
  self.table_name = "download_gate_events"

  scope :recent, -> { order(created_at: :desc) }
end

# == Schema Information
#
# Table name: download_gate_events
#
#  id           :bigint           not null, primary key
#  ip_hash      :string
#  kind         :string           not null
#  session_hash :string
#  ua_hash      :string
#  created_at   :datetime         not null
#  mirror_id    :integer
#  resource_id  :integer
#  topic_id     :integer
#  user_id      :integer
#
# Indexes
#
#  index_download_gate_events_on_created_at   (created_at)
#  index_download_gate_events_on_kind         (kind)
#  index_download_gate_events_on_resource_id  (resource_id)
#
