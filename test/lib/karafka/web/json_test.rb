# frozen_string_literal: true

describe_current do
  let(:data) { { name: "test", values: [1, 2.5, nil, true] } }

  describe ".generate" do
    it "expect to generate compact JSON" do
      assert_equal('{"name":"test","values":[1,2.5,null,true]}', described_class.generate(data))
    end
  end

  describe ".generate with tracking tags" do
    let(:tags) { Karafka::Core::Taggable::Tags.new }
    let(:tagged) { { tags: tags, id: 1 } }

    before do
      tags.add(:role, "worker")
      tags.add(:attempt, "attempt: 2")
    end

    it "expect to generate process, details and jobs tags as arrays" do
      payload = { process: tagged, details: tagged, jobs: [{ id: 2 }, tagged], other: 1 }
      untagged = { tags: ["worker", "attempt: 2"], id: 1 }

      assert_equal(
        { process: untagged, details: untagged, jobs: [{ id: 2 }, untagged], other: 1 },
        described_class.parse(described_class.generate(payload), symbolize_names: true)
      )
    end

    it "expect not to call Tags#to_json" do
      tags.expects(:to_json).never

      described_class.generate(process: tagged, details: tagged, jobs: [{ id: 2 }, tagged])
    end

    it "expect not to change the hash it got" do
      payload = { process: tagged }

      described_class.generate(payload)

      assert_same(tags, payload[:process][:tags])
    end

    it "expect to generate tags as arrays when only a job holds Tags" do
      tags.expects(:to_json).never

      assert_equal(
        '{"process":{"id":1},"jobs":[{"id":2},{"tags":["worker","attempt: 2"],"id":1}]}',
        described_class.generate(process: { id: 1 }, jobs: [{ id: 2 }, tagged])
      )
    end

    it "expect not to copy a hash whose process, details and jobs hold no Tags" do
      payload = { process: { id: 1 }, details: { tags: %w[a] }, jobs: [{ id: 2 }] }
      payload.expects(:merge).never

      assert_equal('{"process":{"id":1},"details":{"tags":["a"]},"jobs":[{"id":2}]}', described_class.generate(payload))
    end

    it "expect to keep tags that are not Tags as they are" do
      payload = { process: { tags: "a" }, details: { tags: %w[b] }, jobs: ["c"] }

      assert_equal('{"process":{"tags":"a"},"details":{"tags":["b"]},"jobs":["c"]}', described_class.generate(payload))
    end

    it "expect not to convert tags outside of the process, details and jobs keys" do
      payload = { tags: tags }
      tags.expects(:to_json).returns('"t"')

      assert_equal('{"tags":"t"}', described_class.generate(payload))
    end
  end

  describe ".pretty_generate" do
    it "expect to generate the same JSON as ::JSON.pretty_generate" do
      assert_equal(::JSON.pretty_generate(data), described_class.pretty_generate(data))
    end
  end

  describe ".parse" do
    it "expect to parse JSON with the given options" do
      assert_equal(data, described_class.parse(described_class.generate(data), symbolize_names: true))
    end

    it "expect to parse JSON without options" do
      assert_equal({ "a" => 1 }, described_class.parse('{"a":1}'))
    end

    it "expect ParserError to be the json gem one" do
      assert_same(::JSON::ParserError, described_class::ParserError)
    end

    it "expect to raise its ParserError on invalid JSON" do
      assert_raises(described_class::ParserError) { described_class.parse("invalid") }
    end
  end

  describe "JSON generation in lib" do
    let(:lib_files) { Dir[Karafka::Web.gem_root.join("lib", "**", "*.{rb,erb}")] }

    it "expect not to use #to_json, which ActiveSupport overrides" do
      offenders = lib_files.select do |file|
        File.readlines(file).any? { |line| !line.match?(/\A\s*(#|<%#)/) && line.match?(/\bto_json\b/) }
      end

      assert_operator(lib_files.size, :>, 100)
      assert_empty(offenders)
    end

    it "expect not to reference ::JSON outside of Karafka::Web::Json" do
      json_proxy = Karafka::Web.gem_root.join("lib", "karafka", "web", "json.rb").to_s

      offenders = (lib_files - [json_proxy]).select do |file|
        source = File.read(file)
        source = ERB.new(source).src if file.end_with?(".erb")

        Ripper.lex(source).any? { |(_, type, token)| type == :on_const && token == "JSON" }
      end

      assert_includes(lib_files, json_proxy)
      assert_empty(offenders)
    end
  end
end
