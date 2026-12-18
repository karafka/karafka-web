# frozen_string_literal: true

module Karafka
  module Web
    # Namespace for the data-format definitions of the aggregated Web topics data: the current
    # schema versions and all the migrations that bring older data to the current format.
    # Processing writes this data and management migrates it between versions, so both depend
    # on this namespace and neither of them defines it.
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
