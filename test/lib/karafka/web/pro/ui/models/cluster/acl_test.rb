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
  let(:model) { described_class }

  # Builds real value objects, the same shape `Admin::Acl.all` returns
  let(:rule) do
    lambda do |**overrides|
      defaults = {
        resource_type: :topic,
        resource_name: "topic-a",
        resource_pattern_type: :literal,
        principal: "User:alice",
        host: "*",
        operation: :read,
        permission_type: :allow
      }

      Karafka::Admin::Acl.new(**defaults.merge(overrides))
    end
  end

  describe ".all" do
    let(:acls) { model.all }

    before { Karafka::Admin::Acl.stubs(:all).returns(source) }

    context "when the cluster has no ACL rules" do
      let(:source) { [] }

      it { assert_empty(acls) }
    end

    context "when the cluster has ACL rules" do
      # Deliberately out of order so every level of the sorting is load-bearing
      let(:source) do
        [
          rule.call(resource_name: "zeta", operation: :write),
          rule.call(resource_type: :consumer_group, resource_name: "alpha"),
          rule.call(resource_name: "alpha", operation: :write, permission_type: :deny),
          rule.call(resource_name: "alpha", operation: :read)
        ]
      end

      it "returns the rule values as strings" do
        assert_equal(4, acls.size)

        first = acls.first

        assert_equal("consumer_group", first[:resource_type])
        assert_equal("alpha", first[:resource_name])
        assert_equal("literal", first[:resource_pattern_type])
        assert_equal("User:alice", first[:principal])
        assert_equal("*", first[:host])
        assert_equal("read", first[:operation])
        assert_equal("allow", first[:permission_type])
      end

      it "sorts by resource type, then name, then operation" do
        assert_equal(
          [
            %w[consumer_group alpha read],
            %w[topic alpha read],
            %w[topic alpha write],
            %w[topic zeta write]
          ],
          acls.map { |acl| [acl[:resource_type], acl[:resource_name], acl[:operation]] }
        )
      end
    end

    context "when a rule carries no name, principal or host" do
      let(:source) { [rule.call(resource_name: nil, principal: nil, host: nil)] }

      it "normalizes the missing values to empty strings" do
        assert_equal("", acls.first[:resource_name])
        assert_equal("", acls.first[:principal])
        assert_equal("", acls.first[:host])
      end
    end
  end
end
