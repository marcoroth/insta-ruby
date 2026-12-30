# frozen_string_literal: true

require "insta"
require "insta/rspec/matchers"
require "insta/rspec/hooks"

Insta.load_config_file!
Insta::RSpec::Hooks.install!
