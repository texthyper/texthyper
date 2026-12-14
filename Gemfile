source "https://rubygems.org"

# Rails and core gems
gem "rails", "~> 8.1.4"
gem "propshaft"
gem "pg", "~> 1.1"
gem "puma", ">= 5.0"

# Frontend
gem "importmap-rails"
gem "turbo-rails"
gem "stimulus-rails"
gem "tailwindcss-rails"

# Accounts: passwordless (six-digit code or link by email) with Cloudflare
# Turnstile against bots.
gem "verify_human" # verify_human / human_verification_tag
gem "faraday" # verify_human talks to Turnstile with it

# Transactional email through Amazon SES, with SNS-signed event webhooks for
# bounces and complaints.
gem "aws-actionmailer-ses"
gem "aws-sdk-sns"

# The browser extension calls the API from its own origin.
gem "rack-cors"

# The official MCP Ruby SDK, for the MCP server at /mcp (docs/mcp.md).
gem "mcp"
# The OAuth authorization server MCP clients (ChatGPT, Claude) sign in with.
gem "doorkeeper"

# Error reporting (config/initializers/sentry.rb). 7.3+: 7.0 turned on
# structured logging, which Sentry bills for.
gem "sentry-ruby", ">= 7.3"
gem "sentry-rails", ">= 7.3"

# Background jobs, cache and Action Cable in Postgres
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Migrations are checked for locking and backfill hazards before they run.
gem "strong_migrations"

# Lists
gem "pagy"

# Article archive: the original page, the extracted article and its images.
# Pages and images are fetched by Article::Fetcher (Net::HTTP, public
# addresses only) and thumbnails come from libvips through image_processing.
gem "image_processing", "~> 2.2"
gem "ruby-vips", require: false
gem "nokogiri"
gem "rubyzip"
gem "csv"
gem "public_suffix" # EmailAddress: is the domain's ending real

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deployment and infrastructure
gem "kamal", require: false
gem "thruster", require: false
gem "tzinfo-data", platforms: %i[ windows jruby ]

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
end

group :development do
  gem "web-console"
  gem "letter_opener"
end

group :test do
  gem "capybara"
  gem "selenium-webdriver"
  gem "webmock"
  gem "skooma" # checks API responses against docs/openapi.yml
  gem "minitest-mock" # Object#stub (verify_human's test helpers); Minitest 6 ships it separately
end
