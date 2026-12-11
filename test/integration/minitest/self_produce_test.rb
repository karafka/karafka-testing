# frozen_string_literal: true

require_relative "../minitest_helper"

class SelfProduceTest < Minitest::Test
  include Karafka::Testing::Minitest::Helpers

  def setup
    super
    @consumer = @karafka.consumer_for(:self_producing_topic)
  end

  def test_finishes_and_does_not_extend_the_batch_being_iterated
    @karafka.produce('{"n":1}')
    @karafka.produce('{"n":2}')

    consuming = Thread.new { @consumer.consume }
    finished = consuming.join(5)
    consuming.kill

    assert_equal consuming, finished
    assert_equal ['{"n":1}', '{"n":2}'], @consumer.iterated_payloads
  end

  def test_keeps_produced_messages_in_the_consumer_batch_after_consume
    @karafka.produce('{"n":1}')

    consuming = Thread.new { @consumer.consume }
    finished = consuming.join(5)
    consuming.kill

    assert_equal consuming, finished
    assert_equal ['{"n":1}', 'retry-{"n":1}'], @consumer.messages.map(&:raw_payload)
    assert_equal [0, 1], @consumer.messages.map(&:offset)
  end

  def test_keeps_self_produced_messages_in_the_tracking_buffers
    @karafka.produce('{"n":1}')

    consuming = Thread.new { @consumer.consume }
    finished = consuming.join(5)
    consuming.kill

    assert_equal consuming, finished
    assert_equal ['{"n":1}', 'retry-{"n":1}'], @karafka.consumer_messages.map(&:raw_payload)
    assert_equal ['{"n":1}', 'retry-{"n":1}'], @karafka.produced_messages.map { |m| m[:payload] }
  end

  def test_grows_the_batch_when_the_consumer_produces_to_its_own_topic_after_the_loop
    consumer = @karafka.consumer_for(:post_loop_producing_topic)
    @karafka.produce('{"n":1}', topic: "post_loop_producing_topic")
    @karafka.produce('{"n":2}', topic: "post_loop_producing_topic")

    consumer.consume

    assert_equal ['{"n":1}', '{"n":2}', 'retry-{"n":1}', 'retry-{"n":2}'],
      consumer.messages.map(&:raw_payload)
    assert_equal [0, 1, 2, 3], consumer.messages.map(&:offset)
  end

  def test_finishes_when_the_batch_is_separate_from_the_shared_buffer
    consumer = @karafka.consumer_for(:self_producing_topic)
    @karafka.consumer_for(:other_topic)
    @karafka.produce('{"n":0}', topic: "other_topic")
    @karafka.produce('{"n":1}', topic: "self_producing_topic")

    consuming = Thread.new { consumer.consume }
    finished = consuming.join(5)
    consuming.kill

    assert_equal consuming, finished
    assert_equal ['{"n":1}'], consumer.iterated_payloads
    assert_equal ['{"n":1}', 'retry-{"n":1}'], consumer.messages.map(&:raw_payload)
  end
end
