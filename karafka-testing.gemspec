# frozen_string_literal: true

lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)

require "karafka/testing/version"

Gem::Specification.new do |spec|
  spec.name = "karafka-testing"
  spec.platform = Gem::Platform::RUBY
  spec.version = Karafka::Testing::VERSION
  spec.authors = ["Maciej Mensfeld"]
  spec.email = %w[contact@karafka.io]
  spec.summary = "Library which provides helpers for easier Karafka consumers tests"
  spec.description = "Library which provides helpers for easier Karafka consumers tests"
  spec.homepage = "https://karafka.io"
  spec.license = "MIT"
  spec.files = `git ls-files -z lib CHANGELOG.md MIT-LICENSE README.md`.split("\x0")
  spec.executables = spec.files.grep(%r{^bin/}) { |f| File.basename(f) }
  spec.require_paths = %w[lib]

  spec.add_dependency "karafka", ">= 2.6.0.rc2", "< 2.7.0"
  spec.add_dependency "waterdrop", ">= 2.10.0"

  spec.required_ruby_version = ">= 3.3.0"

  spec.metadata = {
    "homepage_uri" => "https://karafka.io",
    "changelog_uri" => "https://karafka.io/docs/Changelog-Karafka-Testing",
    "bug_tracker_uri" => "https://github.com/karafka/karafka-testing/issues",
    "source_code_uri" => "https://github.com/karafka/karafka-testing",
    "documentation_uri" => "https://karafka.io/docs",
    "rubygems_mfa_required" => "true"
  }
end
