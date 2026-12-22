# frozen_string_literal: true

module DiscourseDownloadGate
  module Admin
    class BaseController < ::ApplicationController
      requires_plugin DiscourseDownloadGate::PLUGIN_NAME

      before_action :ensure_enabled
      before_action :ensure_admin

      private

      def ensure_enabled
        raise Discourse::NotFound unless SiteSetting.download_gate_enabled
      end

      def ensure_admin
        raise Discourse::InvalidAccess unless current_user&.admin?
      end
    end
  end
end
