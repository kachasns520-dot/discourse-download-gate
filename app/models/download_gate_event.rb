# frozen_string_literal: true

class DownloadGateEvent < ActiveRecord::Base
  self.table_name = "download_gate_events"

  scope :recent, -> { order(created_at: :desc) }
end
