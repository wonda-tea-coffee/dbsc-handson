Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = false
  config.action_dispatch.show_exceptions = :none
  config.log_level = :warn
end
