# frozen_string_literal: true

require_relative "../rspec_helper"

RSpec.describe "producing to the own topic" do
  include Karafka::Testing::RSpec::Helpers

  subject(:consumer) { karafka.consumer_for(:self_producing_topic) }

  it "finishes and does not extend the batch being iterated" do
    karafka.produce('{"n":1}')
    karafka.produce('{"n":2}')

    consuming = Thread.new { consumer.consume }
    finished = consuming.join(5)
    consuming.kill

    expect(finished).to eq(consuming)
    expect(consumer.iterated_payloads).to eq(['{"n":1}', '{"n":2}'])
  end

  it "keeps the produced messages visible after consume" do
    karafka.produce('{"n":1}')

    consuming = Thread.new { consumer.consume }
    finished = consuming.join(5)
    consuming.kill

    expect(finished).to eq(consuming)
    expect(consumer.messages.map(&:raw_payload)).to eq(['{"n":1}', 'retry-{"n":1}'])
    expect(consumer.messages.map(&:offset)).to eq([0, 1])
    expect(karafka.consumer_messages.map(&:raw_payload)).to eq(['{"n":1}', 'retry-{"n":1}'])
    expect(karafka.produced_messages.map { |m| m[:payload] }).to eq(['{"n":1}', 'retry-{"n":1}'])
  end

  it "grows the batch when the consumer produces to its own topic after the loop" do
    post_loop = karafka.consumer_for(:post_loop_producing_topic)
    karafka.produce('{"n":1}', topic: "post_loop_producing_topic")
    karafka.produce('{"n":2}', topic: "post_loop_producing_topic")

    post_loop.consume

    expect(post_loop.messages.map(&:raw_payload))
      .to eq(['{"n":1}', '{"n":2}', 'retry-{"n":1}', 'retry-{"n":2}'])
    expect(post_loop.messages.map(&:offset)).to eq([0, 1, 2, 3])
  end

  context "with a second consumer that got its messages first" do
    let(:other) { karafka.consumer_for(:other_topic) }

    it "finishes when the batch is separate from the shared buffer" do
      other
      karafka.produce('{"n":0}', topic: "other_topic")
      karafka.produce('{"n":1}', topic: "self_producing_topic")

      consuming = Thread.new { consumer.consume }
      finished = consuming.join(5)
      consuming.kill

      expect(finished).to eq(consuming)
      expect(consumer.iterated_payloads).to eq(['{"n":1}'])
      expect(consumer.messages.map(&:raw_payload)).to eq(['{"n":1}', 'retry-{"n":1}'])
      expect(other.messages.map(&:raw_payload)).to eq(['{"n":0}'])
    end
  end
end
