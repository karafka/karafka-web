# frozen_string_literal: true

# Verifies that the Web UI reads its templates as UTF-8 when the process runs under a C/POSIX
# locale (`LANG=C`, common in slim Docker images). There Ruby's default external encoding is
# US-ASCII, and a template with a non-ASCII byte must still render instead of returning 500.
#
# Env: LANG=C LC_ALL=C

require "bundler/setup"
require "karafka/web"
require "rack/mock"

# The scenario is meaningful only under a C locale (LANG=C LC_ALL=C)
exit(1) unless Encoding.default_external == Encoding::US_ASCII

template_opts = Karafka::Web::Ui::App.opts[:render][:template_opts]

exit(1) unless template_opts[:default_encoding] == Encoding::UTF_8

# Pro views too: the Pro app inherits these options from the shared base, and Pro itself needs
# a license to load
Dir[Karafka::Web.gem_root.join("lib/karafka/web/**/views/**/*.erb")].each do |path|
  template = Tilt.new(path, template_opts)

  exit(1) unless template.data.encoding == Encoding::UTF_8
  exit(1) unless template.data.valid_encoding?
end

# The only view with non-ASCII characters today, rendered through the whole app
Karafka::Web.setup do |config|
  config.ui.sessions.secret = SecureRandom.hex(64)
end

status, _headers, body = Karafka::Web::Ui::App.call(Rack::MockRequest.env_for("/ux"))
html = +""
body.each { |chunk| html << chunk }

exit(1) unless status == 200
exit(1) unless html.force_encoding(Encoding::UTF_8).include?("Next ›")
