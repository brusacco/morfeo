# frozen_string_literal: true
# File: Importmap
#
# Defines the importmap implementation.
#

# Pin npm packages by running ./bin/importmap

pin 'application', preload: true
pin '@hotwired/turbo-rails', to: 'turbo.min.js', preload: true
pin '@hotwired/stimulus', to: 'stimulus.min.js', preload: true
pin '@hotwired/stimulus-loading', to: 'stimulus-loading.js', preload: true
pin_all_from 'app/javascript/controllers', under: 'controllers'
pin 'chartkick', to: 'chartkick.js'
pin 'lazy_loading', to: 'lazy_loading.js'
# pin 'Chart.bundle', to: 'Chart.bundle.js'
# pin 'highcharts' # Loaded via CDN script tag in layout
