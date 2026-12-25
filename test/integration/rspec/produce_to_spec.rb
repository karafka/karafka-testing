# frozen_string_literal: true

require_relative "../rspec_helper"

RSpec.describe "produce_to" do
  include Karafka::Testing::RSpec::Helpers

  it "delivers only to the targeted consumer" do
    consumer1 = karafka.consumer_for(:test_topic, :test_group)
    consumer2 = karafka.consumer_for(:test_topic, :secondary_group)

    karafka.produce_to(consumer1, '{"event":"click"}')

    expect(consumer1.messages.size).to eq(1)
    expect(consumer1.messages.first.payload).to eq({ "event" => "click" })
    expect(consumer2.messages).to be_empty
  end

  it "delivers with metadata (key and headers)" do
    consumer1 = karafka.consumer_for(:test_topic, :test_group)

    karafka.produce_to(consumer1, '{"x":1}', key: "k1", headers: { "h" => "v" })

    expect(consumer1.messages.first.key).to eq("k1")
    expect(consumer1.messages.first.headers).to eq({ "h" => "v" })
  end

  it "takes the batch and consumer partition from the consumer's own topic" do
    consumer1 = karafka.consumer_for(:test_topic, :test_group)
    consumer2 = karafka.consumer_for(:other_topic)

    karafka.produce_to(consumer1, '{"x":1}', partition: 3)
    karafka.produce_to(consumer2, '{"x":2}')

    expect(consumer1.messages.metadata.partition).to eq(3)
    expect(consumer1.partition).to eq(3)
    expect(consumer2.messages.metadata.partition).to eq(0)
    expect(consumer2.partition).to eq(0)
  end

  it "allows the consumer to process the batch via #consume" do
    test_consumer = karafka.consumer_for(:test_topic, :test_group)
    karafka.produce_to(test_consumer, '{"key":"value"}')
    test_consumer.consume
    expect(test_consumer.consumed_payloads).to eq([{ "key" => "value" }])
  end
end
