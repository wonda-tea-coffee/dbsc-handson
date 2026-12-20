class SessionsController < ApplicationController
  COOKIE = "__Host-normal-session"
  SESSIONS = ActiveSupport::Cache::MemoryStore.new(expires_in: 1.hour)

  def create
    revoke_session
    token = SecureRandom.hex(32)
    SESSIONS.write(token, "alice")
    cookies[COOKIE] = {
      value: token, path: "/", secure: true, httponly: true, same_site: :lax
    }
    render json: { user: "alice" }
  end

  def show
    token = cookies[COOKIE]
    user = SESSIONS.read(token) if token.present?
    return head :unauthorized unless user

    render json: { user: user }
  end

  def destroy
    revoke_session
    cookies.delete(COOKIE, path: "/", secure: true)
    head :no_content
  end

  private

  def revoke_session
    token = cookies[COOKIE]
    SESSIONS.delete(token) if token.present?
  end
end
