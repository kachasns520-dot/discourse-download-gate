# frozen_string_literal: true

RSpec.describe "Download gate sync" do
  fab!(:topic)
  fab!(:first_post) { Fabricate(:post, topic: topic) }

  before do
    SiteSetting.download_gate_secret = "d" * 64
    SiteSetting.download_gate_enabled = true
    SiteSetting.download_gate_landing_topics = topic.id.to_s
  end

  def sign(body)
    OpenSSL::HMAC.hexdigest("SHA256", SiteSetting.download_gate_secret, body)
  end

  def post_signed(path, body)
    post path,
         params: body,
         headers: {
           "Content-Type" => "application/json",
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
           "X-DLG-Signature" => sign(body),
         }
  end

  let(:sync_body) do
    JSON.generate(
      wp_post_id: 7244,
      wp_url: "https://example.com/7244.html",
      wp_title: "测试下载",
      file_name: "test.zip",
      download_url: "https://pan.baidu.com/s/1abc",
      code: "ab12",
      expires_at: "2027-01-31",
    )
  end

  it "creates a resource and its mirror" do
    post_signed "/dl/sync", sync_body
    expect(response.status).to eq(200)

    resource = DownloadGateResource.find_by(wp_post_id: 7244)
    expect(resource.resource_key).to eq("wp-7244")
    expect(resource.file_name).to eq("test.zip")
    expect(resource.mirrors.first.url).to eq("https://pan.baidu.com/s/1abc")
    expect(resource.mirrors.first.expires_at).to be_present
  end

  it "rejects a bad signature" do
    post "/dl/sync",
         params: sync_body,
         headers: {
           "Content-Type" => "application/json",
           "Accept" => "application/json",
           "X-Requested-With" => "XMLHttpRequest",
           "X-DLG-Signature" => "bad",
         }

    expect(response.status).to eq(403)
    expect(DownloadGateResource.count).to eq(0)
  end

  it "mints a ticket and consumes it once" do
    post_signed "/dl/sync", sync_body
    ticket_body = JSON.generate(wp_post_id: 7244)
    post_signed "/dl/ticket", ticket_body

    expect(response.status).to eq(200)
    code = response.parsed_body["code"]
    expect(code).to be_present

    get "/dl/e/#{code}"
    expect(response.status).to eq(302)
    expect(response.location).to include("/t/")

    get "/dl/e/#{code}"
    expect(response.status).to eq(410)
  end

  it "rejects a ticket for an unknown post" do
    ticket_body = JSON.generate(wp_post_id: 999999)
    post_signed "/dl/ticket", ticket_body
    expect(response.status).to eq(404)
  end
end
