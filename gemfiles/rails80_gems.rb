# frozen_string_literal: true

gems = File.expand_path('../Gemfile', __dir__)
eval File.read(gems), binding, gems # rubocop: disable Security/Eval

gem 'rails', '~> 8.0.0'
# Rails 8.0.5.2 encodes JSON with quirks_mode, which json 3 no longer accepts.
gem 'json', '< 3'
