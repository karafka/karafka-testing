# frozen_string_literal: true

class SelfProducingRaisingConsumer < Karafka::BaseConsumer
  def consume
    messages.each do |message|
      producer.produce_sync(topic: topic.name, payload: "retry-#{message.raw_payload}")
    end

    raise "boom"
  end
end
