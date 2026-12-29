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

  def test_keeps_the_batch_as_fetched_inside_consume_when_producing_after_the_loop
    consumer = @karafka.consumer_for(:post_loop_producing_topic)
    @karafka.produce('{"n":1}', topic: "post_loop_producing_topic")
    @karafka.produce('{"n":2}', topic: "post_loop_producing_topic")

    consumer.consume

    assert_equal [2, 2, '{"n":2}'], consumer.batch_after_loop

    consumer.consume

    assert_equal ['{"n":1}', '{"n":2}', 'retry-{"n":1}', 'retry-{"n":2}'],
      consumer.iterated_payloads
  end

  def test_keeps_the_batch_as_fetched_inside_consume_and_marks_the_last_fetched_offset
    consumer = @karafka.consumer_for(:self_producing_marking_topic)
    @karafka.produce('{"n":1}', topic: "self_producing_marking_topic")
    @karafka.produce('{"n":2}', topic: "self_producing_marking_topic")

    consumer.consume

    assert_equal ['{"n":1}', '{"n":2}'], consumer.iterated_payloads
    assert_equal [2, 2, '{"n":2}'], consumer.batch_after_loop
    assert_equal(
      [{ topic: "self_producing_marking_topic", partition: 0, offset: 1, metadata: nil }],
      @karafka.marks
    )
  end

  def test_delivers_the_self_produced_messages_in_the_next_consume
    consumer = @karafka.consumer_for(:self_producing_marking_topic)
    @karafka.produce('{"n":1}', topic: "self_producing_marking_topic")
    @karafka.produce('{"n":2}', topic: "self_producing_marking_topic")

    consumer.consume
    consumer.consume

    assert_equal ['{"n":1}', '{"n":2}', 'retry-{"n":1}', 'retry-{"n":2}'],
      consumer.iterated_payloads
    assert_equal [1, 3], @karafka.marks.map { |mark| mark[:offset] }
  end

  def test_keeps_the_self_produced_messages_in_the_batch_when_consume_raises
    consumer = @karafka.consumer_for(:self_producing_raising_topic)
    @karafka.produce('{"n":1}', topic: "self_producing_raising_topic")
    @karafka.produce('{"n":2}', topic: "self_producing_raising_topic")

    assert_raises(RuntimeError) { consumer.consume }

    assert_equal ['{"n":1}', '{"n":2}', 'retry-{"n":1}', 'retry-{"n":2}'],
      consumer.messages.map(&:raw_payload)
    assert_equal [0, 1, 2, 3], consumer.messages.map(&:offset)
  end

  def test_keeps_the_batch_partition_fixed_by_the_first_message_when_the_buffer_is_cleared
    @karafka.produce('{"n":1}', partition: 1)
    @karafka.consumer_messages.clear
    @karafka.produce('{"n":2}', partition: 2)

    @consumer.consume

    assert_equal 1, @consumer.partition
    assert_equal 1, @consumer.messages.metadata.partition
  end

  def test_lets_the_consumer_error_out_when_the_buffer_is_cleared_inside_consume
    consumer = @karafka.consumer_for(:self_producing_clearing_topic)
    consumer.mid_consume = -> { @karafka.consumer_messages.clear }
    @karafka.produce('{"n":1}', topic: "self_producing_clearing_topic")

    error = assert_raises(RuntimeError) { consumer.consume }
    assert_equal "orig", error.message
  end

  def test_shutdown_finishes_and_does_not_extend_the_batch_being_iterated
    consumer = @karafka.consumer_for(:shutdown_self_producing_topic)
    @karafka.produce('{"n":1}', topic: "shutdown_self_producing_topic")
    @karafka.produce('{"n":2}', topic: "shutdown_self_producing_topic")

    consumer.consume
    consumer.shutdown

    assert_equal ['{"n":1}', '{"n":2}'], consumer.iterated_payloads
    assert_equal 2, consumer.messages_size_after_loop
  end

  def test_shutdown_keeps_produced_messages_visible_after_shutdown
    consumer = @karafka.consumer_for(:shutdown_self_producing_topic)
    @karafka.produce('{"n":1}', topic: "shutdown_self_producing_topic")

    consumer.consume
    consumer.shutdown

    assert_equal ['{"n":1}', 'retry-{"n":1}'], consumer.messages.map(&:raw_payload)
    assert_equal [0, 1], consumer.messages.map(&:offset)
  end

  def test_revoked_finishes_and_does_not_extend_the_batch_being_iterated
    consumer = @karafka.consumer_for(:revoked_self_producing_topic)
    @karafka.produce('{"n":1}', topic: "revoked_self_producing_topic")
    @karafka.produce('{"n":2}', topic: "revoked_self_producing_topic")

    consumer.consume
    consumer.revoked

    assert_equal ['{"n":1}', '{"n":2}'], consumer.iterated_payloads
    assert_equal 2, consumer.messages_size_after_loop
  end

  def test_revoked_keeps_produced_messages_visible_after_revoked
    consumer = @karafka.consumer_for(:revoked_self_producing_topic)
    @karafka.produce('{"n":1}', topic: "revoked_self_producing_topic")

    consumer.consume
    consumer.revoked

    assert_equal ['{"n":1}', 'retry-{"n":1}'], consumer.messages.map(&:raw_payload)
    assert_equal [0, 1], consumer.messages.map(&:offset)
  end

  def test_eofed_finishes_and_does_not_extend_the_batch_being_iterated
    consumer = @karafka.consumer_for(:eofed_self_producing_topic)
    @karafka.produce('{"n":1}', topic: "eofed_self_producing_topic")
    @karafka.produce('{"n":2}', topic: "eofed_self_producing_topic")

    consumer.consume
    consumer.eofed

    assert_equal ['{"n":1}', '{"n":2}'], consumer.iterated_payloads
    assert_equal 2, consumer.messages_size_after_loop
  end

  def test_eofed_keeps_produced_messages_visible_after_eofed
    consumer = @karafka.consumer_for(:eofed_self_producing_topic)
    @karafka.produce('{"n":1}', topic: "eofed_self_producing_topic")

    consumer.consume
    consumer.eofed

    assert_equal ['{"n":1}', 'retry-{"n":1}'], consumer.messages.map(&:raw_payload)
    assert_equal [0, 1], consumer.messages.map(&:offset)
  end

  def test_consume_calling_shutdown_keeps_the_tracking_and_does_not_extend_the_batch
    consumer = @karafka.consumer_for(:consume_calling_shutdown_topic)
    @karafka.produce('{"n":1}', topic: "consume_calling_shutdown_topic")
    @karafka.produce('{"n":2}', topic: "consume_calling_shutdown_topic")

    consumer.consume

    assert_equal ['{"n":1}', '{"n":2}'], consumer.iterated_payloads
    assert_equal ['{"n":1}', '{"n":2}', 'retry-{"n":1}', 'retry-{"n":2}'],
      consumer.messages.map(&:raw_payload)
  end

  def test_revoked_calling_shutdown_keeps_the_tracking_and_does_not_extend_the_batch
    consumer = @karafka.consumer_for(:revoked_calling_shutdown_topic)
    @karafka.produce('{"n":1}', topic: "revoked_calling_shutdown_topic")
    @karafka.produce('{"n":2}', topic: "revoked_calling_shutdown_topic")

    consumer.consume
    consumer.revoked

    assert_equal ['{"n":1}', '{"n":2}'], consumer.iterated_payloads
    assert_equal ['{"n":1}', '{"n":2}', 'retry-{"n":1}', 'retry-{"n":2}'],
      consumer.messages.map(&:raw_payload)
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
