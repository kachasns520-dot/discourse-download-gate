# frozen_string_literal: true

RSpec.describe "Download gate" do
  fab!(:topic)
  fab!(:other_topic, :topic)

  let(:resource) do
    DownloadGateResource.create!(
      resource_key: "ive-after-like-4k",
      topic_id: topic.id,
      title: "IVE 4K 图包",
    )
  end

  let(:other_resource) do
    DownloadGateResource.create!(
      resource_key: "newjeans-ditto-4k",
      topic_id: other_topic.id,
      title: "NewJeans 4K",
    )
  end

  let(:mirror) do
    DownloadGateMirror.create!(
      resource_id: resource.id,
      provider: "baidu",
      label: "百度网盘",
      url_encrypted: DiscourseDownloadGate::Cipher.encrypt("https://pan.baidu.com/s/1abc"),
      code_encrypted: DiscourseDownloadGate::Cipher.encrypt("abcd"),
      position: 0,
    )
  end

  def post_json(path, params: {})
    post path,
         params: params,
         headers: {
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
         }
  end

  def token_for(key, ttl: 300)
    DiscourseDownloadGate::Token.sign(
      "r" => key,
      "exp" => (Time.current + ttl).to_i,
      "iat" => Time.current.to_i,
      "jti" => SecureRandom.hex(12),
    )
  end

  before do
    SiteSetting.download_gate_secret = "c" * 64
    SiteSetting.download_gate_enabled = true
    resource
    other_resource
    mirror
  end

  it "returns nothing for a direct visit" do
    post_json "/dl/v1/status", params: { topic_id: topic.id }
    expect(response.status).to eq(200)
    expect(response.parsed_body["items"]).to eq([])
  end

  it "grants access with a valid token and shows the button for that topic only" do
    post_json "/dl/v1/claim", params: { token: token_for(resource.resource_key) }
    expect(response.status).to eq(200)
    expect(response.parsed_body["ok"]).to eq(true)

    post_json "/dl/v1/status", params: { topic_id: topic.id }
    items = response.parsed_body["items"]
    expect(items.length).to eq(1)
    expect(items.first["resource_key"]).to eq(resource.resource_key)

    post_json "/dl/v1/status", params: { topic_id: other_topic.id }
    expect(response.parsed_body["items"]).to eq([])
  end

  it "rejects a replayed token" do
    token = token_for(resource.resource_key)
    post_json "/dl/v1/claim", params: { token: token }
    expect(response.status).to eq(200)

    post_json "/dl/v1/claim", params: { token: token }
    expect(response.status).to eq(403)
    expect(response.parsed_body["error"]).to eq("replayed")
  end

  it "rejects an expired token" do
    post_json "/dl/v1/claim", params: { token: token_for(resource.resource_key, ttl: -10) }
    expect(response.status).to eq(403)
  end

  it "does not reveal a link without a grant" do
    post_json "/dl/v1/reveal", params: { resource_key: resource.resource_key }
    expect(response.status).to eq(403)
  end

  it "reveals mirrors after a grant" do
    post_json "/dl/v1/claim", params: { token: token_for(resource.resource_key) }
    post_json "/dl/v1/reveal", params: { resource_key: resource.resource_key }

    expect(response.status).to eq(200)
    mirrors = response.parsed_body["mirrors"]
    expect(mirrors.length).to eq(1)
    expect(mirrors.first["url"]).to eq("https://pan.baidu.com/s/1abc")
    expect(mirrors.first["code"]).to eq("abcd")
  end

  it "hides mirrors whose expiry has passed" do
    mirror.update!(expires_at: 1.day.ago)
    post_json "/dl/v1/claim", params: { token: token_for(resource.resource_key) }
    post_json "/dl/v1/reveal", params: { resource_key: resource.resource_key }
    expect(response.parsed_body["mirrors"]).to eq([])
  end
end
