# frozen_string_literal: true

source "https://rubygems.org"

gemspec

gem "rake"

group :test do
  gem "fugit"
  gem "mocha"
  gem "ostruct"
  gem "rack-test"
  gem "minitest"
  # Coverage runs only on Ruby 4.1, so SimpleCov may drop support for older versions we test on
  gem "simplecov", install_if: -> { RUBY_ENGINE == "ruby" && RUBY_VERSION.start_with?("4.1.") }
  gem "warning"
end
