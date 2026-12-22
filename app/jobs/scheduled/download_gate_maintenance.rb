# frozen_string_literal: true

module Jobs
  class DownloadGateMaintenance < ::Jobs::Scheduled
    every 1.hour

    def execute(_args)
      DownloadGateMirror
        .where(status: "active")
        .where("expires_at IS NOT NULL AND expires_at <= ?", Time.current)
        .update_all(status: "expired", updated_at: Time.current)
    end
  end
end
