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
  let(:contract) { described_class.new }
  let(:version) { Karafka::Web::Pro::Settings::Store::SCHEMA_VERSION }

  def document(settings)
    { schema_version: version, version: 1, settings: settings }
  end

  it "expect an empty settings document to be valid" do
    assert(contract.call(document({})).success?)
  end

  it "expect a full settings document to be valid" do
    assert(
      contract.call(
        document(
          {
            mcp: { disabled_changing_tools: ["karafka_pause_topic"], messages: { active: false } },
            commanding: { active: false },
            ui: {
              topics: { management: { active: false } },
              visibility: { internal_topics: true, active_topics_cluster_lags_only: false },
              per_page: 40,
              lso_threshold: 0,
              max_visible_payload_size: 2048
            }
          }
        )
      ).success?
    )
  end

  it "expect a record of another schema version not to be valid" do
    refute(contract.call({ schema_version: "3.0.0", version: 1, settings: {} }).success?)
  end

  it "expect a record without a version not to be valid" do
    refute(contract.call({ schema_version: version, settings: {} }).success?)
  end

  it "expect a record with a version that is not an integer not to be valid" do
    refute(contract.call({ schema_version: version, version: "1", settings: {} }).success?)
  end

  it "expect a record with non-Hash settings not to be valid" do
    refute(contract.call({ schema_version: version, version: 1, settings: "x" }).success?)
  end

  it "expect a record with extra unknown keys to be valid" do
    assert(contract.call(document({ future: { nested: true } })).success?)
  end

  [
    { mcp: "x" },
    { mcp: { disabled_changing_tools: "all" } },
    { mcp: { disabled_changing_tools: [1] } },
    { mcp: { messages: "x" } },
    { mcp: { messages: { active: "yes" } } },
    { commanding: "x" },
    { commanding: { active: "yes" } },
    { ui: "x" },
    { ui: { topics: "x" } },
    { ui: { topics: { management: "x" } } },
    { ui: { topics: { management: { active: "yes" } } } },
    { ui: { visibility: "x" } },
    { ui: { visibility: { internal_topics: "yes" } } },
    { ui: { visibility: { active_topics_cluster_lags_only: 1 } } },
    { ui: { per_page: 0 } },
    { ui: { per_page: 101 } },
    { ui: { per_page: "25" } },
    { ui: { lso_threshold: -1 } },
    { ui: { lso_threshold: 1.5 } },
    { ui: { max_visible_payload_size: 0 } }
  ].each do |settings|
    context "when the settings hold #{settings.inspect}" do
      it "expect the record not to be valid" do
        refute(contract.call(document(settings)).success?)
      end
    end
  end
end
