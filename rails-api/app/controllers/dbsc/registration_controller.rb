module Dbsc
  class RegistrationController < BaseController
    def create
      session_id = cookies[COOKIE]
      challenge = SESSIONS.read(session_id)&.dig(:challenge)
      return bad_request if challenge.nil?

      jwt = request.headers["Secure-Session-Response"]
      jwk = registration_key(jwt)
      return bad_request unless jwk && valid_proof?(jwt, jwk, challenge)

      identifier = SecureRandom.hex(32)
      SESSIONS.write(session_id, { jwk: })
      SESSIONS.write(identifier, { jwk: })
      issue_cookie(expires: 5.seconds.from_now)

      render json: session_config(identifier)
    end

    def refresh
      identifier = request.headers["Sec-Secure-Session-Id"]
      session = SESSIONS.read(identifier)
      return head :forbidden unless session

      jwt = request.headers["Secure-Session-Response"]
      logger.info "[DBSC] ID: #{identifier.first(8)} JWT: #{jwt.present?}"
      return request_proof(identifier, session) if jwt.blank?
      return bad_request unless valid_proof?(jwt, session[:jwk], session[:challenge])

      SESSIONS.write(identifier, session.except(:challenge))
      issue_cookie(expires: 5.minutes.from_now)
      head :ok
    end

    private

    def registration_key(jwt)
      # 登録時のみ、未検証のヘッダーから署名検証用の鍵を取り出す。
      _, header = JWT.decode(jwt, nil, false)
      header["jwk"] if header["alg"] == "ES256" && header["typ"] == "dbsc+jwt"
    end

    def valid_proof?(jwt, jwk, challenge)
      public_key = JWT::JWK.import(jwk).verify_key
      payload, = JWT.decode(jwt, public_key, true, algorithm: "ES256")
      challenge.present? && payload["jti"] == challenge
    rescue JWT::DecodeError
      false
    end

    def request_proof(identifier, session)
      challenge = SecureRandom.hex(32)
      SESSIONS.write(identifier, session.merge(challenge:))
      response.headers["Secure-Session-Challenge"] = %("#{challenge}";id="#{identifier}")
      head :forbidden
    end

    def bad_request
      render json: { status: "error" }, status: :bad_request
    end

    def session_config(identifier)
      {
        session_identifier: identifier,
        refresh_url: "/dbsc/refresh",
        scope: { origin: "https://localhost:9443", include_site: false },
        credentials: [
          {
            type: "cookie",
            name: COOKIE,
            attributes: "Secure; HttpOnly; Path=/; SameSite=Lax"
          }
        ]
      }
    end
  end
end
