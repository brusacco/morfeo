# frozen_string_literal: true
# File: Boot
#
# Defines the boot implementation.
#

ENV['BUNDLE_GEMFILE'] ||= File.expand_path('../Gemfile', __dir__)

require 'bundler/setup' # Set up gems listed in the Gemfile.
require 'bootsnap/setup' # Speed up boot time by caching expensive operations.

# Fix for Ruby 3.1+ compatibility with ActiveSupport Logger
require 'logger'
