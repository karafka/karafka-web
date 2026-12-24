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
  let(:config) { Karafka::Web.config }
  let(:store) { Karafka::Web::Pro::Settings::Store }
  let(:settings) { {} }

  before do
    config.ui.settings.active = true
    store.stubs(:current).returns({ version: 1, settings: settings })
  end

  after do
    config.ui.settings.active = false
    config.commanding.active = false
    config.ui.topics.management.active = true
  end

  describe "#commanding?" do
    context "when the boot config has it on" do
      before { config.commanding.active = true }

      context "when the settings store nothing" do
        it { assert(described_class.commanding?) }
      end

      context "when the settings store false" do
        let(:settings) { { commanding: { active: false } } }

        it { refute(described_class.commanding?) }
      end

      context "when the settings store true" do
        let(:settings) { { commanding: { active: true } } }

        it { assert(described_class.commanding?) }
      end

      context "when the runtime settings are off" do
        before do
          config.ui.settings.active = false
          store.stubs(:current).returns(nil)
        end

        let(:settings) { { commanding: { active: false } } }

        it { assert(described_class.commanding?) }
      end
    end

    context "when the boot config has it off" do
      before { config.commanding.active = false }

      let(:settings) { { commanding: { active: true } } }

      it { refute(described_class.commanding?) }
    end
  end

  describe "#commanding_off_at_runtime?" do
    context "when the boot config has it on and the settings turned it off" do
      before { config.commanding.active = true }

      let(:settings) { { commanding: { active: false } } }

      it { assert(described_class.commanding_off_at_runtime?) }
    end

    context "when the boot config has it off" do
      before { config.commanding.active = false }

      let(:settings) { { commanding: { active: false } } }

      it { refute(described_class.commanding_off_at_runtime?) }
    end

    context "when the settings did not turn it off" do
      before { config.commanding.active = true }

      it { refute(described_class.commanding_off_at_runtime?) }
    end
  end

  describe "#commanding!" do
    context "when the settings turned commanding off" do
      before { config.commanding.active = true }

      let(:settings) { { commanding: { active: false } } }

      it "expect to raise" do
        assert_raises(Karafka::Web::Errors::Ui::ForbiddenError) { described_class.commanding! }
      end
    end
  end

  describe "#topics_management?" do
    context "when the boot config has it on" do
      before { config.ui.topics.management.active = true }

      context "when the settings store nothing" do
        it { assert(described_class.topics_management?) }
      end

      context "when the settings store false" do
        let(:settings) { { ui: { topics: { management: { active: false } } } } }

        it { refute(described_class.topics_management?) }
      end
    end

    context "when the boot config has it off" do
      before { config.ui.topics.management.active = false }

      it { refute(described_class.topics_management?) }

      context "when the settings store true" do
        let(:settings) { { ui: { topics: { management: { active: true } } } } }

        it "expect the boot config to keep it off" do
          refute(described_class.topics_management?)
        end
      end
    end
  end

  describe "#topics_management!" do
    context "when the settings turned topics management off" do
      before { config.ui.topics.management.active = true }

      let(:settings) { { ui: { topics: { management: { active: false } } } } }

      it "expect to raise" do
        assert_raises(Karafka::Web::Errors::Ui::ForbiddenError) { described_class.topics_management! }
      end
    end
  end

  describe "#topics_management_off_at_runtime?" do
    context "when the boot config has it on and the settings turned it off" do
      before { config.ui.topics.management.active = true }

      let(:settings) { { ui: { topics: { management: { active: false } } } } }

      it { assert(described_class.topics_management_off_at_runtime?) }
    end

    context "when the boot config has it off" do
      before { config.ui.topics.management.active = false }

      let(:settings) { { ui: { topics: { management: { active: false } } } } }

      it { refute(described_class.topics_management_off_at_runtime?) }
    end
  end
end
