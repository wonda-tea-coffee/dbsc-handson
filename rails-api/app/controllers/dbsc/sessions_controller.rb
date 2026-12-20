module Dbsc
  class SessionsController < ApplicationController
    COOKIE = "__Host-dbsc-session"
    SESSIONS = ActiveSupport::Cache::MemoryStore.new(expires_in: 1.hour)

    def create
      # challenge を生成してレスポンスヘッダに含める
      challenge = SecureRandom.hex(16)
      pp "challenge: #{challenge}"
      response.headers["Secure-Session-Registration"] = "(ES256 RS256); path=\"/dbsc/register\"; challenge=\"#{challenge}\""

      # session_id を生成して Cookie に含める
      session_id = SecureRandom.hex(32)
      cookies[COOKIE] = {
        value: session_id, secure: true, httponly: true, same_site: :lax, path: "/"
      }
      SESSIONS.write(session_id, { challenge: })

      render json: { status: "ok" }
    end
  end
end
