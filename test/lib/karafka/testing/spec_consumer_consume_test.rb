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

      def consume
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
end
