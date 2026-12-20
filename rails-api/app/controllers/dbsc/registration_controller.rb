module Dbsc
  class RegistrationController < ApplicationController
    def create
      session_id = cookies[SessionsController::COOKIE]
      sessions = SessionsController::SESSIONS.read(session_id) || {}
      session_challenge = sessions[:challenge]

      return render json: { status: "error" }, status: :bad_request if session_challenge.nil?

      jwt = request.headers["Secure-Session-Response"]
      payload, header = JWT.decode(jwt, nil, false)

      if header["alg"] != "ES256" || header["jwk"].nil? || header["typ"] != "dbsc+jwt"
        return render json: { status: "error" }, status: :bad_request
      end

      jwk = JWT::JWK.import(header["jwk"])
      public_key = jwk.verify_key

      begin
        payload, _ = JWT.decode(jwt, public_key, true, algorithm: "ES256")
      rescue JWT::DecodeError
        return render json: { status: "error" }, status: :bad_request
      end

      return render json: { status: "error" }, status: :bad_request if payload["jti"] != session_challenge

      SessionsController::SESSIONS.write(session_id, { jwk: header["jwk"] })

      session_identifier = SecureRandom.hex(32)
      SessionsController::SESSIONS.write(session_identifier, { jwk: header["jwk"] })

      dbsc_session = SecureRandom.hex(32)
      cookies["__Host-dbsc-session"] = {
        value: dbsc_session,
        secure: true,
        httponly: true,
        same_site: :lax,
        expires: 5.seconds.from_now,
      }

      return render json: {
        session_identifier: session_identifier,
        refresh_url: "/dbsc/refresh",
        scope: {
          origin: "https://localhost:9443",
          include_site: false
        },
        credentials: [
          {
            type: "cookie",
            name: "__Host-dbsc-session",
            attributes: "Secure; HttpOnly; Path=/; SameSite=Lax"
          }
        ]
      }
    end

    def refresh
      identifier = request.headers["Sec-Secure-Session-Id"]
      sessions = SessionsController::SESSIONS.read(identifier)

      return head :forbidden if sessions.nil?

      jwt = request.headers["Secure-Session-Response"]
      logger.info "[DBSC] ID: #{identifier.first(8)} JWT: #{jwt.present?}"

      if jwt.blank?
        challenge = SecureRandom.hex(32)
        SessionsController::SESSIONS.write(identifier, sessions.merge(challenge:))
        response.headers["Secure-Session-Challenge"] = %("#{challenge}";id="#{identifier}")
        return head :forbidden
      end

      jwk = JWT::JWK.import(sessions[:jwk])
      public_key = jwk.verify_key

      begin
        payload, _ = JWT.decode(jwt, public_key, true, algorithm: "ES256")
      rescue JWT::DecodeError
        return render json: { status: "error" }, status: :bad_request
      end

      return render json: { status: "error" }, status: :bad_request if payload["jti"] != sessions[:challenge] || sessions[:challenge].blank?

      SessionsController::SESSIONS.write(identifier, sessions.except(:challenge))

      dbsc_session = SecureRandom.hex(32)
      cookies["__Host-dbsc-session"] = {
        value: dbsc_session,
        secure: true,
        httponly: true,
        same_site: :lax,
        expires: 5.minutes.from_now,
      }

      head :ok
    end
  end
end
