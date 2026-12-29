# frozen_string_literal: true

# Runs the RSpec helpers with Karafka Pro. Run in its own CI job, because the other RSpec
# integration specs load Karafka without Pro.

require_relative "../pro_helper"
require "karafka/testing/rspec/helpers"

RSpec.describe TickSelfProducingConsumer do
  include Karafka::Testing::RSpec::Helpers

  subject(:consumer) { karafka.consumer_for(:tick_self_producing_topic) }

  it "finishes and does not extend the batch being iterated" do
    karafka.produce('{"n":1}')
    karafka.produce('{"n":2}')

    consumer.consume
    consumer.tick

    expect(consumer.iterated_payloads).to eq(['{"n":1}', '{"n":2}'])
    expect(consumer.messages_size_after_loop).to eq(2)
  end

  it "keeps the produced messages visible after tick" do
    karafka.produce('{"n":1}')

    consumer.consume
    consumer.tick

    expect(consumer.messages.map(&:raw_payload)).to eq(['{"n":1}', 'retry-{"n":1}'])
    expect(consumer.messages.map(&:offset)).to eq([0, 1])
  end
end
