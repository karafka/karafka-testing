# frozen_string_literal: true

module Karafka
  module Testing
    # Tracks the batch of a spec consumer around its `#consume`, so the helpers do not grow
    # the batch the consumer is iterating when it produces to its own topic. In a real run a
    # produced message never joins the batch being consumed.
    module SpecConsumerConsume
      # Batch state for the current `#consume`: `:consuming` while `#consume` runs and its
      # batch is still the array being iterated, `:detached` once the helpers moved the batch
      # off that array, and `nil` outside of `#consume`.
      attr_accessor :_karafka_batch_state

      # Sets the batch state for the duration of `#consume`
      def consume
        self._karafka_batch_state = :consuming

        super
      ensure
        self._karafka_batch_state = nil
      end
    end
  end
end
