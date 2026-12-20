Rails.application.configure do
  FileUtils.mkdir_p(Rails.root.join("log"))
  file_logger = ActiveSupport::Logger.new(Rails.root.join("log/development.log"), 3, 5 * 1024 * 1024)
  config.logger = ActiveSupport::BroadcastLogger.new(config.logger, file_logger)

  config.enable_reloading = true
  config.eager_load = false
  config.consider_all_requests_local = true
end
