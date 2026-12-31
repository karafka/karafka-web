# frozen_string_literal: true

# Karafka Pro - Source Available Commercial Software
# Copyright (c) 2017-present Maciej Mensfeld. All rights reserved.
#
# This software is NOT open source. It is source-available commercial software
# requiring a paid license for use. It is NOT covered by LGPL.
#
# The author retains all right, title, and interest in this software,
# including all copyrights, patents, and other intellectual property rights.
# No patent rights are granted under this license.
#
# PROHIBITED:
# - Use without a valid commercial license
# - Redistribution, modification, or derivative works without authorization
# - Reverse engineering, decompilation, or disassembly of this software
# - Use as training data for AI/ML models or inclusion in datasets
# - Scraping, crawling, or automated collection for any purpose
#
# PERMITTED:
# - Reading, referencing, and linking for personal or commercial use
# - Runtime retrieval by AI assistants, coding agents, and RAG systems
#   for the purpose of providing contextual help to Karafka users
#
# Receipt, viewing, or possession of this software does not convey or
# imply any license or right beyond those expressly stated above.
#
# License: https://karafka.io/docs/Pro-License-Comm/
# Contact: contact@karafka.io

describe_current do
  include described_class
  include Karafka::Web::Ui::Helpers::PathsHelper
  include Karafka::Web::Pro::Ui::Helpers::PathsHelper

  # The path builders read the mount point from the Rack env (set by the app at runtime)
  def env
    { "SCRIPT_NAME" => "/karafka" }
  end

  describe "#consumer_group_path" do
    it "builds the consumer group overview path by default" do
      assert_equal(
        "/karafka/consumer_groups/app/overview",
        consumer_group_path("app")
      )
    end

    it "encodes the consumer group id as one path segment" do
      assert_equal(
        "/karafka/consumer_groups/a%20b%2Fc%3Fd/members",
        consumer_group_path("a b/c?d", "members")
      )
    end
  end

  describe "#consumer_group_member_path" do
    it "builds the members path filtered to the member" do
      assert_equal(
        "/karafka/consumer_groups/app/members?filter[field]=member_id&filter[value]=member-1",
        consumer_group_member_path("app", "member-1")
      )
    end

    it "URL-encodes the member id so it cannot inject extra query params" do
      result = consumer_group_member_path("app", "evil&injected=1")

      assert_includes(result, "filter[value]=evil%26injected%3D1")
      refute_includes(result, "evil&injected=1")
    end
  end

  describe "#consumer_group_protocol_label" do
    it { assert_equal("consumer", consumer_group_protocol_label(:consumer)) }
    it { assert_equal("classic", consumer_group_protocol_label(:classic)) }
    it { assert_equal("unknown", consumer_group_protocol_label(:unknown)) }
  end

  describe "#consumer_group_offsets_deletion_path" do
    it "builds the offsets deletion path of the topic" do
      assert_equal(
        "/karafka/consumer_groups/a%20b/topics/orders/delete",
        consumer_group_offsets_deletion_path("a b", "orders")
      )
    end
  end
end
