# frozen_string_literal: true

require_relative "../rspec_helper"

RSpec.describe "consumer_for" do
  include Karafka::Testing::RSpec::Helpers

  it "returns an instance of the configured consumer class" do
    consumer = karafka.consumer_for(:test_topic, :test_group)
    expect(consumer).to be_a(TestConsumer)
  end

  it "assigns the correct topic to the consumer" do
    consumer = karafka.consumer_for(:test_topic, :test_group)
    expect(consumer.topic.name).to eq("test_topic")
  end

  it "provides a mock client on the consumer" do
    consumer = karafka.consumer_for(:test_topic, :test_group)
    expect(consumer.client).to be_a(Karafka::Testing::SpecConsumerClient)
  end

  it "assigns a producer to the consumer" do
    consumer = karafka.consumer_for(:test_topic, :test_group)
    expect(consumer.producer).to eq(Karafka::App.producer)
  end

  it "raises TopicNotFoundError for a non-existent topic" do
    expect { karafka.consumer_for(:nonexistent_topic) }
      .to raise_error(Karafka::Testing::Errors::TopicNotFoundError)
  end

  it "raises TopicInManyConsumerGroupsError without group disambiguation" do
    expect { karafka.consumer_for(:test_topic) }
      .to raise_error(Karafka::Testing::Errors::TopicInManyConsumerGroupsError)
  end

  it "works with consumer group disambiguation" do
    consumer = karafka.consumer_for(:test_topic, :secondary_group)
    expect(consumer).to be_a(OtherConsumer)
    expect(consumer.topic.name).to eq("test_topic")
  end

  it "raises ConsumerGroupNotFoundError for a non-existent group" do
    expect { karafka.consumer_for(:test_topic, :nonexistent_group) }
      .to raise_error(Karafka::Testing::Errors::ConsumerGroupNotFoundError)
  end

  it "gives the consumer an empty batch before the first produce" do
    consumer = karafka.consumer_for(:test_topic, :test_group)

    expect(consumer.messages).to be_empty
    expect(consumer.messages.metadata.topic).to eq("test_topic")
    expect(consumer.messages.metadata.partition).to eq(0)
    expect(consumer.messages.metadata.size).to eq(0)
  end

  it "lets hooks read messages before the first produce, then delivers the real batch" do
    consumer = karafka.consumer_for(:batch_size_topic)

    consumer.tick
    consumer.eofed
    consumer.revoked
    consumer.shutdown
    consumer.consume

    karafka.produce('{"n":1}', partition: 3)
    karafka.produce('{"n":2}', partition: 3)
    consumer.consume

    expect(consumer.batch_sizes).to eq([0, 0, 0, 0, 0, 2])
    expect(consumer.messages.map(&:payload)).to eq([{ "n" => 1 }, { "n" => 2 }])
    expect(consumer.messages.metadata.partition).to eq(3)
    expect(consumer.messages.map(&:offset)).to eq([0, 1])
  end
end
