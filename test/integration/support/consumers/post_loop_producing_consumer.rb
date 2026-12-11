# frozen_string_literal: true

class PostLoopProducingConsumer < Karafka::BaseConsumer
  def consume
    retries = messages.map { |message| "retry-#{message.raw_payload}" }
    retries.each { |payload| producer.produce_sync(topic: topic.name, payload: payload) }
  end
end
