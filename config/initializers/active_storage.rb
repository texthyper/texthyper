# Articles carry charts and diagrams as SVG, so archived SVGs are served as
# images rather than downloads. In an <img> an SVG cannot run scripts, but
# opened on its own it would run them on this origin: every Active Storage
# response gets a sandboxing policy that stops that.
Rails.application.config.active_storage.content_types_to_serve_as_binary -= %w[image/svg+xml]
Rails.application.config.active_storage.content_types_allowed_inline += %w[image/svg+xml]

Rails.application.config.to_prepare do
  ActiveStorage::BaseController.content_security_policy do |policy|
    policy.default_src :none
    policy.style_src :unsafe_inline
    policy.sandbox
  end
end
