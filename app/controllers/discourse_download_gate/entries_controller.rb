# frozen_string_literal: true

module DiscourseDownloadGate
  class EntriesController < BaseController
    skip_before_action :check_xhr
    skip_before_action :ensure_download_login
    skip_before_action :ensure_same_origin

    def show
      if SiteSetting.download_gate_require_login && current_user.nil?
        return render plain: I18n.t("download_gate.errors.login_required"), status: :forbidden
      end

      code = params[:code].to_s
      wp_id = code.present? ? Discourse.redis.getdel("dlg:ticket:#{code}") : nil

      if wp_id.blank?
        return render plain: I18n.t("download_gate.errors.invalid_code"), status: :gone
      end

      resource = DownloadGateResource.active.find_by(wp_post_id: wp_id.to_i)
      return render plain: I18n.t("download_gate.errors.resource_unavailable"), status: :not_found if resource.nil?

      topic = pick_topic(resource)
      return render plain: I18n.t("download_gate.errors.no_landing_topic"), status: :not_found if topic.nil?

      set_download_hint_cookie(topic.id)
      sid = session_id

      unless sid.present? &&
               DiscourseDownloadGate::SessionStore.grant(sid, resource.resource_key, topic.id)
        sid =
          DiscourseDownloadGate::SessionStore.create(
            resource.resource_key,
            landing_topic_id: topic.id,
          )
        expires_at = SiteSetting.download_gate_session_ttl_minutes.to_i.minutes.from_now
        secure_cookie = request.ssl? || SiteSetting.force_https

        cookies.encrypted[:dlg_sid] = {
          value: sid,
          httponly: true,
          secure: secure_cookie,
          same_site: :lax,
          expires: expires_at,
        }
        cookies[:_bypass_cache] = {
          value: "1",
          httponly: true,
          secure: secure_cookie,
          same_site: :lax,
          expires: expires_at,
        }
      end

      response.set_header("Referrer-Policy", "no-referrer")
      redirect_to "/t/#{topic.slug}/#{topic.id}"
    end

    private

    def landing_topic_ids
      setting = SiteSetting.download_gate_landing_topics
      values =
        if setting.is_a?(Array)
          setting
        else
          raw = setting.to_s.strip
          raw.start_with?("[") ? JSON.parse(raw) : raw.split(",")
        end

      Array(values).map(&:to_i).select { |value| value > 0 }
    rescue StandardError
      []
    end

    def pick_topic(resource)
      candidates = []
      candidates << Topic.find_by(id: resource.topic_id) if resource.topic_id.present?
      landing_topic_ids.shuffle.each { |id| candidates << Topic.find_by(id: id) }

      fallback_id = SiteSetting.download_gate_fallback_topic_id.to_i
      candidates << Topic.find_by(id: fallback_id) if fallback_id > 0

      candidates.compact.find { |topic| usable_topic?(topic) } || fallback_public_topic
    end

    def fallback_public_topic
      Topic
        .visible
        .where(archetype: "regular")
        .order(updated_at: :desc)
        .limit(50)
        .find { |topic| usable_topic?(topic) }
    end

    def usable_topic?(topic)
      return false if topic.nil?
      return false if topic.deleted_at.present?
      return false if topic.visible == false
      return false if topic.archetype != "regular"
      return false if topic.category&.read_restricted?
      return false unless Guardian.new.can_see?(topic)

      topic.posts.exists?
    end
  end
end
