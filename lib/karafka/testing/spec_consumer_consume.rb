# frozen_string_literal: true

module Karafka
  module Testing
    # Tracks the batch of a spec consumer around its `#consume`, `#eofed`, `#revoked` and
    # `#shutdown`, so the helpers do not grow the batch the consumer is iterating when it
    # produces to its own topic. In a real run a produced message never joins the batch being
    # consumed.
    module SpecConsumerConsume
      # Batch state for the outermost tracked hook: `:consuming` while the hook runs and
      # its batch is still the array being iterated, `:detached` once the helpers moved the
      # batch off that array, and nil outside of a tracked hook.
      attr_accessor :_karafka_batch_state

      # Batch the helpers moved off the array being iterated during the current tracked hook,
      # or nil when the consumer produced nothing to its own topic. The hook rebuilds the
      # consumer messages from it when it returns.
      attr_accessor :_karafka_detached_batch

      # Tracks the batch for the duration of `#consume` and, when it returns, delivers the
      # messages produced to the own topic to the consumer batch
      def consume
        _karafka_track_batch { super }
      end

      # Tracks the batch for the duration of `#eofed` and, when it returns, delivers the
      # messages produced to the own topic to the consumer batch
      def eofed
        _karafka_track_batch { super }
      end

      # Tracks the batch for the duration of `#revoked` and, when it returns, delivers the
      # messages produced to the own topic to the consumer batch
      def revoked
        _karafka_track_batch { super }
      end

      # Tracks the batch for the duration of `#shutdown` and, when it returns, delivers the
      # messages produced to the own topic to the consumer batch
      def shutdown
        _karafka_track_batch { super }
      end

      private

      # Runs a tracked hook and, when it ends, delivers the messages produced to the own
      # topic to the consumer batch. Only the outermost hook tracks: a hook called from
      # inside a tracked hook just runs, so it cannot clear the state or flush while the
      # outer hook still iterates. The ensure runs also when the hook raises, so a raise
      # never leaves the consumer tracked.
      def _karafka_track_batch
        return yield if _karafka_batch_state

        begin
          self._karafka_batch_state = :consuming

          yield
        ensure
          self._karafka_batch_state = nil
          Testing::Helpers.karafka_batch_flush(self)
        end
      end
    end
  end
end
