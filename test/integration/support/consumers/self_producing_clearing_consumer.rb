# frozen_string_literal: true

class SelfProducingClearingConsumer < Karafka::BaseConsumer
  # Hook the spec sets to run between the self-produce and the raise
  attr_accessor :mid_consume

  def consume
    producer.produce_sync(topic: topic.name, payload: "retry")

    mid_consume&.call

    raise "orig"
  end
end
