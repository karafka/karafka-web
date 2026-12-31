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
  let(:app) { Karafka::Web::Pro::Ui::App }

  describe "#index" do
    # Real value objects, the same shape `Admin::Acl.all` returns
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

    let(:rules) do
      [
        rule.call(
          resource_type: :broker,
          resource_name: "kafka-cluster",
          resource_pattern_type: :prefixed,
          principal: "User:bob",
          host: "10.0.0.1",
          operation: :write,
          permission_type: :deny
        ),
        rule.call(resource_name: "topic-a", operation: :read)
      ]
    end

    before { Karafka::Admin::Acl.stubs(:all).returns(rules) }

    context "when the cluster has ACL rules" do
      before { get "cluster/acls" }

      it do
        assert_ok
        assert_match(%r{<h1 class="page-title[^"]*">\s*Cluster ACLs\s*</h1>}, body)
        assert_body(breadcrumbs)
        # The ACLs tab is the only way to reach this page
        assert_body("cluster/acls\"")
        # Every column of both rules is rendered
        assert_body("<td>broker</td>")
        assert_body("<td>kafka-cluster</td>")
        assert_body("<td>prefixed</td>")
        assert_body("<td>User:bob</td>")
        assert_body("<td>10.0.0.1</td>")
        assert_body("<td>write</td>")
        assert_body("<td>topic</td>")
        assert_body("<td>literal</td>")
        assert_body("<td>read</td>")
        assert_body("badge-success")
        assert_body("badge-error")
        # Without a current sort, each header links to the descending order of its column
        assert_body("sort=principal+desc")
      end

      it "exposes the ACL columns in the filter field selector" do
        assert_body('value="resource_type"')
        assert_body('value="resource_pattern_type"')
        assert_body('value="operation"')
        assert_body('value="permission_type"')
      end
    end

    context "when the cluster has no ACL rules" do
      before do
        Karafka::Admin::Acl.stubs(:all).returns([])

        get "cluster/acls"
      end

      it "shows one neutral message covering the empty, no-authorizer and denied cases" do
        assert_ok
        assert_body("No ACLs to show")
        refute_body("data-table")
      end
    end

    context "when the cluster has a rule librdkafka cannot decode" do
      before do
        Karafka::Admin::Acl.stubs(:all).raises(Karafka::Errors::UnsupportedCaseError, "0")

        get "cluster/acls"
      end

      it "shows a clear state instead of failing" do
        assert_ok
        assert_body("cannot be listed")
        refute_body("data-table")
        refute_body("No ACLs to show")
      end
    end

    context "when there are more rules than fit on one page" do
      let(:rules) do
        (1..26).map { |i| rule.call(resource_name: format("topic-%02d", i)) }
      end

      context "when we visit the second page" do
        before { get "cluster/acls?page=2" }

        it "shows only the rules of that page" do
          assert_ok
          assert_body("topic-26")
          refute_body("topic-01")
          assert_body(pagination)
        end
      end

      context "when we visit a page past the last one" do
        before { get "cluster/acls?page=100000000" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body(no_meaningful_results)
        end
      end
    end

    context "when filtering by a matching keyword" do
      before { get_filtered("cluster/acls", "kafka-cluster") }

      it do
        assert_ok
        assert_body("kafka-cluster")
        refute_body("topic-a")
      end
    end

    context "when filtering by a non-matching keyword" do
      before { get_filtered("cluster/acls", "zzz-no-such-rule") }

      it do
        assert_ok
        assert_body("No results match your filter")
      end
    end

    context "when filtering on a single field" do
      before { get_filtered("cluster/acls", operation: "read") }

      it "keeps only the rules matching on that field" do
        assert_ok
        assert_body("topic-a")
        refute_body("kafka-cluster")
      end
    end

    context "when filtering on the resource name" do
      before { get_filtered("cluster/acls", resource_name: "topic-a") }

      it "keeps only the rule with that resource name" do
        assert_ok
        assert_body("User:alice")
        refute_body("User:bob")
      end
    end

    context "when filtering on the principal" do
      before { get_filtered("cluster/acls", principal: "User:alice") }

      it "keeps only the rule with that principal" do
        assert_ok
        assert_body("topic-a")
        refute_body("kafka-cluster")
      end
    end

    context "when filtering on the host" do
      before { get_filtered("cluster/acls", host: "10.0.0.1") }

      it "keeps only the rule with that host" do
        assert_ok
        assert_body("kafka-cluster")
        refute_body("topic-a")
      end
    end

    context "when sorted by permission" do
      before { get "cluster/acls?sort=permission_type+asc" }

      it "orders the rows by the selected column" do
        assert_ok
        assert_match(/allow.*deny/m, response.body)
      end
    end

    context "when sorted by principal ascending" do
      before { get "cluster/acls?sort=principal+asc" }

      it "orders the rows by the selected column" do
        assert_ok
        assert_match(/User:alice.*User:bob/m, response.body)
      end
    end

    context "when sorted by principal descending" do
      before { get "cluster/acls?sort=principal+desc" }

      it "orders the rows in the reverse order" do
        assert_ok
        assert_match(/User:bob.*User:alice/m, response.body)
      end
    end

    context "when sorted by resource type descending" do
      before { get "cluster/acls?sort=resource_type+desc" }

      it "orders the rows in the reverse order" do
        assert_ok
        assert_match(/User:alice.*User:bob/m, response.body)
      end
    end

    context "when sorted by resource name descending" do
      before { get "cluster/acls?sort=resource_name+desc" }

      it "orders the rows in the reverse order" do
        assert_ok
        assert_match(/User:alice.*User:bob/m, response.body)
      end
    end

    context "when sorted by pattern type ascending" do
      before { get "cluster/acls?sort=resource_pattern_type+asc" }

      it "orders the rows by the selected column" do
        assert_ok
        assert_match(/User:alice.*User:bob/m, response.body)
      end
    end

    context "when sorted by host ascending" do
      before { get "cluster/acls?sort=host+asc" }

      it "orders the rows by the selected column" do
        assert_ok
        assert_match(/User:alice.*User:bob/m, response.body)
      end
    end

    context "when sorted by operation ascending" do
      before { get "cluster/acls?sort=operation+asc" }

      it "orders the rows by the selected column" do
        assert_ok
        assert_match(/User:alice.*User:bob/m, response.body)
      end
    end

    context "when requests policy prevents us from visiting this page" do
      before do
        Karafka::Web.config.ui.policies.requests.stubs(:allow?).returns(false)

        get "cluster/acls"
      end

      it do
        refute(response.ok?)
        assert_equal(403, response.status)
      end
    end
  end
end
