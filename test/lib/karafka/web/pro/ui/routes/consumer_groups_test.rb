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
  include Rack::Test::Methods
  include ControllerHelper

  let(:app) { Karafka::Web::Pro::Ui::App }

  context "when opening a bare consumer group path with an encoded id" do
    before { get "consumer_groups/my%2Fgroup%20a" }

    it "expect to redirect to its overview with the id encoded once" do
      assert_equal(302, response.status)
      assert(response.location.end_with?("/consumer_groups/my%2Fgroup%20a/overview"))
    end
  end

  context "when opening an unknown consumer group page" do
    before { get "consumer_groups/my-group/unknown" }

    it { assert_equal(404, response.status) }
  end

  context "when sending a delete to a consumer group page" do
    before { delete "consumer_groups/my-group/overview" }

    it { assert_equal(404, response.status) }
  end
end
