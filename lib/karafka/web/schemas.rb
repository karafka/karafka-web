# frozen_string_literal: true

module Karafka
  module Web
    # Namespace for the current schema versions of the consumers reports, states and metrics data
    # and for the migrations that bring older data to those versions
    module Schemas
      # Current schema version of the consumers reports data
      CONSUMERS_REPORTS_VERSION = "1.8.0"

      # Current schema version of the consumers states data
      CONSUMERS_STATES_VERSION = "1.4.0"

      # Current schema version of the consumers metrics data
      CONSUMERS_METRICS_VERSION = "1.3.0"
    end
  end
end
