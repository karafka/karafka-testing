# frozen_string_literal: true

describe_current do
  describe ".karafka_consumer_find_candidate_topics" do
    let(:subscription_group) { stub_everything("SubscriptionGroup") }
    let(:topic) { stub_everything("Topic") }
    let(:topics) { stub_everything("Topics") }

    before do
      topic.stubs(:name).returns("test_topic")
      topic.stubs(:subscription_group).returns(subscription_group)
      subscription_group.stubs(:name).returns("test_group")
      Karafka::Testing::Helpers.stubs(:karafka_consumer_find_subscription_groups)
        .returns([subscription_group])
      subscription_group.stubs(:topics).returns(topics)
    end

    context "when topic is found" do
      before do
        topics.stubs(:find).with("test_topic").returns(topic)
      end

      it "returns matching topics" do
        result = Karafka::Testing::Helpers.karafka_consumer_find_candidate_topics(
          "test_topic", nil
        )

        assert_equal [topic], result
      end
    end

    context "when topic is not found" do
      before do
        error_class = Class.new(StandardError)
        stub_const("Karafka::Errors::TopicNotFoundError", error_class)
        topics.stubs(:find).with("unknown_topic")
          .raises(Karafka::Errors::TopicNotFoundError)
      end

      it "returns empty array" do
        result = Karafka::Testing::Helpers.karafka_consumer_find_candidate_topics(
          "unknown_topic", nil
        )

        assert_equal [], result
      end
    end

    context "when topic returns nil" do
      before do
        topics.stubs(:find).with("nil_topic").returns(nil)
      end

      it "returns empty array" do
        result = Karafka::Testing::Helpers.karafka_consumer_find_candidate_topics(
          "nil_topic", nil
        )

        assert_equal [], result
      end
    end
  end

  describe ".karafka_consumer_find_subscription_groups" do
    let(:consumer_group) { stub_everything("ConsumerGroup") }
    let(:subscription_groups) { [stub_everything("SubscriptionGroup")] }
    let(:subscription_groups_hash) { { consumer_group => subscription_groups } }

    before do
      consumer_group.stubs(:name).returns("test_group")
      stub_const("Karafka::App", Class.new {
        def self.subscription_groups
          {}
        end
      })
    end

    context "when consumer group is not specified" do
      before do
        Karafka::App.stubs(:subscription_groups).returns(subscription_groups_hash)
      end

      it "returns all subscription groups" do
        result = Karafka::Testing::Helpers.karafka_consumer_find_subscription_groups(nil)

        assert_equal subscription_groups, result
      end

      it "returns all subscription groups for empty string" do
        result = Karafka::Testing::Helpers.karafka_consumer_find_subscription_groups("")

        assert_equal subscription_groups, result
      end
    end

    context "when consumer group is specified and exists" do
      before do
        Karafka::App.stubs(:subscription_groups).returns(subscription_groups_hash)
      end

      it "returns subscription groups for that consumer group" do
        result = Karafka::Testing::Helpers.karafka_consumer_find_subscription_groups(
          "test_group"
        )

        assert_equal subscription_groups, result
      end
    end

    context "when consumer group is specified but does not exist" do
      before do
        Karafka::App.stubs(:subscription_groups).returns({})
      end

      it "raises ConsumerGroupNotFoundError" do
        assert_raises(Karafka::Testing::Errors::ConsumerGroupNotFoundError) do
          Karafka::Testing::Helpers.karafka_consumer_find_subscription_groups("unknown_group")
        end
      end
    end
  end

  describe ".karafka_consumer_for_message?" do
    let(:consumer) { Karafka::BaseConsumer.new }
    let(:topic) { stub(name: "test_topic", consumer_group: stub(name: "test_group")) }

    before do
      stub_const("Karafka::BaseConsumer", Class.new)
      consumer.stubs(:topic).returns(topic)
    end

    def for_message?(target, message)
      Karafka::Testing::Helpers.karafka_consumer_for_message?(target, message)
    end

    it "returns true when the topic matches and there is no consumer group" do
      assert for_message?(consumer, { topic: "test_topic" })
    end

    it "returns true when the topic and the consumer group match" do
      assert for_message?(consumer, { topic: "test_topic", consumer_group: :test_group })
    end

    it "returns false when the consumer group differs" do
      refute for_message?(consumer, { topic: "test_topic", consumer_group: "other_group" })
    end

    it "returns false when the topic differs" do
      refute for_message?(consumer, { topic: "other_topic", consumer_group: "test_group" })
    end

    it "returns false when the consumer is not a Karafka consumer" do
      refute for_message?("not a consumer", { topic: "test_topic" })
    end

    it "returns false when there is no consumer" do
      refute for_message?(nil, { topic: "test_topic" })
    end
  end

  describe ".karafka_build_coordinator" do
    let(:topic) { stub_everything("Topic") }
    let(:topics) { stub_everything("Topics") }
    let(:buffer) { stub_everything("CoordinatorsBuffer") }
    let(:coordinator) { stub_everything("Coordinator") }

    before do
      topic.stubs(:name).returns("test_topic")
      stub_const("Karafka::Routing::Topics", Class.new)
      stub_const("Karafka::Processing::CoordinatorsBuffer", Class.new)
      Karafka::Routing::Topics.stubs(:new).with([topic]).returns(topics)
      Karafka::Processing::CoordinatorsBuffer.stubs(:new).with(topics).returns(buffer)
      buffer.stubs(:find_or_create).with("test_topic", 3).returns(coordinator)
    end

    it "returns the coordinator of the requested partition with seek offset 0" do
      coordinator.expects(:seek_offset=).with(0)

      result = Karafka::Testing::Helpers.karafka_build_coordinator(topic, 3)

      assert_same coordinator, result
    end
  end

  describe ".karafka_build_empty_messages" do
    let(:topic) { stub_everything("Topic") }
    let(:messages) { stub("Messages") }

    before do
      builder = stub("MessagesBuilder")
      builder.expects(:call).with([], topic, 3, instance_of(Time)).returns(messages)
      stub_const("Karafka::Messages::Builders::Messages", builder)
    end

    it "builds an empty messages batch for the topic partition" do
      result = Karafka::Testing::Helpers.karafka_build_empty_messages(topic, 3)

      assert_same messages, result
    end
  end

  describe ".karafka_batch_attach" do
    let(:karafka_message) { "msg" }
    let(:consumer_obj) do
      consumer_class = Class.new
      consumer_class.prepend(Karafka::Testing::SpecConsumerConsume)
      consumer_class.new
    end

    context "when the consumer is not consuming" do
      it "appends to the batch and to the buffer" do
        batch = []
        buffer = []

        result_batch, result_buffer =
          Karafka::Testing::Helpers.karafka_batch_attach(consumer_obj, batch, buffer, karafka_message)

        assert_same batch, result_batch
        assert_same buffer, result_buffer
        assert_equal [karafka_message], batch
        assert_equal [karafka_message], buffer
      end

      it "appends once when the batch is the buffer" do
        buffer = []

        result_batch, result_buffer =
          Karafka::Testing::Helpers.karafka_batch_attach(consumer_obj, buffer, buffer, karafka_message)

        assert_same buffer, result_batch
        assert_same buffer, result_buffer
        assert_equal [karafka_message], buffer
      end
    end

    context "when the consumer is consuming" do
      before { consumer_obj._karafka_batch_state = :consuming }

      it "detaches the batch from the buffer with a copy" do
        buffer = ["old"]

        result_batch, result_buffer =
          Karafka::Testing::Helpers.karafka_batch_attach(consumer_obj, buffer, buffer, karafka_message)

        assert_equal :detached, consumer_obj._karafka_batch_state
        refute_same buffer, result_batch
        assert_same result_batch, result_buffer
        assert_same result_batch, consumer_obj._karafka_detached_batch
        assert_equal ["old"], buffer
        assert_equal ["old", karafka_message], result_batch
      end

      it "detaches the batch and appends to the buffer when they are separate" do
        batch = ["old"]
        buffer = []

        result_batch, result_buffer =
          Karafka::Testing::Helpers.karafka_batch_attach(consumer_obj, batch, buffer, karafka_message)

        assert_equal :detached, consumer_obj._karafka_batch_state
        refute_same batch, result_batch
        assert_same buffer, result_buffer
        assert_same result_batch, consumer_obj._karafka_detached_batch
        assert_equal ["old"], batch
        assert_equal ["old", karafka_message], result_batch
        assert_equal [karafka_message], buffer
      end
    end

    context "when the consumer does not have the consume module" do
      let(:consumer_obj) { Object.new }

      it "delivers without reading the batch state" do
        batch = []
        buffer = []

        result_batch, result_buffer =
          Karafka::Testing::Helpers.karafka_batch_attach(consumer_obj, batch, buffer, karafka_message)

        assert_same batch, result_batch
        assert_same buffer, result_buffer
        assert_equal [karafka_message], batch
        assert_equal [karafka_message], buffer
      end
    end
  end

  describe ".karafka_consumer_consuming?" do
    let(:consumer_obj) do
      consumer_class = Class.new
      consumer_class.prepend(Karafka::Testing::SpecConsumerConsume)
      consumer_class.new
    end

    def consuming?(target)
      Karafka::Testing::Helpers.karafka_consumer_consuming?(target)
    end

    it "returns false for a consumer without the consume module" do
      refute consuming?(Object.new)
    end

    it "returns false outside consume" do
      refute consuming?(consumer_obj)
    end

    it "returns true while consuming" do
      consumer_obj._karafka_batch_state = :consuming

      assert consuming?(consumer_obj)
    end

    it "returns true after the batch was detached" do
      consumer_obj._karafka_batch_state = :detached

      assert consuming?(consumer_obj)
    end
  end

  describe ".karafka_batch_flush" do
    let(:karafka_message) { stub("Message") }
    let(:batch_metadata) { stub("BatchMetadata") }
    let(:messages) { stub("Messages") }
    let(:consumer_obj) do
      consumer_class = Class.new
      consumer_class.prepend(Karafka::Testing::SpecConsumerConsume)
      consumer_class.new
    end

    before do
      consumer_obj.stubs(:topic).returns(:topic)
      consumer_obj.stubs(:partition).returns(3)

      batch_metadata_builder = stub("BatchMetadataBuilder")
      batch_metadata_builder
        .stubs(:call)
        .with([karafka_message], :topic, 3, anything)
        .returns(batch_metadata)
      stub_const("Karafka::Messages::Builders::BatchMetadata", batch_metadata_builder)

      messages_class = stub("MessagesClass")
      messages_class.stubs(:new).with([karafka_message], batch_metadata).returns(messages)
      stub_const("Karafka::Messages::Messages", messages_class)
    end

    it "does nothing without a detached batch" do
      consumer_obj.expects(:messages=).never

      assert_nil Karafka::Testing::Helpers.karafka_batch_flush(consumer_obj)
    end

    it "rebuilds the messages from the detached batch and clears it" do
      consumer_obj._karafka_detached_batch = [karafka_message]
      consumer_obj.expects(:messages=).with(messages)

      assert_same messages, Karafka::Testing::Helpers.karafka_batch_flush(consumer_obj)
      assert_nil consumer_obj._karafka_detached_batch
    end
  end
end
