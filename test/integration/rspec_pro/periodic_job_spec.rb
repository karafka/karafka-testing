# frozen_string_literal: true

# Runs the RSpec helpers with Karafka Pro. Run in its own CI job, because the other RSpec
# integration specs load Karafka without Pro.

require_relative "../pro_helper"
require "karafka/testing/rspec/helpers"

RSpec.describe BatchSizeConsumer do
  include Karafka::Testing::RSpec::Helpers

  subject(:consumer) { karafka.consumer_for(:periodic_topic) }

  it "sees no messages on a tick before the first produce" do
    consumer.tick

    expect(consumer.batch_sizes).to eq([0])
  end

  it "sees the produced message on consume and on a later tick" do
    karafka.produce('{"n":1}')

    consumer.consume
    consumer.tick

    expect(consumer.batch_sizes).to eq([1, 1])
  end
end
