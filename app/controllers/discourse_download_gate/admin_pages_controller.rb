# frozen_string_literal: true

module DiscourseDownloadGate
  class AdminPagesController < ::Admin::AdminController
    requires_plugin DiscourseDownloadGate::PLUGIN_NAME

    def show
      respond_to do |format|
        format.html { render body: nil }
        format.json { render json: { success: true } }
      end
    end
  end
end
