# frozen_string_literal: true

Karafka::App.setup do |config|
  config.kafka = { "bootstrap.servers": "localhost:9092" }
  config.group_id = "test_group"
end

Karafka::App.routes.draw do
  topic :test_topic do
    consumer TestConsumer
  end

  topic :other_topic do
    consumer OtherConsumer
  end

  topic :pausing_topic do
    consumer PausingConsumer
  end

  topic :marking_topic do
    consumer MarkingConsumer
  end

  topic :forwarding_topic do
    consumer ForwardingConsumer
  end

  topic :per_message_forwarding_topic do
    consumer PerMessageForwardingConsumer
  end

  topic :self_producing_topic do
    consumer SelfProducingConsumer
  end

  topic :post_loop_producing_topic do
    consumer PostLoopProducingConsumer
  end

  topic :self_producing_marking_topic do
    consumer SelfProducingMarkingConsumer
  end

  topic :self_producing_raising_topic do
    consumer SelfProducingRaisingConsumer
  end

  topic :self_producing_clearing_topic do
    consumer SelfProducingClearingConsumer
  end

  topic :shutdown_self_producing_topic do
    consumer ShutdownSelfProducingConsumer
  end

  topic :revoked_self_producing_topic do
    consumer RevokedSelfProducingConsumer
  end

  topic :eofed_self_producing_topic do
    consumer EofedSelfProducingConsumer
  end

  topic :consume_calling_shutdown_topic do
    consumer ConsumeCallingShutdownConsumer
  end

  topic :revoked_calling_shutdown_topic do
    consumer RevokedCallingShutdownConsumer
  end

  topic :batch_size_topic do
    consumer BatchSizeConsumer
  end

  consumer_group :secondary_group do
    topic :test_topic do
      consumer OtherConsumer
    end
  end
end
