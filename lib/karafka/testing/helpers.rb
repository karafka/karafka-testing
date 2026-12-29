# frozen_string_literal: true

module Karafka
  module Testing
    # Common helper methods that are shared in between RSpec and Minitest
    module Helpers
      class << self
        # Finds all the routing topics matching requested topic within all topics or within
        # provided consumer group based on name
        #
        # @param topic_name [String] requested topic name
        # @param requested_consumer_group [String] requested consumer group or nil to look in all
        # @return [Array<Karafka::Routing::Topic>] all matching topics
        #
        # @note Since we run the lookup on subscription groups, the search will automatically
        #   expand with matching patterns
        def karafka_consumer_find_candidate_topics(topic_name, requested_consumer_group)
          subscription_groups = karafka_consumer_find_subscription_groups(requested_consumer_group)

          candidate_topics = []

          subscription_groups.each do |group|
            topic = group.topics.find(topic_name.to_s)

            next unless topic

            candidate_topics << topic
          rescue Karafka::Errors::TopicNotFoundError
            # Skip groups that don't have the requested topic
            next
          end

          # Remove duplicate topics from multiplexed subscriptions
          # (Multiplexed subscriptions share the same name, and during testing
          # there's no parallel execution anyway, so we only need the first one)
          candidate_topics.uniq { |topic| topic.subscription_group.name }
        end

        # Checks if the message targets a given consumer. Users may want to test other things
        # (models producing messages for example) and in their case consumer will not be a consumer
        #
        # @param consumer [Object] consumer reference
        # @param message [Hash] the message being routed
        # @return [Boolean] true if the message targets this consumer
        def karafka_consumer_for_message?(consumer, message)
          return false unless consumer.is_a?(Karafka::BaseConsumer)
          return false unless message[:topic] == consumer.topic.name

          !message[:consumer_group] ||
            message[:consumer_group].to_s == consumer.topic.consumer_group.name
        end

        # Checks if a spec consumer is currently inside a tracked hook (`#consume`, `#eofed`,
        # `#revoked`, `#shutdown` or Pro `#tick`). Only consumers carrying
        # `SpecConsumerConsume` are tracked.
        #
        # @param consumer_obj [Object] consumer reference
        # @return [Boolean] true while a tracked hook of the consumer runs
        def karafka_consumer_consuming?(consumer_obj)
          consumer_obj.is_a?(SpecConsumerConsume) && !consumer_obj._karafka_batch_state.nil?
        end

        # Delivers a built message to the batch of a consumer. A consumer producing to its
        # own topic from inside a tracked hook must not extend the batch it is iterating, as
        # a real batch never grows while the hook runs: the first such message detaches the
        # batch from the array being iterated with one copy, later ones append to the copy.
        # The consumer keeps reading the batch as fetched until the hook returns;
        # `karafka_batch_flush` then rebuilds its messages from the detached batch.
        #
        # @param consumer_obj [Karafka::BaseConsumer] consumer receiving the message
        # @param batch [Array<Karafka::Messages::Message>] current batch of this consumer
        # @param buffer [Array<Karafka::Messages::Message>] messages delivered to all consumers
        # @param karafka_message [Karafka::Messages::Message] message to deliver
        # @return [Array<Array>] the batch and the buffer the caller needs to keep
        # @note Only a consumer carrying `SpecConsumerConsume` is tracked around its hooks;
        #   a consumer without the module is delivered to on the outside-hook path.
        def karafka_batch_attach(consumer_obj, batch, buffer, karafka_message)
          if consumer_obj.is_a?(SpecConsumerConsume) &&
              consumer_obj._karafka_batch_state == :consuming
            detached = batch.dup
            if batch.equal?(buffer)
              buffer = detached
            else
              buffer << karafka_message
            end

            consumer_obj._karafka_batch_state = :detached
            consumer_obj._karafka_detached_batch = detached
            detached << karafka_message
            batch = detached
          else
            buffer << karafka_message
            batch << karafka_message unless batch.equal?(buffer)
          end

          [batch, buffer]
        end

        # Rebuilds the messages of a consumer whose batch grew while it was inside a
        # tracked hook, so messages it produced to its own topic show up only after the
        # hook returns, as in a real run. Does nothing when nothing was produced.
        # The batch partition is the one the first delivered message fixed, which the
        # consumer carries; `batch.first` can differ once the spec cleared the buffer.
        #
        # @param consumer_obj [Karafka::BaseConsumer] consumer that just left a tracked hook
        # @return [Karafka::Messages::Messages, nil] the rebuilt messages or nil when
        #   nothing was produced
        def karafka_batch_flush(consumer_obj)
          batch = consumer_obj._karafka_detached_batch
          return nil unless batch

          consumer_obj._karafka_detached_batch = nil

          batch_metadata = Karafka::Messages::Builders::BatchMetadata.call(
            batch,
            consumer_obj.topic,
            consumer_obj.partition,
            Time.now
          )

          consumer_obj.messages = Karafka::Messages::Messages.new(batch, batch_metadata)
        end

        # Builds a coordinator for given topic partition, as a consumer gets in a real run
        #
        # @param topic [Karafka::Routing::Topic] topic of the consumer
        # @param partition [Integer] partition the consumer works on
        # @return [Karafka::Processing::ConsumerGroups::Coordinator] coordinator for the partition
        def karafka_build_coordinator(topic, partition)
          coordinator = Karafka::Processing::CoordinatorsBuffer
            .new(Karafka::Routing::Topics.new([topic]))
            .find_or_create(topic.name, partition)

          coordinator.seek_offset = 0
          coordinator
        end

        # Builds an empty messages batch for a consumer, as a real run gives it before the first
        # batch, so hooks that can run without a batch (`#tick`, `#revoked`, `#shutdown`, `#eofed`)
        # read an empty batch instead of nil.
        #
        # @param topic [Karafka::Routing::Topic] topic of the consumer
        # @param partition [Integer] partition the consumer works on
        # @return [Karafka::Messages::Messages] empty messages batch for the topic partition
        def karafka_build_empty_messages(topic, partition)
          Karafka::Messages::Builders::Messages.call([], topic, partition, Time.now)
        end

        # Finds subscription groups from the requested consumer group or selects all if no
        # consumer group specified
        # @param requested_consumer_group [String] requested consumer group or nil to look in all
        # @return [Array<Karafka::Routing::SubscriptionGroup>] requested subscription groups
        def karafka_consumer_find_subscription_groups(requested_consumer_group)
          if requested_consumer_group && !requested_consumer_group.empty?
            ::Karafka::App
              .subscription_groups
              # Find matching consumer group
              .find { |cg, _sgs| cg.name == requested_consumer_group.to_s }
              # Raise error if not found
              .then do |cg|
                cg || raise(Errors::ConsumerGroupNotFoundError, requested_consumer_group)
                # Since lookup was on a hash, get the value, that is subscription groups
                cg.last
              end
          else
            ::Karafka::App
              .subscription_groups
              .values
              .flatten
          end
        end
      end
    end
  end
end
