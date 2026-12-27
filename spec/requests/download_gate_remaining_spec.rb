# frozen_string_literal: true

RSpec.describe "Download gate remaining behaviors" do
  fab!(:topic)
  fab!(:first_post) { Fabricate(:post, topic: topic) }

  before do
    SiteSetting.download_gate_secret = "e" * 64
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

  def ticket_payload(wp_id)
    { wp_post_id: wp_id, ts: Time.current.to_i, nonce: SecureRandom.hex(8) }
  end

  def sync_payload(overrides = {})
    {
      wp_post_id: 8100,
      wp_url: "https://example.com/8100.html",
      wp_title: "剩余场景",
      file_name: "rest.zip",
      download_url: "https://pan.baidu.com/s/1rest",
      code: "rs",
      ts: Time.current.to_i,
      nonce: SecureRandom.hex(8),
    }.merge(overrides)
  end

  def grant_entry(wp_id)
    post_signed "/dl/ticket", JSON.generate(ticket_payload(wp_id))
    code = response.parsed_body["code"]
    expect(code).to be_present

    get "/dl/e/#{code}"
    expect(response.status).to eq(302)
  end

  def status_items(topic_id)
    post "/dl/v1/status",
         params: {
           topic_id: topic_id,
         },
         headers: {
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
         }
    response.parsed_body["items"]
  end

  def create_resource(wp_id, topic_id, expires_at: nil)
    resource = DownloadGateResource.create!(
      wp_post_id: wp_id,
      resource_key: "wp-#{wp_id}",
      title: "R#{wp_id}",
      file_name: "f#{wp_id}.zip",
      status: "active",
      topic_id: topic_id,
    )
    resource.mirrors.create!(
      provider: "baidu",
      label: "f#{wp_id}.zip",
      url_encrypted: DiscourseDownloadGate::Cipher.encrypt("https://pan.baidu.com/s/1#{wp_id}"),
      expires_at: expires_at,
      position: 0,
      status: "active",
    )
    resource
  end

  it "hides a resource whose only mirror has expired" do
    create_resource(8100, topic.id, expires_at: 1.day.ago)
    grant_entry(8100)

    expect(status_items(topic.id)).to eq([])
  end

  it "clears the landing topic when the payload sends an empty topic" do
    post_signed "/dl/sync", JSON.generate(sync_payload(topic: "https://b.com/t/x/#{topic.id}"))
    expect(DownloadGateResource.find_by(wp_post_id: 8100).topic_id).to eq(topic.id)

    post_signed "/dl/sync", JSON.generate(sync_payload(topic: ""))
    expect(DownloadGateResource.find_by(wp_post_id: 8100).topic_id).to be_nil
  end

  it "keeps two landing topics in the same browser session" do
    topic_a = Fabricate(:topic)
    Fabricate(:post, topic: topic_a)
    topic_b = Fabricate(:topic)
    Fabricate(:post, topic: topic_b)

    create_resource(8101, topic_a.id)
    create_resource(8102, topic_b.id)

    grant_entry(8101)
    grant_entry(8102)

    expect(status_items(topic_a.id).map { |item| item["resource_key"] }).to eq(["wp-8101"])
    expect(status_items(topic_b.id).map { |item| item["resource_key"] }).to eq(["wp-8102"])
  end

  it "rate limits reveals per resource" do
    SiteSetting.download_gate_max_reveals_per_resource_hour = 1
    create_resource(8103, topic.id)
    grant_entry(8103)

    post "/dl/v1/reveal",
         params: {
           resource_key: "wp-8103",
         },
         headers: {
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
         }
    expect(response.status).to eq(200)

    post "/dl/v1/reveal",
         params: {
           resource_key: "wp-8103",
         },
         headers: {
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
         }
    expect(response.status).to eq(429)
  end
end
