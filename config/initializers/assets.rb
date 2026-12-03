# frozen_string_literal: true
# File: Assets
#
# Defines the assets implementation.
#

# Be sure to restart your server when you modify this file.

# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = '1.0'

# Add additional assets to the asset load path.
# Rails.application.config.assets.paths << Emoji.images_path

# Precompile additional assets.
# application.js, application.css, and all non-JS/CSS in the app/assets
# folder are already added.
# Rails.application.config.assets.precompile += %w( admin.js admin.css )
# Rails.application.config.assets.precompile += %w[bootstrap.min.js popper.js]

# DataTables configuration
Rails.application.config.assets.precompile += %w[datatables_config.js]

# Highcharts configuration
Rails.application.config.assets.precompile += %w[charts_config.js]
