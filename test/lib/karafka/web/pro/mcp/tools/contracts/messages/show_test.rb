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
  let(:params) { { topic_name: "app_events", partition: 0, offset: 10 } }

  it { assert_predicate(contract.call(params), :success?) }
  it { refute_predicate(contract.call(params.except(:offset)), :success?) }
  it { refute_predicate(contract.call(params.except(:topic_name)), :success?) }
  it { refute_predicate(contract.call(params.except(:partition)), :success?) }
  it { refute_predicate(contract.call(params.merge(topic_name: "invalid topic!")), :success?) }
  it { refute_predicate(contract.call(params.merge(partition: -1)), :success?) }
  it { refute_predicate(contract.call(params.merge(partition: "0")), :success?) }
  it { refute_predicate(contract.call(params.merge(offset: -1)), :success?) }
  it { refute_predicate(contract.call(params.merge(offset: "10")), :success?) }
  it { refute_predicate(contract.call(params.merge(key: "a")), :success?) }
end
