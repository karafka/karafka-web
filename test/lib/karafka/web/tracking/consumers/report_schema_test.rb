# frozen_string_literal: true

describe_current do
  let(:current_version) { Karafka::Web::Schemas::CONSUMERS_REPORTS_VERSION }

  let(:older_version) do
    major, minor, patch = current_version.split(".")
    "#{major}.#{minor.to_i - 1}.#{patch}"
  end

  # A newer minor that sorts below the current version as a string, so a string comparison
  # would classify it as older
  let(:newer_version) do
    major, minor, patch = current_version.split(".")
    "#{major}.#{minor.to_i + 10}.#{patch}"
  end

  describe "#classify" do
    it "returns :current for the current version" do
      assert_equal(:current, described_class.classify(current_version))
    end

    it "returns :older for an older version" do
      assert_equal(:older, described_class.classify(older_version))
    end

    it "returns :newer for a version that is newer although it sorts lower as a string" do
      assert_equal(:newer, described_class.classify(newer_version))
    end

    it "returns :current for a version equal without the trailing zero" do
      assert_equal(:current, described_class.classify(current_version.sub(/\.0\z/, "")))
    end

    it "returns :older for a nil version" do
      assert_equal(:older, described_class.classify(nil))
    end

    it "returns :older for an empty version" do
      assert_equal(:older, described_class.classify(""))
    end

    it "raises for a malformed version" do
      assert_raises(ArgumentError) { described_class.classify("incompatible_version") }
    end
  end

  describe "#current?" do
    it "returns true for the current version" do
      assert(described_class.current?(current_version))
    end

    it "returns false for an older version" do
      refute(described_class.current?(older_version))
    end

    it "returns false for a newer version" do
      refute(described_class.current?(newer_version))
    end

    it "returns false for a version equal without the trailing zero" do
      refute(described_class.current?(current_version.sub(/\.0\z/, "")))
    end

    it "returns false for a nil version" do
      refute(described_class.current?(nil))
    end

    it "returns false for an empty version" do
      refute(described_class.current?(""))
    end

    it "returns false without raising for a malformed version" do
      refute(described_class.current?("incompatible_version"))
    end
  end

  describe "#readable?" do
    it "accepts a missing version, it marks a legacy report" do
      assert(described_class.readable?(nil))
    end

    it "accepts an empty version" do
      assert(described_class.readable?(""))
    end

    it "accepts a well formed version" do
      assert(described_class.readable?("1.8"))
    end

    it "rejects a non string version" do
      refute(described_class.readable?(2))
    end

    it "rejects a malformed version" do
      refute(described_class.readable?("not a version"))
    end

    it "rejects a version with a trailing separator" do
      refute(described_class.readable?("1.8.0-"))
    end
  end

  describe "#renderable?" do
    let(:report) { Fixtures.consumers_reports_json }

    it "accepts a full report with the current schema" do
      assert(described_class.renderable?(report))
    end

    it "accepts a full report with a version equal without the trailing zero" do
      report[:schema_version] = current_version.sub(/\.0\z/, "")

      assert(described_class.renderable?(report))
    end

    it "rejects a current-schema report that fails the ingest contract" do
      report[:consumer_groups] = { cg: {} }

      refute(described_class.renderable?(report))
    end

    context "when the report has only what the registration reads" do
      let(:report) do
        {
          dispatched_at: Time.now.to_f,
          process: { id: "shinra:1:1" }
        }
      end

      it "rejects it with the current schema" do
        report[:schema_version] = current_version

        refute(described_class.renderable?(report))
      end

      it "accepts it with an older schema" do
        report[:schema_version] = older_version

        assert(described_class.renderable?(report))
      end

      it "accepts it with a newer schema" do
        report[:schema_version] = newer_version

        assert(described_class.renderable?(report))
      end

      it "accepts it with no schema version" do
        assert(described_class.renderable?(report))
      end

      it "rejects it with a version equal without the trailing zero" do
        report[:schema_version] = current_version.sub(/\.0\z/, "")

        refute(described_class.renderable?(report))
      end

      it "rejects it with a malformed schema version" do
        report[:schema_version] = "incompatible_version"

        refute(described_class.renderable?(report))
      end

      it "rejects it with a non string schema version" do
        report[:schema_version] = 2

        refute(described_class.renderable?(report))
      end

      it "rejects it with a version with a trailing separator" do
        report[:schema_version] = "1.8.0-"

        refute(described_class.renderable?(report))
      end

      it "rejects it with an older schema and no process id" do
        report[:schema_version] = older_version
        report[:process] = {}

        refute(described_class.renderable?(report))
      end
    end

    it "rejects a nil report" do
      refute(described_class.renderable?(nil))
    end

    it "rejects a report that is not a hash" do
      refute(described_class.renderable?([]))
      refute(described_class.renderable?("x"))
    end
  end
end
