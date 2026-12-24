# frozen_string_literal: true

class PostLoopProducingConsumer < Karafka::BaseConsumer
  attr_reader :iterated_payloads, :batch_after_loop

  def consume
    @iterated_payloads = messages.map(&:raw_payload)
    @iterated_payloads.each do |payload|
      producer.produce_sync(topic: topic.name, payload: "retry-#{payload}")
    end

    @batch_after_loop = [messages.size, messages.metadata.size, messages.last.raw_payload]
  end
end
