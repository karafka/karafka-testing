# frozen_string_literal: true

# Runs the Minitest helpers with Karafka Pro. Run in its own CI job, because the other Minitest
# integration tests load Karafka without Pro.

require_relative "../pro_helper"
require "minitest/autorun"
require "karafka/testing/minitest/helpers"

class PeriodicJobTest < Minitest::Test
  include Karafka::Testing::Minitest::Helpers

  def setup
    super
    @consumer = @karafka.consumer_for(:periodic_topic)
  end

  def test_sees_no_messages_on_a_tick_before_the_first_produce
    @consumer.tick

    assert_equal [0], @consumer.batch_sizes
  end

  def test_sees_the_produced_message_on_consume_and_on_a_later_tick
    @karafka.produce('{"n":1}')

    @consumer.consume
    @consumer.tick

    assert_equal [1, 1], @consumer.batch_sizes
  end
end
