# frozen_string_literal: true

require_relative "../minitest_helper"

class SpecConsumerRoutingTest < Minitest::Test
  include Karafka::Testing::Minitest::Helpers

  def setup
    @target = @karafka.consumer_for(:test_topic, :test_group)
    @consumer = @karafka.consumer_for(:forwarding_topic)
  end

  def test_delivers_produce_to_another_consumer_to_that_consumer
    @karafka.produce_to(@target, '{"n":1}')

    assert_equal [{ "n" => 1 }], @target.messages.map(&:payload)
    assert_empty @consumer.messages
  end

  def test_delivers_message_for_another_consumers_topic_to_that_consumer
    @karafka.produce('{"n":1}', topic: "test_topic")

    assert_equal [{ "n" => 1 }], @target.messages.map(&:payload)
    assert_empty @consumer.messages
  end

  def test_still_delivers_message_without_topic_to_consumer
    @karafka.produce('{"n":1}')

    assert_equal [{ "n" => 1 }], @consumer.messages.map(&:payload)
    assert_empty @target.messages
  end

  def test_delivers_what_consumer_produces_to_consumer_of_that_topic
    @karafka.produce('{"n":1}')
    @karafka.produce('{"n":2}')
    @consumer.consume

    assert_equal [{ "n" => 1 }, { "n" => 2 }], @target.messages.map(&:payload)
  end

  def test_does_not_deliver_message_for_topic_of_many_consumers_without_consumer_group
    forwarding = @consumer
    other_group = @karafka.consumer_for(:test_topic, :secondary_group)
    @consumer = forwarding
    @karafka.produce('{"n":1}', topic: "test_topic")

    assert_empty @target.messages
    assert_empty other_group.messages
  end

  def test_delivers_message_without_consumer_group_to_consumer_of_shared_topic
    other_group = @karafka.consumer_for(:test_topic, :secondary_group)
    @consumer = @target
    @karafka.produce('{"n":1}', topic: "test_topic")

    assert_equal [{ "n" => 1 }], @consumer.messages.map(&:payload)
    assert_empty other_group.messages
  end

  def test_delivers_message_for_consumers_topic_when_consumer_is_not_karafka_consumer
    @consumer = "not a consumer"
    @karafka.produce('{"n":1}', topic: "test_topic")

    assert_equal [{ "n" => 1 }], @target.messages.map(&:payload)
  end

  def test_delivers_what_consumer_produces_for_each_message_to_consumer_of_that_topic
    @consumer = @karafka.consumer_for(:per_message_forwarding_topic)
    @karafka.produce('{"n":1}')
    @karafka.produce('{"n":2}')

    consuming = Thread.new { @consumer.consume }
    finished = consuming.join(5)
    consuming.kill

    assert_equal consuming, finished
    payloads = [{ "n" => 1 }, { "n" => 2 }]

    assert_equal [payloads, payloads], [@target, @consumer].map { |c| c.messages.map(&:payload) }
    assert_equal 4, @karafka.consumer_messages.size
  end
end
