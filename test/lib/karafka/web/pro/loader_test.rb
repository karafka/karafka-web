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
  let(:header_title) { "Karafka Pro - Source Available Commercial Software" }
  let(:header_license) { "License: https://karafka.io/docs/Pro-License-Comm/" }

  Dir[Karafka::Web.gem_root.join("lib", "karafka", "web", "pro", "**/*.*")].each do |pro_file|
    context "when checking #{pro_file}" do
      let(:content) { File.read(pro_file) }

      it { assert_includes(content, header_title) }
      it { assert_includes(content, header_license) }
    end
  end

  pro_path = Karafka::Web.gem_root.join("test", "lib", "karafka", "web", "pro", "**/*.*")

  Dir[pro_path].each do |pro_file|
    context "when checking #{pro_file}" do
      let(:content) { File.read(pro_file) }

      it { assert_includes(content, header_title) }
      it { assert_includes(content, header_license) }
    end
  end

  # Pro integration scenarios run only with a Pro license and must carry the same license
  # header as the Pro code. The full header text is compared, so a tampered header fails too.
  # A Pro scenario is recognised by its pro_ prefix or by the license token it reads, so a
  # Pro scenario without the prefix cannot escape the check.
  loader_src = File.read(Karafka::Web.gem_root.join("lib", "karafka", "web", "pro", "loader.rb"))
  license_header = loader_src[
    /^# Karafka Pro - Source Available Commercial Software.*?# Contact: contact@karafka\.io$/m
  ]

  pro_integrations = Dir[Karafka::Web.gem_root.join("test", "integrations", "*.rb")].select do |file|
    File.basename(file).start_with?("pro_") ||
      File.read(file).include?("KARAFKA_PRO_LICENSE_TOKEN")
  end

  it "finds Pro integration scenarios to check" do
    refute_empty(
      pro_integrations,
      "No Pro integration scenarios found. A Pro scenario needs the pro_ prefix or the " \
      "KARAFKA_PRO_LICENSE_TOKEN."
    )
  end

  pro_integrations.each do |pro_file|
    context "when checking #{pro_file}" do
      let(:content) { File.read(pro_file) }

      it { assert_includes(content, license_header) }
    end
  end

  # Validates that all test files have timing data for parallel test balancing.
  # If this fails, run: bin/collect_timings
  describe "test timings" do
    let(:timings_dir) { Karafka::Web.gem_root.join("test", "timings") }

    describe "regular tests" do
      let(:timings) { JSON.parse(File.read(timings_dir.join("regular.json"))) }

      let(:spec_files) do
        Dir[Karafka::Web.gem_root.join("test", "lib", "karafka", "web", "**", "*_test.rb")]
          .reject { |f| f.include?("/pro/") }
          .map { |f| f.sub("#{Karafka::Web.gem_root}/", "") }
      end

      it "has timing data for all regular test files" do
        timing_keys = timings.keys.map { |k| k.delete_prefix("./") }
        missing = spec_files.reject { |f| timing_keys.include?(f) }

        assert_empty(
          missing,
          "Missing timing data for #{missing.size} files.\n" \
          "Run: bin/collect_timings\n" \
          "Missing:\n  #{missing.join("\n  ")}"
        )
      end
    end

    describe "pro tests" do
      let(:timings) { JSON.parse(File.read(timings_dir.join("pro.json"))) }

      let(:spec_files) do
        Dir[Karafka::Web.gem_root.join("test", "lib", "karafka", "web", "pro", "**", "*_test.rb")]
          .map { |f| f.sub("#{Karafka::Web.gem_root}/", "") }
      end

      it "has timing data for all pro test files" do
        timing_keys = timings.keys.map { |k| k.delete_prefix("./") }
        missing = spec_files.reject { |f| timing_keys.include?(f) }

        assert_empty(
          missing,
          "Missing timing data for #{missing.size} files.\n" \
          "Run: bin/collect_timings\n" \
          "Missing:\n  #{missing.join("\n  ")}"
        )
      end
    end
  end
end
