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

  # Stubs the cluster metadata so distribution edge cases (broker counts, imbalance) can be driven
  # deterministically. `brokers` are hashes wrapped by Models::Cluster::Broker, `topics` mirror the metadata
  # shape (`:partitions` with `:leader`/`:replicas`/`:isrs`).
  let(:stub_cluster) do
    lambda do |brokers:, topics:|
      double = Struct.new(:brokers, :topics).new(brokers, topics)
      Karafka::Web::Ui::Models::Cluster::Info.stubs(:fetch).returns(double)
    end
  end

  let(:node) do
    ->(id) { { broker_id: id, broker_name: "broker#{id}", broker_port: 9092 } }
  end

  describe "#index" do
    before { get "cluster" }

    it do
      assert_ok
      assert_body("ID")
      assert_body(breadcrumbs)
      # The ACLs tab link is present on the Cluster page
      assert_body("cluster/acls\"")
      # The brokers filter selector exposes the columns actually displayed (node id + name)
      assert_body('value="id"')
      assert_body(">Node ID<")
      assert_body('value="name"')
    end

    context "when sorting the nodes" do
      before { get "cluster?sort=name+desc" }

      it do
        assert_ok
        assert_body("127.0.0.1")
      end
    end

    context "when filtering the nodes by a matching keyword" do
      before { get_filtered("cluster", "127.0.0.1") }

      it do
        assert_ok
        assert_body("127.0.0.1")
        refute_body("No results match your filter")
      end
    end

    context "when filtering the nodes by a non-matching keyword" do
      before { get_filtered("cluster", "zzz-no-such-node") }

      it do
        assert_ok
        assert_body("No results match your filter")
        refute_body("127.0.0.1")
      end
    end

    context "when requests policy prevents us from visiting this page" do
      before do
        Karafka::Web.config.ui.policies.requests.stubs(:allow?).returns(false)

        get "cluster"
      end

      it do
        refute(response.ok?)
        assert_equal(403, response.status)
      end
    end
  end

  describe "#show" do
    context "when broker with given id does not exist" do
      before { get "cluster/123" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when broker with given id exists" do
      before { get "cluster/1" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("advertised.listeners")
        assert_body("controller.quota.window.num")
        assert_body("log.flush.interval.ms")
        assert_body("9223372036854775807")
        assert_body("Source")
        assert_body("static_broker_config")
        assert_body("default_config")
      end
    end

    context "when sorting the broker config" do
      before { get "cluster/1?sort=name+desc" }

      it do
        assert_ok
        assert_body("advertised.listeners")
      end
    end

    context "when sorting the broker config by source ascending" do
      before { get "cluster/1?sort=source+asc" }

      it do
        assert_ok
        assert_operator(
          response.body.rindex("<td>default_config</td>"),
          :<,
          response.body.index("<td>static_broker_config</td>")
        )
      end
    end

    context "when sorting the broker config by source descending" do
      before { get "cluster/1?sort=source+desc" }

      it do
        assert_ok
        assert_operator(
          response.body.rindex("<td>static_broker_config</td>"),
          :<,
          response.body.index("<td>default_config</td>")
        )
      end
    end

    context "when filtering the broker config by a matching keyword" do
      before { get_filtered("cluster/1", "advertised") }

      it do
        assert_ok
        assert_body("advertised.listeners")
        refute_body("No results match your filter")
      end
    end

    context "when filtering the broker config by a non-matching keyword" do
      before { get_filtered("cluster/1", "zzz-no-such-config") }

      it do
        assert_ok
        # The filter emptied the table, so we show the filter-specific empty state instead of a
        # bare header-only table
        assert_body("No results match your filter")
        refute_body("advertised.listeners")
      end
    end
  end

  describe "#replication" do
    let(:topic) { create_topic(partitions: 1) }

    before do
      topic
      get "cluster/replication"
    end

    it do
      assert_ok
      assert_body(breadcrumbs)
      assert_match(%r{<h1 class="page-title[^"]*">\s*Cluster\s*</h1>}, body)
    end

    it "links the replica/in-sync broker badges to the broker details page" do
      assert_ok
      # Single-broker cluster: leader/replica/isr are all broker 1
      assert_body('title="Broker 1 details"')
      assert_body("cluster/1\"")
    end

    context "when there are many pages with topics" do
      before { 30.times { create_topic } }

      context "when we visit existing page" do
        before { get "cluster/replication?page=2" }

        it do
          assert_ok
          assert_body(breadcrumbs)
          assert_body(pagination)
        end
      end

      context "when we visit a non-existing page" do
        before { get "cluster/replication?page=100000000" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body(no_meaningful_results)
        end
      end
    end

    context "when sorting the partitions" do
      # `displayable_topics` pre-sorts topics alphabetically (alpha, beta), so a descending sort by
      # topic name must reverse that (beta before alpha) — which only happens if the sort is really
      # applied. All leaders point at the existing broker 1 so the crawled badge links resolve.
      let(:fake_topics) do
        [
          {
            topic_name: "beta_topic",
            partition_count: 1,
            partitions: [
              { partition_id: 0, leader: 1, replica_count: 1, in_sync_replica_brokers: 1, replicas: [1], isrs: [1] }
            ]
          },
          {
            topic_name: "alpha_topic",
            partition_count: 1,
            partitions: [
              { partition_id: 0, leader: 1, replica_count: 1, in_sync_replica_brokers: 1, replicas: [1], isrs: [1] }
            ]
          }
        ]
      end
      let(:fake_brokers) do
        [{ broker_id: 1, broker_name: "10.0.0.1", broker_port: 9092 }]
      end

      before do
        Karafka::Web::Ui::Models::Cluster::Info
          .stubs(:fetch)
          .returns(stub(topics: fake_topics, brokers: fake_brokers))
      end

      it "reorders the rows ascending by topic name" do
        get "cluster/replication?sort=topic_name+asc"

        assert_ok
        assert_operator(response.body.index("alpha_topic"), :<, response.body.index("beta_topic"))
      end

      it "reorders the rows descending by topic name" do
        get "cluster/replication?sort=topic_name+desc"

        assert_ok
        assert_operator(response.body.index("beta_topic"), :<, response.body.index("alpha_topic"))
      end
    end

    context "when filtering by topic name" do
      let(:partition) do
        { partition_id: 0, leader: 1, replica_count: 1, in_sync_replica_brokers: 1, replicas: [1], isrs: [1] }
      end
      let(:fake_topics) do
        [
          # partition_count is needed so the crawled /topics page can render these stubbed topics
          { topic_name: "orders_topic", partition_count: 1, partitions: [partition] },
          { topic_name: "payments_topic", partition_count: 1, partitions: [partition] }
        ]
      end
      let(:fake_brokers) do
        [{ broker_id: 1, broker_name: "10.0.0.1", broker_port: 9092 }]
      end

      before do
        Karafka::Web::Ui::Models::Cluster::Info
          .stubs(:fetch)
          .returns(stub(topics: fake_topics, brokers: fake_brokers))
      end

      it "keeps only the matching topic" do
        get_filtered("cluster/replication", "orders")

        assert_ok
        assert_body("orders_topic")
        refute_body("payments_topic")
        # Cluster exposes more than one filterable attribute, so a field selector is rendered
        assert_body('name="filter[value]"')
      end

      it "disables the reset with the reason when no filter is applied" do
        get "cluster/replication"

        assert_ok
        assert_body('<span class="inline-flex align-middle" title="No filters are applied">')
        assert_body('class="btn btn-outline font-normal btn-disabled" disabled>Reset</button>')
      end

      it "enables the reset when a filter is applied" do
        get_filtered("cluster/replication", "orders")

        assert_ok
        assert_body('class="btn btn-outline font-normal" href=')
        refute_body("No filters are applied")
      end

      it "shows the no-results state when nothing matches" do
        get_filtered("cluster/replication", "zzz-no-such-topic")

        assert_ok
        assert_body("No results match your filter")
        refute_body("orders_topic")
      end
    end
  end

  describe "#distribution" do
    let(:topic) { create_topic(partitions: 2) }

    before do
      topic
      get "cluster/distribution"
    end

    it "renders the per-broker partition distribution" do
      assert_ok
      assert_body(breadcrumbs)
      assert_body("Leader partitions")
      assert_body("Replica partitions")
      # leader/follower + ISR split
      assert_body("Follower partitions")
      assert_body("Out-of-sync")
      # the imbalance highlighting column
      assert_body("Balance")
      # single-broker test cluster -> no comparison bar chart (a one-bar chart is pointless)
      refute_body("broker-distribution-chart")
      # single-broker test cluster -> node 127.0.0.1 shows up as a row
      assert_body("127.0.0.1")
      # the Distribution tab links here
      assert_body("cluster/distribution")
    end

    it "exposes the distribution filter fields (node id + name)" do
      assert_ok
      assert_body('value="broker_id"')
      assert_body('value="broker_name"')
    end

    context "when sorting by a distribution column" do
      before { get "cluster/distribution?sort=leader_count+desc" }

      it { assert_ok }
    end

    context "when filtering by a matching node" do
      before { get_filtered("cluster/distribution", "127.0.0.1") }

      it do
        assert_ok
        assert_body("127.0.0.1")
      end
    end

    context "when filtering by a non-matching node" do
      before { get_filtered("cluster/distribution", "zzz-no-such-node") }

      it do
        assert_ok
        assert_body("No results match your filter")
      end
    end

    # broker 1 leads 3/4, broker 2 leads 1/4 -> a working sort must flip their row order
    context "when sorting by leader_count (multi-broker)" do
      let(:seed) do
        lambda do
          stub_cluster.call(
            brokers: [node.call(1), node.call(2)],
            topics: [{ topic_name: "t", partitions: [
              { partition_id: 0, leader: 1, replicas: [1, 2], isrs: [1, 2] },
              { partition_id: 1, leader: 1, replicas: [1, 2], isrs: [1, 2] },
              { partition_id: 2, leader: 1, replicas: [1, 2], isrs: [1, 2] },
              { partition_id: 3, leader: 2, replicas: [2, 1], isrs: [2, 1] }
            ] }]
          )
        end
      end

      it "orders the broker rows by their leadership" do
        seed.call
        get "cluster/distribution?sort=leader_count+desc"

        assert_ok
        # broker 1 (3 leaders) first
        assert(response.body.index("cluster/distribution/1") <
               response.body.index("cluster/distribution/2"))

        seed.call
        get "cluster/distribution?sort=leader_count+asc"

        # broker 2 (1 leader) first
        assert(response.body.index("cluster/distribution/2") <
               response.body.index("cluster/distribution/1"))
      end
    end

    context "when scoping the filter to a single field (multi-broker)" do
      before do
        stub_cluster.call(
          brokers: [node.call(1), node.call(2)],
          topics: [{ topic_name: "t", partitions: [
            { partition_id: 0, leader: 1, replicas: [1], isrs: [1] },
            { partition_id: 1, leader: 2, replicas: [2], isrs: [2] }
          ] }]
        )
      end

      it "keeps only the matching broker when filtering by name" do
        get_filtered("cluster/distribution", broker_name: "broker1")

        assert_ok
        assert_body("broker1")
        refute_body("broker2")
      end

      it "keeps only the matching broker when filtering by node id" do
        get_filtered("cluster/distribution", broker_id: "2")

        assert_ok
        assert_body("broker2")
        refute_body("broker1")
      end
    end

    context "when there is a single broker" do
      before do
        stub_cluster.call(
          brokers: [node.call(1)],
          topics: [{ topic_name: "t", partitions: [
            { partition_id: 0, leader: 1, replicas: [1], isrs: [1] }
          ] }]
        )
        get "cluster/distribution"
      end

      it "expect no comparison chart and no imbalance flags" do
        assert_ok
        refute_body("broker-distribution-chart")
        refute_body("overloaded")
        refute_body("underloaded")
      end
    end

    context "when two brokers are imbalanced" do
      before do
        # broker 1 leads 4/5 (80%, fair 50% -> 1.6x -> overloaded); broker 2 leads 1/5 (underloaded)
        stub_cluster.call(
          brokers: [node.call(1), node.call(2)],
          topics: [{ topic_name: "t", partitions: [
            { partition_id: 0, leader: 1, replicas: [1], isrs: [1] },
            { partition_id: 1, leader: 1, replicas: [1], isrs: [1] },
            { partition_id: 2, leader: 1, replicas: [1], isrs: [1] },
            { partition_id: 3, leader: 1, replicas: [1], isrs: [1] },
            { partition_id: 4, leader: 2, replicas: [2], isrs: [2] }
          ] }]
        )
        get "cluster/distribution"
      end

      it "expect the comparison chart and the over/under-loaded flags" do
        assert_ok
        assert_body("broker-distribution-chart")
        assert_body("overloaded")
        assert_body("underloaded")
      end
    end

    context "when many brokers are perfectly balanced" do
      before do
        stub_cluster.call(
          brokers: [node.call(1), node.call(2), node.call(3)],
          topics: [{ topic_name: "t", partitions: [
            { partition_id: 0, leader: 1, replicas: [1], isrs: [1] },
            { partition_id: 1, leader: 2, replicas: [2], isrs: [2] },
            { partition_id: 2, leader: 3, replicas: [3], isrs: [3] }
          ] }]
        )
        get "cluster/distribution"
      end

      it "expect the comparison chart but no imbalance flags" do
        assert_ok
        assert_body("broker-distribution-chart")
        refute_body("overloaded")
        refute_body("underloaded")
      end
    end
  end

  describe "#broker_partitions" do
    let(:topic) { create_topic(partitions: 2) }

    context "for an existing broker" do
      before do
        topic
        get "cluster/distribution/1"
      end

      it "lists the broker's partition assignments with role and ISR state" do
        assert_ok
        assert_body(breadcrumbs)
        # heading identifies the drilled-into broker
        assert_body("Node 1")
        assert_body("Role")
        # single-broker test cluster -> broker 1 leads and is in-sync on its partitions
        assert_body("leader")
        assert_body("in-sync")
      end
    end

    context "when the broker does not exist" do
      before { get "cluster/distribution/999999" }

      it { assert_equal(404, status) }
    end

    context "when sorted by each assignment column" do
      before { topic }

      it "renders for topic/partition/role sorts" do
        get "cluster/distribution/1?sort=topic_name+desc"

        assert_ok

        get "cluster/distribution/1?sort=partition_id+desc"

        assert_ok

        get "cluster/distribution/1?sort=role+desc"

        assert_ok
      end
    end

    context "when filtering by a matching topic" do
      before { get_filtered("cluster/distribution/1", topic) }

      it "keeps only the matching topic's assignments" do
        assert_ok
        assert_body(topic)
      end
    end

    context "when filtering by a non-matching topic" do
      before do
        topic
        get_filtered("cluster/distribution/1", "zzz-no-such-topic")
      end

      it do
        assert_ok
        assert_body("No results match your filter")
      end
    end
  end
  describe "#acls" do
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
  end
end
