# frozen_string_literal: true

class BatchSizeConsumer < Karafka::BaseConsumer
  attr_reader :batch_sizes

  def initialize
    super
    @batch_sizes = []
  end

  def consume
    @batch_sizes << messages.size
  end

  def tick
    @batch_sizes << messages.size
  end

  # eofed, revoked and shutdown are private in BaseConsumer. They are public here so a spec
  # can call each one directly.
  def eofed
    @batch_sizes << messages.size
  end

  def revoked
    @batch_sizes << messages.size
  end

  def shutdown
    @batch_sizes << messages.size
  end
end
