# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Lib
        # UI config values in effect. The OSS reads them from the boot config. Pro prepends
        # runtime settings overrides onto it, so code that displays or paginates data reads
        # through this module instead of the config directly
        module EffectiveConfig
          class << self
            # @return [Boolean] are internal topics visible in the Web UI
            def internal_topics?
              ::Karafka::Web.config.ui.visibility.internal_topics
            end

            # @return [Boolean] are the cluster lags limited to the active topics
            def active_topics_cluster_lags_only?
              ::Karafka::Web.config.ui.visibility.active_topics_cluster_lags_only
            end

            # @return [Integer] number of elements per page
            def per_page
              ::Karafka::Web.config.ui.per_page
            end

            # @return [Integer] how far the last stable offset may fall behind the high watermark
            #   before the partition is considered at risk
            def lso_threshold
              ::Karafka::Web.config.ui.lso_threshold
            end

            # @return [Integer] max payload size in bytes that message views display in full
            def max_visible_payload_size
              ::Karafka::Web.config.ui.max_visible_payload_size
            end
          end
        end
      end
    end
  end
end
