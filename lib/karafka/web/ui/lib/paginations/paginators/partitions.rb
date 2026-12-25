# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Lib
        module Paginations
          module Paginators
            # Paginator for selecting proper range of partitions for each page
            # For topics with a lot of partitions we cannot get all the data efficiently, that
            # is why we limit number of partitions per page and reduce the operations
            # that way. This allows us to effectively display more while not having to fetch
            # more partitions then the number of messages per page.
            # In cases like this we distribute partitions evenly part of partitions on each of
            # the pages. This may become unreliable for partitions that are not evenly
            # distributed but this allows us to display data for as many partitions as we want
            # without overloading the system
            class Partitions < Base
              class << self
                # Computers the partitions slice, materialized page and the limitations status
                # for a given page
                # @param partitions_count [Integer] number of partitions for a given topic
                # @param current_page [Integer] current page
                # @return [Array<Array<Integer>, Integer, Boolean>] list of partitions that should
                #   be active on a given page, materialized page for them and info if we had to
                #   limit the partitions number on a given page
                def call(partitions_count, current_page)
                  # How many "chunks" of partitions we will have
                  slices_count = (partitions_count / per_page.to_f).ceil
                  # How many partitions in a single slice should we have
                  in_slice = slice_size(partitions_count)
                  # Which "chunked" page do we want to get
                  materialized_page = (current_page / slices_count.to_f).ceil
                  # Which slice is the one we are operating on
                  active_slice_index = (current_page - 1) % slices_count
                  # All available slices so we can pick one that is active
                  partitions_slices = (0...partitions_count).each_slice(in_slice).to_a
                  # Select active partitions only
                  active_partitions = partitions_slices[active_slice_index]
                  # Are we limiting ourselves because of partition count
                  limited = slices_count > 1

                  [active_partitions, materialized_page, limited]
                end

                # Checks if any page after the current one has data. A slice may run out of data
                # before the others, so an empty page can be followed by pages with data.
                #
                # @param counts [Array<Integer>] elements counts of all the topic partitions
                # @param current_page [Integer] current page
                # @return [Boolean] true if there is data on any of the further pages
                def next_page?(counts, current_page)
                  slices = counts.each_slice(slice_size(counts.size)).map(&:sum)

                  # A slice without data on its next page has none on its later pages either, so
                  # it is enough to check one upcoming page of each slice
                  (current_page...(current_page + slices.size)).any? do |page_index|
                    materialized_index, slice_index = page_index.divmod(slices.size)

                    slices[slice_index] > per_page * materialized_index
                  end
                end

                private

                # @param partition_count [Integer] number of partitions for a given topic
                # @return [Integer] number of partitions in a single slice
                def slice_size(partition_count)
                  slices_count = (partition_count / per_page.to_f).ceil

                  (partition_count / slices_count.to_f).ceil
                end
              end
            end
          end
        end
      end
    end
  end
end
