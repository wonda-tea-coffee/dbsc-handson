module Dbsc
  class SessionsController < BaseController
    def create
      challenge = SecureRandom.hex(16)
      response.headers["Secure-Session-Registration"] =
        %((ES256 RS256); path="/dbsc/register"; challenge="#{challenge}")

      session_id = SecureRandom.hex(32)
      SESSIONS.write(session_id, { challenge: })
      issue_cookie(value: session_id)

      render json: { status: "ok" }
    end
  end
end
