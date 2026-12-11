# frozen_string_literal: true

# Pro integration specs require this before `karafka`, because Karafka picks Pro up while it
# loads. Pro cannot load without a license, so a spec run without one exits as passed.

exit 0 if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?

module Karafka
  License = Module.new do
    class << self
      def token
        ENV.fetch("KARAFKA_PRO_LICENSE_TOKEN")
      end

      # Karafka needs both methods but verifies only the token, so a fallback covers environments
      # that set no version
      def version
        ENV.fetch("KARAFKA_PRO_LICENSE_VERSION", "0")
      end
    end
  end
end
