# frozen_string_literal: true

class SelfProducingMarkingConsumer < Karafka::BaseConsumer
  attr_reader :iterated_payloads, :batch_after_loop

  def consume
    @iterated_payloads = []

    messages.each do |message|
      @iterated_payloads << message.raw_payload
      producer.produce_sync(topic: topic.name, payload: "retry-#{message.raw_payload}")
    end

    @batch_after_loop = [messages.size, messages.metadata.size, messages.last.raw_payload]
    mark_as_consumed(messages.last)
  end
end
