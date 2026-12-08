# frozen_string_literal: true

require "waterdrop"
require "karafka/testing"
require "karafka/testing/errors"
require "karafka/testing/helpers"
require "karafka/testing/spec_consumer_client"
require "karafka/testing/spec_consumer_resume"
require "karafka/testing/pro/injector"
require "karafka/testing/spec_producer_client"
require "karafka/testing/rspec/proxy"

module Karafka
  module Testing
    # All the things related to extra functionalities needed to easier spec out
    # Karafka things using RSpec
    module RSpec
      # RSpec helpers module that needs to be included
      module Helpers
        # Map to convert dispatch attributes into their "delivery" format, since we bypass Kafka
        METADATA_DISPATCH_MAPPINGS = {
          raw_key: :key,
          raw_headers: :headers
        }.freeze

        private_constant :METADATA_DISPATCH_MAPPINGS

        class << self
          # Adds all the needed extra functionalities to the rspec group
          # @param base [Class] RSpec example group we want to extend
          def included(base)
            # RSpec local reference to Karafka proxy that allows us to build the consumer instance
            base.let(:karafka) { Karafka::Testing::RSpec::Proxy.new(self) }

            # Consumer fake client to mock communication with Kafka
            base.let(:_karafka_consumer_client) { Karafka::Testing::SpecConsumerClient.new }
            # Producer fake client to mock communication with Kafka
            base.let(:_karafka_producer_client) { Karafka::Testing::SpecProducerClient.new(self) }

            base.before(:context) do
              Karafka::Testing.ensure_karafka_initialized!
              @_karafka_shared_producer_client = WaterDrop::Clients::Dummy.new(-1)
              Karafka.producer.instance_variable_set(:@client, @_karafka_shared_producer_client)
              Karafka.producer.instance_variable_set(:@pid, ::Process.pid)
            end

            base.prepend_before do
              # Messages that are targeted to the consumer
              # You can produce many messages from Karafka during specs and not all should go to
              # the consumer for processing. This buffer holds only those that should go to consumer
              @_karafka_consumer_messages = []
              _karafka_producer_client.reset
              @_karafka_consumer_mappings = {}

              # We do check the presence not only of Mocha but also that it is used and
              # that patches are available because some users have Mocha as part of their
              # supply chain, but do not use it when running Karafka specs. In such cases, without
              # such check `karafka-testing` would falsely assume, that Mocha is in use.
              # With Mocha we define the method instead of stubbing it: Mocha records every call in
              # an unsynchronized array, which breaks when code under test produces from many threads
              if Object.const_defined?("Mocha", false) && Karafka.producer.respond_to?(:stubs)
                producer_client = _karafka_producer_client
                Karafka.producer.define_singleton_method(:client) { producer_client }
                @_karafka_producer_client_stubbed = true
              else
                allow(Karafka.producer).to receive(:client).and_return(_karafka_producer_client)
              end
            end

            base.after do
              next unless @_karafka_producer_client_stubbed

              Karafka.producer.singleton_class.remove_method(:client)
              @_karafka_producer_client_stubbed = false
            end
          end
        end

        # Creates a consumer instance for a given topic
        #
        # @param topic_name [String, Symbol] name of the topic for which we want to create a
        #   consumer instance
        # @param requested_consumer_group [String, Symbol, nil] optional name of the consumer group
        #   if we have multiple consumer groups listening on the same topic
        # @return [Object] Karafka consumer instance
        # @raise [Karafka::Testing::Errors::TopicNotFoundError] raised when we're unable to find
        #   topic that was requested
        # @raise [Karafka::Testing::Errors::TopicInManyConsumerGroupsError] raised when the topic is
        #   in many consumer groups and no consumer group was requested
        # @raise [Karafka::Testing::Errors::ConsumerGroupNotFoundError] raised when the requested
        #   consumer group does not exist
        #
        # @example Creates a MyConsumer consumer instance with settings for `my_requested_topic`
        #   RSpec.describe MyConsumer do
        #     subject(:consumer) { karafka.consumer_for(:my_requested_topic) }
        #   end
        def _karafka_consumer_for(topic_name, requested_consumer_group = nil)
          selected_topics = Testing::Helpers.karafka_consumer_find_candidate_topics(
            topic_name.to_s,
            requested_consumer_group.to_s
          )

          raise Errors::TopicInManyConsumerGroupsError, topic_name if selected_topics.size > 1
          raise Errors::TopicNotFoundError, topic_name if selected_topics.empty?

          _karafka_build_consumer_for(selected_topics.first)
        end

        # Adds a new Karafka message instance if needed with given payload and options into an
        # internal consumer buffer that will be used to simulate messages delivery to the consumer
        #
        # @param message [Hash] message that was sent to Kafka
        # @example Send a json message to consumer
        #   before do
        #     karafka.produce({ 'hello' => 'world' }.to_json)
        #   end
        #
        # @example Send a json message to consumer and simulate, that it is partition 6
        #   before do
        #     karafka.produce({ 'hello' => 'world' }.to_json, partition: 6)
        #   end
        def _karafka_add_message_to_consumer_if_needed(message)
          spec_consumer = if defined?(consumer)
            consumer
          elsif _karafka_described_class_consumer?
            _karafka_resolve_subject_consumer
          end

          consumer_obj = if _karafka_consumer_for_message?(spec_consumer, message)
            spec_consumer
          else
            _karafka_find_consumer_for_message(message)
          end
          # Consumer needs to be defined in order to pass messages to it
          return unless consumer_obj

          batch = _karafka_consumer_batch(consumer_obj)

          # Build message metadata and copy any metadata that would come from the message
          metadata = _karafka_message_metadata_defaults(consumer_obj, batch)

          metadata.keys.each do |key|
            message_key = METADATA_DISPATCH_MAPPINGS.fetch(key, key)

            next unless message.key?(message_key)

            metadata[key] = message.fetch(message_key)
          end

          metadata[:raw_headers] ||= {}

          metadata = Karafka::Messages::Metadata.new(metadata)
          karafka_message = Karafka::Messages::Message.new(
            message[:payload],
            metadata
          )
          metadata[:message] = karafka_message

          # Add this message to previously produced messages
          _karafka_consumer_messages << karafka_message
          batch << karafka_message unless batch.equal?(_karafka_consumer_messages)

          # A real batch never mixes partitions, so the first message of this consumer decides
          # the partition
          partition = (@_karafka_batch_partitions ||= {})[consumer_obj] ||= karafka_message.partition

          if consumer_obj.partition != partition
            consumer_obj.coordinator = Testing::Helpers.karafka_build_coordinator(
              consumer_obj.topic,
              partition
            )
          end

          # Update batch metadata
          batch_metadata = Karafka::Messages::Builders::BatchMetadata.call(
            batch,
            consumer_obj.topic,
            partition,
            Time.now
          )

          # Update consumer messages batch
          consumer_obj.messages = Karafka::Messages::Messages.new(
            batch,
            batch_metadata
          )
        end

        # Produces message with a given payload to the consumer matching topic
        # @param payload [String] payload we want to dispatch
        # @param metadata [Hash] any metadata we want to dispatch alongside the payload.
        #   Supports an `offset` key to set a custom offset for the message (otherwise
        #   offsets auto-increment from 0).
        # @raise [Karafka::Testing::Errors::TopicNotDefinedError] raised when the target topic
        #   cannot be resolved from the message metadata, the consumer or the defined consumers
        def _karafka_produce(payload, metadata = {})
          # Extract offset before passing to WaterDrop since it is not a valid
          # WaterDrop message attribute (Kafka assigns offsets, not producers). Kept per thread, as
          # code under test may produce from many threads at once
          Thread.current[:_karafka_next_offset] = metadata.delete(:offset)

          topic_name = if metadata[:topic]
            metadata[:topic]
          elsif defined?(consumer)
            consumer.topic.name
          elsif _karafka_described_class_consumer? && (sub = _karafka_resolve_subject_consumer)
            sub.topic.name
          else
            last_consumer = @_karafka_consumer_mappings&.values&.last
            last_consumer&.topic&.name
          end

          # Without a topic, WaterDrop would fail with a confusing `MessageInvalidError`
          unless topic_name
            raise(
              Errors::TopicNotDefinedError,
              "Cannot resolve the target topic. Pass `topic:` to `produce` or use " \
              "`karafka.consumer_for(:topic_name)` to define a consumer first."
            )
          end

          Karafka.producer.produce_sync(
            {
              topic: topic_name,
              payload: payload
            }.merge(metadata)
          )
        ensure
          Thread.current[:_karafka_next_offset] = nil
        end

        # @return [Array<Hash>] messages that were produced
        def _karafka_produced_messages
          _karafka_producer_client.messages
        end

        # @return [Array<Karafka::Messages::Message>] messages produced to the consumers
        def _karafka_consumer_messages
          @_karafka_consumer_messages
        end

        # @return [Array<Hash>] pauses requested by the consumers
        def _karafka_pauses
          _karafka_consumer_client.pauses
        end

        # @return [Array<Hash>] resumes of paused consumers
        def _karafka_resumes
          _karafka_consumer_client.resumes
        end

        # @return [Array<Hash>] messages marked as consumed by the consumers
        def _karafka_marks
          _karafka_consumer_client.marks
        end

        # Sets the raw offset metadata the consumers read as committed
        #
        # @param metadata [String, nil] raw offset metadata
        def _karafka_offset_metadata=(metadata)
          _karafka_consumer_client.offset_metadata = metadata
        end

        # Produces message to a specific consumer instance
        # Use when testing multiple consumers for the same topic
        #
        # @param consumer_instance [Object] the consumer to produce to
        # @param payload [String] message content (usually serialized JSON) to deliver to the
        #   consumer
        # @param metadata [Hash] any metadata to dispatch alongside the payload
        #
        # @example Produce to specific consumer when multiple exist for same topic
        #   let(:consumer1) { karafka.consumer_for(:events, :analytics_group) }
        #   let(:consumer2) { karafka.consumer_for(:events, :notifications_group) }
        #
        #   before do
        #     karafka.produce_to(consumer1, { 'event' => 'click' }.to_json)
        #   end
        def _karafka_produce_to(consumer_instance, payload, metadata = {})
          _karafka_produce(
            payload,
            metadata.merge(
              topic: consumer_instance.topic.name,
              consumer_group: consumer_instance.topic.consumer_group.name
            )
          )
        end

        private

        # Messages of the batch of a given consumer. The first consumer that gets a message uses
        # the shared buffer, so altering `consumer_messages` alters its batch. Once a second
        # consumer gets one, each consumer gets its own batch, as a real batch holds one topic.
        #
        # @param consumer_obj [Karafka::BaseConsumer] consumer reference
        # @return [Array<Karafka::Messages::Message>] messages of this consumer's batch
        def _karafka_consumer_batch(consumer_obj)
          batches = (@_karafka_consumer_batches ||= {})

          batches.fetch(consumer_obj) do
            if batches.empty?
              batches[consumer_obj] = _karafka_consumer_messages
            else
              first_batch = batches.values.first

              # The first consumer keeps the buffer as its batch, as it may be iterating its
              # messages while it produces to the next one, and the buffer moves to a copy
              if first_batch.equal?(_karafka_consumer_messages)
                @_karafka_consumer_messages = first_batch.dup
              end

              batches[consumer_obj] = []
            end
          end
        end

        # Checks if the RSpec described_class is a Karafka consumer class.
        # When true, the implicit RSpec subject can be used as a consumer fallback.
        #
        # @return [Boolean] true if described_class inherits from Karafka::BaseConsumer
        def _karafka_described_class_consumer?
          respond_to?(:described_class) &&
            described_class.is_a?(Class) &&
            described_class < Karafka::BaseConsumer
        end

        # Resolves the RSpec implicit subject as a usable Karafka consumer instance.
        # Returns nil if subject is not a properly configured consumer (e.g. a default
        # described_class.new without topic setup via karafka.consumer_for).
        #
        # @return [Karafka::BaseConsumer, nil] the subject if it is a configured consumer
        def _karafka_resolve_subject_consumer
          candidate = subject

          return nil unless candidate.is_a?(Karafka::BaseConsumer)
          # Unconfigured consumers (default subject = described_class.new) have nil
          # coordinator, so topic delegation would fail. Check coordinator presence first.
          return nil unless candidate.coordinator

          candidate.topic&.name ? candidate : nil
        end

        # Checks if the message targets a given consumer. Users may want to test other things
        # (models producing messages for example) and in their case consumer will not be a consumer
        #
        # @param consumer_obj [Object] consumer reference
        # @param message [Hash] the message being routed
        # @return [Boolean] true if the message targets this consumer
        def _karafka_consumer_for_message?(consumer_obj, message)
          return false unless consumer_obj.is_a?(Karafka::BaseConsumer)
          return false unless message[:topic] == consumer_obj.topic.name

          !message[:consumer_group] ||
            message[:consumer_group].to_s == consumer_obj.topic.consumer_group.name
        end

        # Finds a consumer for the given message with backward-compatible fallback
        # @param message [Hash] the message being routed
        # @return [Object, nil] the consumer instance or nil
        def _karafka_find_consumer_for_message(message)
          return nil unless @_karafka_consumer_mappings

          topic_name = message[:topic]
          consumer_group = message[:consumer_group]

          if consumer_group
            # Explicit consumer group - find by composite key pattern
            @_karafka_consumer_mappings.values.find do |c|
              c.topic.name == topic_name && c.topic.consumer_group.name == consumer_group.to_s
            end
          else
            # No consumer group specified - find all consumers for this topic
            matching = @_karafka_consumer_mappings.values.select { |c| c.topic.name == topic_name }
            # If exactly one consumer matches, use it (backward compatible)
            (matching.size == 1) ? matching.first : nil
          end
        end

        # @param consumer_obj [Karafka::BaseConsumer] consumer reference
        # @param batch [Array<Karafka::Messages::Message>] messages already given to this consumer
        # @return [Hash] message default options
        def _karafka_message_metadata_defaults(consumer_obj, batch)
          {
            deserializers: consumer_obj.topic.deserializers,
            timestamp: Time.now,
            raw_headers: {},
            raw_key: nil,
            offset: Thread.current[:_karafka_next_offset] || batch.size,
            partition: 0,
            received_at: Time.now,
            topic: consumer_obj.topic.name
          }
        end

        # Builds the consumer instance based on the provided topic
        #
        # @param topic [Karafka::Routing::Topic] topic for which we want to build the consumer
        # @return [Object] karafka consumer
        def _karafka_build_consumer_for(topic)
          processing_cfg = Karafka::App.config.internal.processing
          consumer = topic.consumer.new
          consumer.producer = Karafka::App.producer
          # Inject appropriate strategy so needed options and components are available
          strategy = processing_cfg.consumer_groups.strategy_selector.find(topic)
          consumer.singleton_class.include(strategy)
          consumer.client = _karafka_consumer_client
          consumer.coordinator = Testing::Helpers.karafka_build_coordinator(topic, 0)
          # Indicate usage as for tests no direct enqueuing happens
          consumer.instance_variable_set(:@used, true)
          expansions = processing_cfg.consumer_groups.expansions_selector.find(topic)
          expansions.each { |expansion| consumer.singleton_class.include(expansion) }
          consumer.singleton_class.prepend(Testing::SpecConsumerResume)
          Testing::Pro::Injector.inject(consumer, topic)

          @_karafka_consumer_mappings[topic.id] = consumer
          consumer
        end
      end
    end
  end
end
