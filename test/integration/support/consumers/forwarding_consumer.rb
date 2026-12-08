# frozen_string_literal: true

class ForwardingConsumer < Karafka::BaseConsumer
  def consume
    producer.produce_many_sync(
      messages.map { |message| { topic: "test_topic", payload: message.raw_payload } }
    )
  end
end
