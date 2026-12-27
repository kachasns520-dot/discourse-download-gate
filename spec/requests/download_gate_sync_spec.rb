# frozen_string_literal: true

RSpec.describe "Download gate sync" do
  fab!(:topic)
  fab!(:first_post) { Fabricate(:post, topic: topic) }

  before do
    SiteSetting.download_gate_secret = "d" * 64
    SiteSetting.download_gate_enabled = true
    SiteSetting.download_gate_landing_topics = topic.id.to_s
  end

  def sign(path, body)
    canonical = ["POST", path, "", body].join("\n")
    OpenSSL::HMAC.hexdigest("SHA256", SiteSetting.download_gate_secret, canonical)
  end

  def post_signed(path, body)
    post path,
         params: body,
         headers: {
           "Content-Type" => "application/json",
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
           "X-DLG-Signature" => sign(path, body),
         }
  end

  def sync_payload(overrides = {})
    {
      wp_post_id: 7244,
      wp_url: "https://example.com/7244.html",
      wp_title: "测试下载",
      file_name: "test.zip",
      download_url: "https://pan.baidu.com/s/1abc",
      code: "ab12",
      expires_at: "2027-01-31",
      ts: Time.current.to_i,
      nonce: SecureRandom.hex(8),
    }.merge(overrides)
  end

  def ticket_payload(overrides = {})
    { wp_post_id: 7244, ts: Time.current.to_i, nonce: SecureRandom.hex(8) }.merge(overrides)
  end

  it "creates a resource and its mirror" do
    post_signed "/dl/sync", JSON.generate(sync_payload)
    expect(response.status).to eq(200)

    resource = DownloadGateResource.find_by(wp_post_id: 7244)
    expect(resource.resource_key).to eq("wp-7244")
    expect(resource.file_name).to eq("test.zip")
    expect(resource.mirrors.first.url).to eq("https://pan.baidu.com/s/1abc")
    expect(resource.mirrors.first.expires_at).to be_present
  end

  it "rejects a bad signature" do
    body = JSON.generate(sync_payload)
    post "/dl/sync",
         params: body,
         headers: {
           "Content-Type" => "application/json",
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
           "X-DLG-Signature" => "bad",
         }

    expect(response.status).to eq(403)
    expect(DownloadGateResource.count).to eq(0)
  end

  it "rejects a replayed sync request" do
    body = JSON.generate(sync_payload)

    post_signed "/dl/sync", body
    expect(response.status).to eq(200)

    post_signed "/dl/sync", body
    expect(response.status).to eq(401)
  end

  it "rejects a sync request with an old timestamp" do
    body = JSON.generate(sync_payload(ts: Time.current.to_i - 600))
    post_signed "/dl/sync", body
    expect(response.status).to eq(401)
  end

  it "rejects a sync request without a nonce" do
    payload = sync_payload
    payload.delete(:nonce)
    post_signed "/dl/sync", JSON.generate(payload)
    expect(response.status).to eq(401)
  end

  it "creates multiple mirrors from a mirrors array" do
    payload = sync_payload.merge(
      mirrors: [
        { provider: "quark", url: "https://pan.quark.cn/s/q", code: "q1" },
        { provider: "aliyun", url: "https://www.aliyundrive.com/s/a", code: "a1" },
      ],
    )

    post_signed "/dl/sync", JSON.generate(payload)
    expect(response.status).to eq(200)

    resource = DownloadGateResource.find_by(wp_post_id: 7244)
    expect(resource.mirrors.count).to eq(2)
    expect(resource.mirrors.map(&:provider)).to contain_exactly("quark", "aliyun")
  end

  it "keeps a paused resource paused on sync" do
    DownloadGateResource.create!(
      wp_post_id: 7244,
      resource_key: "wp-7244",
      status: "paused",
    )

    post_signed "/dl/sync", JSON.generate(sync_payload)
    expect(response.status).to eq(200)
    expect(DownloadGateResource.find_by(wp_post_id: 7244).status).to eq("paused")
  end

  it "mints a ticket and consumes it once" do
    post_signed "/dl/sync", JSON.generate(sync_payload)
    post_signed "/dl/ticket", JSON.generate(ticket_payload)

    expect(response.status).to eq(200)
    code = response.parsed_body["code"]
    expect(code).to be_present

    get "/dl/e/#{code}"
    expect(response.status).to eq(302)
    expect(response.location).to include("/t/")

    get "/dl/e/#{code}"
    expect(response.status).to eq(410)
  end

  it "rejects a replayed ticket request" do
    post_signed "/dl/sync", JSON.generate(sync_payload)
    body = JSON.generate(ticket_payload)

    post_signed "/dl/ticket", body
    expect(response.status).to eq(200)

    post_signed "/dl/ticket", body
    expect(response.status).to eq(401)
  end

  it "rejects a ticket for an unknown post" do
    post_signed "/dl/ticket", JSON.generate(ticket_payload(wp_post_id: 999999))
    expect(response.status).to eq(404)
  end

  it "skips a topic in a private category and falls back to the public pool" do
    private_category = Fabricate(:category, read_restricted: true)
    private_topic = Fabricate(:topic, category: private_category)
    Fabricate(:post, topic: private_topic)

    public_topic = Fabricate(:topic)
    Fabricate(:post, topic: public_topic)
    SiteSetting.download_gate_landing_topics = public_topic.id.to_s

    resource = DownloadGateResource.create!(
      wp_post_id: 7244,
      resource_key: "wp-7244",
      title: "私密落地测试",
      file_name: "p.zip",
      status: "active",
      topic_id: private_topic.id,
    )
    resource.mirrors.create!(
      provider: "baidu",
      label: "p.zip",
      url_encrypted: DiscourseDownloadGate::Cipher.encrypt("https://pan.baidu.com/s/1P"),
      status: "active",
    )

    post_signed "/dl/ticket", JSON.generate(ticket_payload)
    code = response.parsed_body["code"]

    get "/dl/e/#{code}"
    expect(response.status).to eq(302)
    expect(response.location).to include("/t/#{public_topic.slug}/#{public_topic.id}")
  end
end
