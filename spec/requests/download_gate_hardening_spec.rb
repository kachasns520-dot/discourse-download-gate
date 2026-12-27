# frozen_string_literal: true

RSpec.describe "Download gate hardening" do
  fab!(:topic)
  fab!(:first_post) { Fabricate(:post, topic: topic) }

  before do
    SiteSetting.download_gate_secret = "h" * 64
    SiteSetting.download_gate_enabled = true
    SiteSetting.download_gate_landing_topics = ""
  end

  def sign(path, body, secret = SiteSetting.download_gate_secret)
    canonical = ["POST", path, "", body].join("\n")
    OpenSSL::HMAC.hexdigest("SHA256", secret, canonical)
  end

  def post_signed(path, body, secret: SiteSetting.download_gate_secret)
    post path,
         params: body,
         headers: {
           "Content-Type" => "application/json",
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
           "X-DLG-Signature" => sign(path, body, secret),
         }
  end

  def sync_payload(overrides = {})
    {
      wp_post_id: 9200,
      wp_url: "https://example.com/9200.html",
      wp_title: "hardening",
      file_name: "hardening.zip",
      download_url: "https://pan.baidu.com/s/hardening",
      code: "h1",
      ts: Time.current.to_i,
      nonce: SecureRandom.hex(8),
    }.merge(overrides)
  end

  def ticket_payload(wp_id = 9200, overrides = {})
    { wp_post_id: wp_id, ts: Time.current.to_i, nonce: SecureRandom.hex(8) }.merge(overrides)
  end

  def post_json(path, params)
    post path,
         params: params,
         headers: {
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
         }
  end

  def create_resource(wp_id = 9200, topic_id: topic.id)
    resource =
      DownloadGateResource.create!(
        wp_post_id: wp_id,
        resource_key: "wp-#{wp_id}",
        title: "Hardening",
        file_name: "hardening.zip",
        status: "active",
        topic_id: topic_id,
      )
    resource.mirrors.create!(
      provider: "baidu",
      label: "hardening.zip",
      url_encrypted: DiscourseDownloadGate::Cipher.encrypt("https://pan.baidu.com/s/hardening"),
      code_encrypted: DiscourseDownloadGate::Cipher.encrypt("h1"),
      position: 0,
      status: "active",
    )
    resource
  end

  def grant_context(resource)
    post_signed "/dl/ticket", JSON.generate(ticket_payload(resource.wp_post_id))
    code = response.parsed_body["code"]
    expect(code).to be_present
    get "/dl/e/#{code}"
    expect(response.status).to eq(302)
  end

  it "rejects HMAC requests when the shared secret is blank" do
    SiteSetting.download_gate_secret = ""
    body = JSON.generate(sync_payload)

    post "/dl/sync",
         params: body,
         headers: {
           "Content-Type" => "application/json",
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
           "X-DLG-Signature" => sign("/dl/sync", body, ""),
         }

    expect(response.status).to eq(403)
    expect(DownloadGateResource.count).to eq(0)
  end

  it "rejects a signed body replayed against another endpoint" do
    body = JSON.generate(ticket_payload)
    post "/dl/sync",
         params: body,
         headers: {
           "Content-Type" => "application/json",
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
           "X-DLG-Signature" => sign("/dl/ticket", body),
         }

    expect(response.status).to eq(403)
  end

  it "enforces require_login on entry, status, and reveal" do
    SiteSetting.download_gate_require_login = true
    resource = create_resource

    post_signed "/dl/ticket", JSON.generate(ticket_payload)
    code = response.parsed_body["code"]
    get "/dl/e/#{code}"
    expect(response.status).to eq(403)

    post_json "/dl/v1/status", topic_id: topic.id
    expect(response.status).to eq(403)

    post_json "/dl/v1/reveal", resource_key: resource.resource_key
    expect(response.status).to eq(403)
  ensure
    SiteSetting.download_gate_require_login = false
  end

  it "accepts a sync with an invalid topic and clears the binding" do
    post_signed "/dl/sync", JSON.generate(sync_payload(topic: "999999999"))
    expect(response.status).to eq(200)

    resource = DownloadGateResource.find_by(wp_post_id: 9200)
    expect(resource).to be_present
    expect(resource.topic_id).to be_nil
  end

  it "keeps existing mirrors when a sync has no mirror payload" do
    post_signed "/dl/sync", JSON.generate(sync_payload)
    expect(response.status).to eq(200)

    body = JSON.generate(sync_payload.except(:download_url, :code))
    post_signed "/dl/sync", body
    expect(response.status).to eq(200)
    expect(DownloadGateResource.find_by(wp_post_id: 9200).mirrors.count).to eq(1)
  end

  it "falls back to a visible public topic when the landing pool is invalid" do
    SiteSetting.download_gate_landing_topics = "999999999"
    resource = create_resource
    resource.update_column(:topic_id, nil)
    grant_context(resource)

    expect(response.location).to include("/t/#{topic.slug}/#{topic.id}")
  end

  it "returns a neutral button label instead of the file name" do
    resource = create_resource
    grant_context(resource)
    post_json "/dl/v1/status", topic_id: topic.id

    item = response.parsed_body["items"].first
    expect(item["label"]).not_to eq(resource.file_name)
    expect(item["label"]).to be_present
    expect(item["file_name"]).to eq(resource.file_name)
  end
end
