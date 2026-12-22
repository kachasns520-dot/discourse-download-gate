# frozen_string_literal: true

module DiscourseDownloadGate
  class EntriesController < BaseController
    skip_before_action :check_xhr
    skip_before_action :ensure_same_origin

    def show
      code = params[:code].to_s
      wp_id = Discourse.redis.getdel("dlg:ticket:#{code}")

      if wp_id.blank?
        return render plain: "链接无效或已过期，请回到下载页重新点击。", status: :gone
      end

      resource = DownloadGateResource.active.find_by(wp_post_id: wp_id.to_i)
      return render plain: "资源暂不可用。", status: :not_found if resource.nil?

      topic = pick_topic(resource)
      return render plain: "没有可用的落地帖子。", status: :not_found if topic.nil?

      sid = session_id

      unless sid.present? &&
               DiscourseDownloadGate::SessionStore.grant(sid, resource.resource_key, topic.id)
        sid =
          DiscourseDownloadGate::SessionStore.create(
            resource.resource_key,
            landing_topic_id: topic.id,
          )
        expires_at = SiteSetting.download_gate_session_ttl_minutes.to_i.minutes.from_now

        cookies.encrypted[:dlg_sid] = {
          value: sid,
          httponly: true,
          secure: request.ssl?,
          same_site: :lax,
          expires: expires_at,
        }
        cookies[:_bypass_cache] = {
          value: "1",
          httponly: true,
          same_site: :lax,
          expires: expires_at,
        }
      end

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
      if resource.topic_id.present?
        topic = Topic.find_by(id: resource.topic_id)
        return topic if usable_topic?(topic)
      end

      ids = landing_topic_ids
      return nil if ids.empty?

      ids.shuffle.each do |id|
        topic = Topic.find_by(id: id)
        return topic if usable_topic?(topic)
      end

      nil
    end

    def usable_topic?(topic)
      return false if topic.nil?
      return false if topic.archetype != "regular"
      return false if topic.category&.read_restricted?
      return false unless Guardian.new.can_see?(topic)

      topic.posts.exists?
    end
  end
end
