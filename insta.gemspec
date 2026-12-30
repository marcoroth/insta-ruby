# frozen_string_literal: true

require_relative "lib/insta/version"

Gem::Specification.new do |spec|
  spec.name = "insta"
  spec.version = Insta::VERSION
  spec.authors = ["Marco Roth"]
  spec.email = ["marco.roth@intergga.ch"]
  spec.homepage = "https://github.com/marcoroth/insta-ruby"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3.0"

  spec.summary = "Snapshot testing for Ruby"
  spec.description = <<~DESCRIPTION
    Snapshot testing for Ruby with inline snapshots, difftastic diffs, and interactive review. Supports Minitest and RSpec.
  DESCRIPTION

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/marcoroth/insta-ruby"
  spec.metadata["changelog_uri"] = "https://github.com/marcoroth/insta-ruby/releases"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir[
    "insta.gemspec",
    "LICENSE.txt",
    "README.md",
    "lib/**/*.rb",
    "sig/**/*.rbs",
    "exe/*"
  ]

  spec.bindir = "exe"
  spec.executables = ["insta"]
  spec.require_paths = ["lib"]

  spec.add_dependency "difftastic", ">= 0.2"
  spec.add_dependency "irb", "~> 1.0"
  spec.add_dependency "prism", ">= 1.0"
end
