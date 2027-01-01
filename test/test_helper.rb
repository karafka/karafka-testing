# frozen_string_literal: true

$VERBOSE = true

require "warning"

# Enable all opt-in warning categories. Warning.categories is available since Ruby 3.4;
# on older Rubies this is a no-op.
if Warning.respond_to?(:categories)
  (Warning.categories - %i[experimental]).each do |cat|
    Warning[cat] = true
  end
end

Warning.process do |warning|
  next unless warning.include?(Dir.pwd)
  next if warning.include?("vendor/bundle")
  next if warning.include?("$CHILD_STATUS")

  raise "Warning in your code: #{warning}"
end

coverage = !ENV.key?("GITHUB_WORKFLOW")
coverage = true if ENV["GITHUB_COVERAGE"] == "true"
# Coverage runs only on Ruby 4.1. The Gemfile does not install SimpleCov on other versions
coverage = false unless RUBY_ENGINE == "ruby" && RUBY_VERSION.start_with?("4.1.")

if coverage
  require "simplecov"

  SimpleCov.start do
    skip "/test/"
    skip "/vendor/"
    skip "/gems/"
    skip "/.bundle/"
    skip "/doc/"
    skip "/config/"
    # Helpers require full Karafka integration to test properly
    skip "/lib/karafka/testing/rspec/helpers.rb"
    skip "/lib/karafka/testing/minitest/helpers.rb"

    merge_timeout 600

    enable_coverage :branch
    minimum_coverage line: 100, branch: 100
  end
end

require "minitest/autorun"
require "mocha/minitest"

require "waterdrop"
require "karafka-testing"

Dir[File.join(__dir__, "../lib/karafka/testing/**/*.rb")].each { |f| require f }

require "karafka/core/helpers/minitest_locator"

extend Karafka::Core::Helpers::MinitestLocator.new(
  __FILE__,
  "Rspec" => "RSpec"
)

class Minitest::Spec
  class << self
    alias_method :context, :describe
  end

  # Helper to temporarily stub a constant, creating intermediate modules if needed
  def stub_const(name, value)
    parts = name.split("::")
    const_name = parts.pop
    created_modules = []

    mod = parts.reduce(Object) do |m, c|
      unless m.const_defined?(c, false)
        new_mod = Module.new
        m.const_set(c, new_mod)
        created_modules << [m, c]
      end
      m.const_get(c, false)
    end

    old_value = if mod.const_defined?(const_name, false)
      mod.const_get(const_name, false)
    else
      :__undefined__
    end
    mod.send(:remove_const, const_name) if mod.const_defined?(const_name, false)
    mod.const_set(const_name, value)

    @_stub_const_restorers ||= []
    @_stub_const_restorers << -> {
      mod.send(:remove_const, const_name) if mod.const_defined?(const_name, false)
      mod.const_set(const_name, old_value) unless old_value == :__undefined__
      created_modules.reverse_each do |parent, child|
        parent.send(:remove_const, child) if parent.const_defined?(child, false)
      end
    }
  end

  def teardown
    super
  ensure
    if @_stub_const_restorers
      @_stub_const_restorers.reverse_each(&:call)
      @_stub_const_restorers = nil
    end
  end
end
