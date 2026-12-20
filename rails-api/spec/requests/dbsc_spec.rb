require "rails_helper"

RSpec.describe "DBSC", type: :request do
  let(:key) { OpenSSL::PKey::EC.generate("prime256v1") }
  let(:public_jwk) { JWT::JWK.new(key).export }
  let(:cookie_name) { "__Host-dbsc-session" }

  def login
    post "/dbsc/login"
    expect(response).to have_http_status(:ok)
    registration = response.headers.fetch("Secure-Session-Registration")
    expect(registration).to include('path="/dbsc/register"', "ES256")
    registration.match(/challenge="([^"]+)"/)[1]
  end

  def register(challenge)
    token = JWT.encode({ jti: challenge }, key, "ES256", { typ: "dbsc+jwt", jwk: public_jwk })
    post "/dbsc/register", headers: { "Secure-Session-Response" => token }
  end

  def refresh(id, token = nil)
    headers = { "Sec-Secure-Session-Id" => id }
    headers["Secure-Session-Response"] = token if token
    post "/dbsc/refresh", headers: headers
  end

  it "登録時に更新先と短命 Cookie を返す" do
    register(login)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include(
      "session_identifier" => a_string_matching(/.+/),
      "refresh_url" => "/dbsc/refresh",
      "scope" => { "origin" => "https://localhost:9443", "include_site" => false },
      "credentials" => [a_hash_including("type" => "cookie", "name" => cookie_name)]
    )
    expect(response.headers["Set-Cookie"]).to include("#{cookie_name}=", "expires=", "secure", "httponly")
  end

  it "登録時に異なるチャレンジを拒否する" do
    login
    register("wrong")
    expect(response).to have_http_status(:bad_request)
    expect(response.headers["Set-Cookie"]).to be_nil
  end

  it "未知のセッションには更新用チャレンジを発行しない" do
    refresh("unknown")
    expect(response).to have_http_status(:forbidden)
    expect(response.headers["Secure-Session-Challenge"]).to be_nil
  end

  context "登録後の更新" do
    before do
      register(login)
      @id = response.parsed_body.fetch("session_identifier")
      refresh(@id)
      expect(response).to have_http_status(:forbidden)
      header = response.headers.fetch("Secure-Session-Challenge")
      expect(header).to end_with(%(;id="#{@id}"))
      @challenge = header.match(/^"([^"]+)"/)[1]
    end

    it "登録鍵での署名で Cookie を更新し、同じ署名の再送を拒否する" do
      previous = cookies[cookie_name]
      expect(previous).to be_present
      token = JWT.encode({ jti: @challenge }, key, "ES256", { typ: "dbsc+jwt" })
      refresh(@id, token)
      expect(response).to have_http_status(:ok)
      expect(cookies[cookie_name]).to be_present
      expect(cookies[cookie_name]).not_to eq(previous)

      refresh(@id, token)
      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Set-Cookie"]).to be_nil
    end

    it "登録鍵で署名してもチャレンジが異なれば拒否する" do
      refresh(@id, JWT.encode({ jti: "wrong" }, key, "ES256", { typ: "dbsc+jwt" }))
      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Set-Cookie"]).to be_nil
    end

    it "別の鍵による署名を拒否する" do
      other_key = OpenSSL::PKey::EC.generate("prime256v1")
      refresh(@id, JWT.encode({ jti: @challenge }, other_key, "ES256", { typ: "dbsc+jwt" }))
      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Set-Cookie"]).to be_nil
    end
  end
end
