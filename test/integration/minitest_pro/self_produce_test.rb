# frozen_string_literal: true

# Runs the Minitest helpers with Karafka Pro. Run in its own CI job, because the other Minitest
# integration tests load Karafka without Pro.

require_relative "../pro_helper"
require "minitest/autorun"
require "karafka/testing/minitest/helpers"

class SelfProduceTest < Minitest::Test
  include Karafka::Testing::Minitest::Helpers

  def setup
    super
    @consumer = @karafka.consumer_for(:tick_self_producing_topic)
  end

  def test_tick_finishes_and_does_not_extend_the_batch_being_iterated
    @karafka.produce('{"n":1}', topic: "tick_self_producing_topic")
    @karafka.produce('{"n":2}', topic: "tick_self_producing_topic")

    @consumer.consume
    @consumer.tick

    assert_equal ['{"n":1}', '{"n":2}'], @consumer.iterated_payloads
    assert_equal 2, @consumer.messages_size_after_loop
  end

  def test_tick_keeps_produced_messages_visible_after_tick
    @karafka.produce('{"n":1}', topic: "tick_self_producing_topic")

    @consumer.consume
    @consumer.tick

    assert_equal ['{"n":1}', 'retry-{"n":1}'], @consumer.messages.map(&:raw_payload)
    assert_equal [0, 1], @consumer.messages.map(&:offset)
  end
end
