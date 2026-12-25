# frozen_string_literal: true

require_relative "../rspec_helper"

RSpec.describe ForwardingConsumer do
  include Karafka::Testing::RSpec::Helpers

  let(:target) { karafka.consumer_for(:test_topic, :test_group) }

  context "with subject(:consumer)" do
    subject(:consumer) { karafka.consumer_for(:forwarding_topic) }

    it "delivers produce_to another consumer to that consumer" do
      karafka.produce_to(target, '{"n":1}')

      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(consumer.messages).to be_empty
    end

    it "delivers a message for another consumer's topic to that consumer" do
      target
      karafka.produce('{"n":1}', topic: "test_topic")

      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(consumer.messages).to be_empty
    end

    it "still delivers a message without a topic to the subject" do
      target
      karafka.produce('{"n":1}')

      expect(consumer.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(target.messages).to be_empty
    end

    it "delivers what the subject produces to the consumer of that topic" do
      target
      karafka.produce('{"n":1}')
      karafka.produce('{"n":2}')
      consumer.consume

      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }, { "n" => 2 }])
      target.consume
      expect(target.consumed_payloads).to eq([{ "n" => 1 }, { "n" => 2 }])
    end

    it "does not deliver a message for a topic of many consumers without a consumer group" do
      target
      other_group = karafka.consumer_for(:test_topic, :secondary_group)
      karafka.produce('{"n":1}', topic: "test_topic")

      expect(target.messages).to be_empty
      expect(other_group.messages).to be_empty
    end
  end

  context "with subject(:consumer) that produces for each message" do
    subject(:consumer) { karafka.consumer_for(:per_message_forwarding_topic) }

    it "delivers what the subject produces to the consumer of that topic" do
      target
      karafka.produce('{"n":1}')
      karafka.produce('{"n":2}')

      consuming = Thread.new { consumer.consume }
      finished = consuming.join(5)
      consuming.kill

      expect(finished).to eq(consuming)
      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }, { "n" => 2 }])
      expect(consumer.messages.map(&:payload)).to eq([{ "n" => 1 }, { "n" => 2 }])
      expect(karafka.consumer_messages.size).to eq(4)
    end
  end

  context "without a spec consumer" do
    let(:router) { karafka.consumer_for(:per_message_forwarding_topic) }

    it "delivers what a consumer produces for each message to the consumer of that topic" do
      router
      target
      karafka.produce('{"n":1}', topic: "per_message_forwarding_topic")

      consuming = Thread.new { router.consume }
      finished = consuming.join(5)
      consuming.kill

      expect(finished).to eq(consuming)
      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }])
    end
  end

  context "with subject(:consumer) of a topic in many consumer groups" do
    subject(:consumer) { karafka.consumer_for(:test_topic, :test_group) }

    let(:other_group) { karafka.consumer_for(:test_topic, :secondary_group) }

    it "delivers produce_to the other consumer group to its consumer" do
      karafka.produce_to(other_group, '{"n":1}')

      expect(other_group.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(consumer.messages).to be_empty
    end

    it "delivers a message without a consumer group to the subject" do
      other_group
      karafka.produce('{"n":1}', topic: "test_topic")

      expect(consumer.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(other_group.messages).to be_empty
    end
  end

  context "with an implicit subject of a topic in many consumer groups" do
    subject { karafka.consumer_for(:test_topic, :test_group) }

    let(:other_group) { karafka.consumer_for(:test_topic, :secondary_group) }

    it "delivers a message without a consumer group to the subject" do
      other_group
      karafka.produce('{"n":1}', topic: "test_topic")

      expect(subject.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(other_group.messages).to be_empty
    end
  end

  context "with subject(:consumer) that is not a Karafka consumer" do
    subject(:consumer) { "not a consumer" }

    it "delivers a message for a consumer's topic to that consumer" do
      target
      karafka.produce('{"n":1}', topic: "test_topic")

      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }])
    end
  end

  context "with an implicit subject" do
    subject { karafka.consumer_for(:forwarding_topic) }

    it "delivers produce_to another consumer to that consumer" do
      karafka.produce_to(target, '{"n":1}')

      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(subject.messages).to be_empty
    end

    it "delivers a message for another consumer's topic to that consumer" do
      target
      karafka.produce('{"n":1}', topic: "test_topic")

      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }])
      expect(subject.messages).to be_empty
    end

    it "delivers what the subject produces to the consumer of that topic" do
      target
      karafka.produce('{"n":1}')
      subject.consume

      expect(target.messages.map(&:payload)).to eq([{ "n" => 1 }])
    end
  end
end
