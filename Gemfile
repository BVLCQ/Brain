source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4", ">= 8.1.4.1"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use sqlite3 as the database for Active Record
gem "sqlite3", ">= 2.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Use Tailwind CSS [https://github.com/rails/tailwindcss-rails]
gem "tailwindcss-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Time zone data in Ruby, on every platform: a minimal Linux or WSL2 has no zoneinfo files, and the release tarball must
# boot there (ADR-0008 §4, install-spike gotcha 2)
gem "tzinfo-data"

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Full-text search through has_search, on SQLite FTS5 (spec/02 §5), as Fizzy runs it [https://rubygems.org/gems/rails-active_search]
gem "rails-active_search", "0.1.0"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem "image_processing", "~> 2.3", ">= 2.3.1"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "selenium-webdriver"
  gem "webmock"
  gem "vcr"
  # axe-core for system-test accessibility checks; only its bundled axe.min.js is used (test/support/axe_assertions.rb)
  gem "axe-core-api", "~> 4.14", require: false
end

gem "mcp", "~> 1.12"

# The command catalog's params are JSON Schemas (spec/03 §1), and the command layer judges each call against its own.
# The mcp gem already depends on it, so this names a dependency the app now uses directly, and adds nothing to install.
gem "json_schemer", "~> 2.4"

# A PDF's text for the pipeline (G-11 as amended by N-11: PDF stays in the Core). Pure Ruby, so every system Brain runs
# on reads the same text from the same file (N-10), with no poppler to install; Rails has no PDF reader of its own.
gem "pdf-reader", "~> 2.16", require: false

# The templates of a declarative extension's exports (R1, N-03, ADR-0030 item 18): Shopify's, pure Ruby. Rails' own templates
# run Ruby, which no package may bring. Only Brain::Extensions::Declarative::Template names it.
gem "liquid", "~> 5.14", require: false
