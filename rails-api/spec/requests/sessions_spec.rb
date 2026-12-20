require "rails_helper"

RSpec.describe "通常ログイン", type: :request do
  it "未ログインのアクセスを拒否する" do
    get "/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "ログインすると alice としてアクセスできる" do
    post "/login"
    expect(response).to have_http_status(:ok)
    expect(response.headers["Set-Cookie"]).to include("__Host-normal-session=", "secure", "httponly")

    get "/me"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("user" => "alice")
  end

  it "ログアウト後は元の Cookie を送ってもアクセスできない" do
    post "/login"
    token = cookies["__Host-normal-session"]
    expect(token).to be_present
    post "/logout"
    expect(response).to have_http_status(:no_content)

    cookies["__Host-normal-session"] = token
    get "/me"
    expect(response).to have_http_status(:unauthorized)
  end
end
