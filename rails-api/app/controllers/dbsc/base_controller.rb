module Dbsc
  class BaseController < ApplicationController
    COOKIE = "__Host-dbsc-session"
    SESSIONS = ActiveSupport::Cache::MemoryStore.new(expires_in: 1.hour)

    private

    def issue_cookie(value: SecureRandom.hex(32), expires: nil)
      cookies[COOKIE] = {
        value:, expires:, path: "/", secure: true, httponly: true, same_site: :lax
      }
    end
  end
end
