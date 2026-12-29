# frozen_string_literal: true

module Karafka
  module Testing
    module Pro
      # Tracks the batch of a spec consumer around Pro's `#tick`, so the helpers do not grow
      # the batch the consumer is iterating when it produces to its own topic. It reuses the
      # tracking of `SpecConsumerConsume`, which every spec consumer carries. In a real run a
      # produced message never joins the batch being consumed.
      module SpecTick
        # Tracks the batch for the duration of `#tick` and, when it returns, delivers the
        # messages produced to the own topic to the consumer batch
        def tick
          _karafka_track_batch { super }
        end
      end
    end
  end
end
