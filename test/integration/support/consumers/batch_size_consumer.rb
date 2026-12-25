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

  # Public here (private in BaseConsumer) so a spec can call each hook directly.
  def tick
    @batch_sizes << messages.size
  end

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
