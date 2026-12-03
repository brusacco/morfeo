# frozen_string_literal: true
# File: Stop Words
#
# Defines the stop words implementation.
#

stop = Rails.root.join('stop-words.txt').readlines.map(&:strip)
# STOP_WORDS stores configuration or implementation state.
#
STOP_WORDS = stop << ['fbclid']
# DAYS_RANGE stores configuration or implementation state.
#
DAYS_RANGE = 7
