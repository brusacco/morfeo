# frozen_string_literal: true
# File: Site Controller
#
# Defines the site controller implementation.
#

# SiteController provides application behavior for this part of Morfeo.
#
class SiteController < ApplicationController
  before_action :authenticate_user!

  # Performs show behavior.
  #
  # @return [Object] operation result.
  def show
    @site = Site.find(params[:id])
    
    # Use optimized service for data aggregation
    data = SiteDashboardServices::AggregatorService.call(site: @site)
    
    @entries_stats = data[:entries_stats]
    @entries = data[:entries]
    @word_occurrences = data[:word_occurrences]
    @bigram_occurrences = data[:bigram_occurrences]
    @tags = data[:tags_data][:tags]
    @tags_interactions = data[:tags_data][:tags_interactions]
  end
end
