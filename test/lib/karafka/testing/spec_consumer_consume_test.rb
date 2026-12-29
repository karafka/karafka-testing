# frozen_string_literal: true

describe_current do
  let(:consumer_class) do
    Class.new do
      attr_reader :seen
      attr_accessor :raises, :nested

      def initialize
        super
        @seen = []
      end

      def consume
        send(nested) if nested

        @seen << _karafka_batch_state
        raise "boom" if @raises
      end

      def eofed
        @seen << _karafka_batch_state
        raise "boom" if @raises
      end

      def revoked
        @seen << _karafka_batch_state
        raise "boom" if @raises
      end

      def shutdown
        @seen << _karafka_batch_state
        raise "boom" if @raises
      end
    end
  end

  let(:consumer) do
    consumer_class.prepend(Karafka::Testing::SpecConsumerConsume)
    consumer_class.new
  end

  it "tracks the batch state for the duration of consume" do
    assert_nil consumer._karafka_batch_state

    consumer.consume

    assert_equal [:consuming], consumer.seen
    assert_nil consumer._karafka_batch_state
  end

  it "clears the batch state when consume raises" do
    consumer.raises = true

    assert_raises(RuntimeError) { consumer.consume }

    assert_nil consumer._karafka_batch_state
  end

  it "flushes the detached batch when consume returns" do
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    consumer.consume
  end

  it "flushes the detached batch when consume raises" do
    consumer.raises = true
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    assert_raises(RuntimeError) { consumer.consume }
  end

  it "keeps the batch state when a tracked hook calls another tracked hook" do
    consumer.nested = :revoked
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer).once

    consumer.consume

    assert_equal [:consuming, :consuming], consumer.seen
    assert_nil consumer._karafka_batch_state
  end

  it "tracks the batch state for the duration of eofed" do
    assert_nil consumer._karafka_batch_state

    consumer.eofed

    assert_equal [:consuming], consumer.seen
    assert_nil consumer._karafka_batch_state
  end

  it "clears the batch state when eofed raises" do
    consumer.raises = true

    assert_raises(RuntimeError) { consumer.eofed }

    assert_nil consumer._karafka_batch_state
  end

  it "flushes the detached batch when eofed returns" do
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    consumer.eofed
  end

  it "flushes the detached batch when eofed raises" do
    consumer.raises = true
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    assert_raises(RuntimeError) { consumer.eofed }
  end

  it "tracks the batch state for the duration of revoked" do
    assert_nil consumer._karafka_batch_state

    consumer.revoked

    assert_equal [:consuming], consumer.seen
    assert_nil consumer._karafka_batch_state
  end

  it "clears the batch state when revoked raises" do
    consumer.raises = true

    assert_raises(RuntimeError) { consumer.revoked }

    assert_nil consumer._karafka_batch_state
  end

  it "flushes the detached batch when revoked returns" do
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    consumer.revoked
  end

  it "flushes the detached batch when revoked raises" do
    consumer.raises = true
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    assert_raises(RuntimeError) { consumer.revoked }
  end

  it "tracks the batch state for the duration of shutdown" do
    assert_nil consumer._karafka_batch_state

    consumer.shutdown

    assert_equal [:consuming], consumer.seen
    assert_nil consumer._karafka_batch_state
  end

  it "clears the batch state when shutdown raises" do
    consumer.raises = true

    assert_raises(RuntimeError) { consumer.shutdown }

    assert_nil consumer._karafka_batch_state
  end

  it "flushes the detached batch when shutdown returns" do
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    consumer.shutdown
  end

  it "flushes the detached batch when shutdown raises" do
    consumer.raises = true
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    assert_raises(RuntimeError) { consumer.shutdown }
  end
end
