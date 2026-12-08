# frozen_string_literal: true

class PerMessageForwardingConsumer < Karafka::BaseConsumer
  def consume
    messages.each do |message|
      producer.produce_sync(topic: "test_topic", payload: message.raw_payload)
    end
  end
end
