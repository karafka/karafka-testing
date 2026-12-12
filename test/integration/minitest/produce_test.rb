# frozen_string_literal: true

require_relative "../minitest_helper"

class ProduceTest < Minitest::Test
  include Karafka::Testing::Minitest::Helpers

  def setup
    super
    @consumer = @karafka.consumer_for(:other_topic)
  end

  def test_delivers_message_to_consumer
    @karafka.produce('{"msg":"hello"}')

    assert_equal 1, @consumer.messages.size
  end

  def test_sets_payload_on_delivered_message
    @karafka.produce('{"key":"value"}')

    assert_equal({ "key" => "value" }, @consumer.messages.first.payload)
  end

  def test_provides_raw_payload_as_original_string
    @karafka.produce('{"key":"value"}')

    assert_equal '{"key":"value"}', @consumer.messages.first.raw_payload
  end

  def test_sets_default_partition_to_zero
    @karafka.produce('{"x":1}')

    assert_equal 0, @consumer.messages.first.partition
  end

  def test_sets_default_batch_and_consumer_partition_to_zero
    @karafka.produce('{"x":1}')

    assert_equal 0, @consumer.messages.metadata.partition
    assert_equal 0, @consumer.partition
  end

  def test_sets_default_headers_to_empty_hash
    @karafka.produce('{"x":1}')

    assert_equal({}, @consumer.messages.first.headers)
  end

  def test_sets_default_key_to_nil
    @karafka.produce('{"x":1}')

    assert_nil @consumer.messages.first.key
  end

  def test_sets_timestamp_on_message
    before = Time.now
    @karafka.produce('{"x":1}')
    after = Time.now
    timestamp = @consumer.messages.first.timestamp

    assert timestamp.between?(before, after)
  end

  def test_builds_batch_of_multiple_messages
    @karafka.produce('{"n":1}')
    @karafka.produce('{"n":2}')
    @karafka.produce('{"n":3}')

    assert_equal 3, @consumer.messages.size
    assert_equal [{ "n" => 1 }, { "n" => 2 }, { "n" => 3 }], @consumer.messages.map(&:payload)
  end

  def test_passes_through_key
    @karafka.produce('{"x":1}', key: "my_key")

    assert_equal "my_key", @consumer.messages.first.key
  end

  def test_passes_through_headers
    @karafka.produce('{"x":1}', headers: { "x-trace" => "abc" })

    assert_equal({ "x-trace" => "abc" }, @consumer.messages.first.headers)
  end

  def test_passes_through_partition
    @karafka.produce('{"x":1}', partition: 5)

    assert_equal 5, @consumer.messages.first.partition
  end

  def test_simulates_partition_for_batch_and_consumer
    @karafka.produce('{"x":1}', partition: 5)
    @karafka.produce('{"x":2}', partition: 5)

    assert_equal 5, @consumer.messages.metadata.partition
    assert_equal 5, @consumer.partition
    assert_equal [0, 1], @consumer.messages.map(&:offset)
  end

  def test_uses_partition_of_first_message_when_partitions_are_mixed
    @karafka.produce('{"x":1}', partition: 2)
    @karafka.produce('{"x":2}', partition: 7)

    assert_equal 2, @consumer.messages.metadata.partition
    assert_equal 2, @consumer.partition
    assert_equal [2, 7], @consumer.messages.map(&:partition)
  end

  def test_delivers_message_to_hand_configured_consumer
    routing_topic = Karafka::Testing::Helpers
      .karafka_consumer_find_candidate_topics("other_topic", nil)
      .first
    @consumer = OtherConsumer.new.tap do |consumer|
      consumer.coordinator = Karafka::Testing::Helpers.karafka_build_coordinator(routing_topic, 0)
      consumer.client = Karafka::Testing::SpecConsumerClient.new
    end

    @karafka.produce('{"msg":"hello"}')

    assert_equal 1, @consumer.messages.size
  end
end

# When no topic can be resolved, `produce` should raise a dedicated error instead of passing
# a nil topic to WaterDrop and failing with a confusing `WaterDrop::Errors::MessageInvalidError`
class ProduceWithoutResolvableTopicTest < Minitest::Test
  include Karafka::Testing::Minitest::Helpers

  def test_raises_topic_not_defined_error_when_no_consumer_and_no_topic
    assert_raises(Karafka::Testing::Errors::TopicNotDefinedError) do
      @karafka.produce('{"x":1}')
    end
  end

  def test_error_message_mentions_the_expected_ways_to_resolve_the_topic
    error = assert_raises(Karafka::Testing::Errors::TopicNotDefinedError) do
      @karafka.produce('{"x":1}')
    end

    assert_match(/topic:/, error.message)
    assert_match(/consumer_for/, error.message)
  end

  def test_does_not_raise_when_explicit_topic_is_given
    @karafka.produce('{"x":1}', topic: "other_topic")

    assert_equal 1, @karafka.produced_messages.size
  end

  def test_does_not_raise_once_a_consumer_was_built_with_consumer_for
    @karafka.consumer_for(:other_topic)
    @karafka.produce('{"x":1}')

    assert_equal 1, @karafka.produced_messages.size
  end
end
