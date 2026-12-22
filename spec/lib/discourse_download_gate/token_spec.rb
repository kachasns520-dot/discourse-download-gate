# frozen_string_literal: true

RSpec.describe DiscourseDownloadGate::Token do
  before { SiteSetting.download_gate_secret = "a" * 64 }

  def payload(overrides = {})
    {
      "r" => "ive-after-like-4k",
      "exp" => (Time.current + 300).to_i,
      "iat" => Time.current.to_i,
      "jti" => SecureRandom.hex(12),
    }.merge(overrides)
  end

  it "verifies a freshly signed token" do
    token = described_class.sign(payload)
    expect(described_class.verify(token)["r"]).to eq("ive-after-like-4k")
  end

  it "rejects a tampered token" do
    token = described_class.sign(payload)
    expect(described_class.verify(token + "0")).to be_nil
  end

  it "rejects an expired token" do
    token = described_class.sign(payload("exp" => (Time.current - 5).to_i))
    expect(described_class.verify(token)).to be_nil
  end

  it "rejects a token signed with another secret" do
    token = described_class.sign(payload)
    SiteSetting.download_gate_secret = "b" * 64
    expect(described_class.verify(token)).to be_nil
  end
end
