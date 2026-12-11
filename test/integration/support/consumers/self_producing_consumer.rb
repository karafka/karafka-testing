# frozen_string_literal: true

class SelfProducingConsumer < Karafka::BaseConsumer
  attr_reader :iterated_payloads

  def initialize
    super
    @iterated_payloads = []
  end

  def consume
    messages.each do |message|
      @iterated_payloads << message.raw_payload
      producer.produce_sync(topic: topic.name, payload: "retry-#{message.raw_payload}")
    end
  end
end
