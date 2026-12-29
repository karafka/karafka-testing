# frozen_string_literal: true

describe_current do
  let(:consumer_class) do
    Class.new do
      attr_reader :seen
      attr_accessor :raises

      def initialize
        super
        @seen = []
      end

      def tick
        @seen << _karafka_batch_state
        raise "boom" if @raises
      end
    end
  end

  let(:consumer) do
    consumer_class.prepend(Karafka::Testing::SpecConsumerConsume)
    consumer_class.prepend(Karafka::Testing::Pro::SpecTick)
    consumer_class.new
  end

  it "tracks the batch state for the duration of tick" do
    assert_nil consumer._karafka_batch_state

    consumer.tick

    assert_equal [:consuming], consumer.seen
    assert_nil consumer._karafka_batch_state
  end

  it "clears the batch state when tick raises" do
    consumer.raises = true

    assert_raises(RuntimeError) { consumer.tick }

    assert_nil consumer._karafka_batch_state
  end

  it "flushes the detached batch when tick returns" do
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    consumer.tick
  end

  it "flushes the detached batch when tick raises" do
    consumer.raises = true
    Karafka::Testing::Helpers.expects(:karafka_batch_flush).with(consumer)

    assert_raises(RuntimeError) { consumer.tick }
  end
end
