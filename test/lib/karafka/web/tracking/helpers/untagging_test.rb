# frozen_string_literal: true

describe_current do
  let(:untagger) do
    helper = described_class

    Class
      .new { include(helper) }
      .new
  end

  let(:tags) { Karafka::Core::Taggable::Tags.new }
  let(:tagged) { { tags: tags, id: 1 } }

  before do
    tags.add(:role, "worker")
    tags.add(:attempt, "attempt: 2")
  end

  describe "#untag" do
    it "expect to turn process, details and jobs tags into arrays" do
      payload = { process: tagged, details: tagged, jobs: [{ id: 2 }, tagged], other: 1 }
      untagged = { tags: ["worker", "attempt: 2"], id: 1 }

      assert_equal(
        { process: untagged, details: untagged, jobs: [{ id: 2 }, untagged], other: 1 },
        untagger.untag(payload)
      )
    end

    it "expect the result to be generated without calling Tags#to_json" do
      tags.expects(:to_json).never

      assert_equal(
        '{"process":{"tags":["worker","attempt: 2"],"id":1},"details":{"tags":["worker","attempt: 2"],"id":1}}',
        Karafka::Web::Json.generate(untagger.untag(process: tagged, details: tagged))
      )
    end

    it "expect not to change the hash it got" do
      payload = { process: tagged }

      untagger.untag(payload)

      assert_same(tags, payload[:process][:tags])
    end

    it "expect to turn tags into arrays when only a job holds Tags" do
      tags.expects(:to_json).never

      assert_equal(
        '{"process":{"id":1},"jobs":[{"id":2},{"tags":["worker","attempt: 2"],"id":1}]}',
        Karafka::Web::Json.generate(untagger.untag(process: { id: 1 }, jobs: [{ id: 2 }, tagged]))
      )
    end

    it "expect to turn tags into arrays when only the process holds Tags" do
      tags.expects(:to_json).never

      assert_equal(
        '{"process":{"tags":["worker","attempt: 2"],"id":1},"details":{"id":2},"jobs":[{"id":3}]}',
        Karafka::Web::Json.generate(untagger.untag(process: tagged, details: { id: 2 }, jobs: [{ id: 3 }]))
      )
    end

    it "expect to turn tags into arrays when only the details hold Tags" do
      tags.expects(:to_json).never

      assert_equal(
        '{"process":{"id":1},"details":{"tags":["worker","attempt: 2"],"id":1}}',
        Karafka::Web::Json.generate(untagger.untag(process: { id: 1 }, details: tagged))
      )
    end

    it "expect to return the same hash when its process, details and jobs hold no Tags" do
      payload = { process: { id: 1 }, details: { tags: %w[a] }, jobs: [{ id: 2 }] }
      payload.expects(:merge).never

      assert_same(payload, untagger.untag(payload))
    end

    it "expect to return the same hash when it has no process, details or jobs" do
      payload = { name: "test" }

      assert_same(payload, untagger.untag(payload))
    end

    it "expect to keep tags that are not Tags as they are" do
      payload = { process: { tags: "a" }, details: { tags: %w[b] }, jobs: ["c"] }

      assert_equal({ process: { tags: "a" }, details: { tags: %w[b] }, jobs: ["c"] }, untagger.untag(payload))
    end

    it "expect not to convert tags outside of the process, details and jobs keys" do
      payload = { tags: tags }

      assert_same(tags, untagger.untag(payload)[:tags])
    end
  end
end
