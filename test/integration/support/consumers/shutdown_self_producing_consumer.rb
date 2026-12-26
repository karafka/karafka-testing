# frozen_string_literal: true

class ShutdownSelfProducingConsumer < Karafka::BaseConsumer
  # Bound the iteration so a batch that grows while iterated fails the spec instead of
  # hanging it
  MAX_ITERATIONS = 10

  attr_reader :iterated_payloads, :messages_size_after_loop

  def initialize
    super
    @iterated_payloads = []
  end

  def consume
  end

  def shutdown
    messages.each do |message|
      raise "self-produce loop in shutdown" if @iterated_payloads.size >= MAX_ITERATIONS

      @iterated_payloads << message.raw_payload
      producer.produce_sync(topic: topic.name, payload: "retry-#{message.raw_payload}")
    end

    @messages_size_after_loop = messages.size
  end
end
