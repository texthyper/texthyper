Sentry.init do |config|
  # The code is public: a copy on another host must not report its errors, and
  # its users' data, to us. It can set SENTRY_DSN to use its own project.
  config.dsn = "https://3184a22127c049bc602c7946be7695c1@o4506794798546944.ingest.us.sentry.io/4512585235103744" if ENV["HOST"] == "texthyper.com"
  config.enabled_environments = %w[production]
  config.breadcrumbs_logger = [ :active_support_logger, :http_logger ]
  config.send_default_pii = true
  config.rails.register_error_subscriber = true

  # Errors only; no performance tracing.
  config.traces_sample_rate = 0.0

  # Process-lifecycle exceptions fired on Kamal deploys and worker shutdown, not application bugs.
  config.excluded_exceptions += %w[
    Interrupt
    SignalException
    SystemExit
  ]

  # A `bin/rails runner` script that crashes (`kamal runner` one-offs) has
  # already shown its error to whoever ran it.
  config.before_send = lambda do |event, _hint|
    event unless event.tags[:source].in?(%w[ runner application.runner.railties ])
  end
end
