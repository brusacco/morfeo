# frozen_string_literal: true
# File: Sites Controller
#
# Defines the sites controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # SitesController provides application behavior for this part of Morfeo.
    #
    class SitesController < ApplicationController
      before_action :set_default_response_format

      # Performs popular behavior.
      #
      # @return [Object] operation result.
      def popular
        site = Site.find_by(name: params[:query])
        @entries = site.entries.includes(:site).where(total_count: 1..).a_day_ago.order(total_count: :desc).limit(25)
      end

      # Performs latest behavior.
      #
      # @return [Object] operation result.
      def latest
        site = Site.find_by(name: params[:query])
        @entries = site.entries.includes(:site).order(published_at: :desc).limit(25)
      end

      # Performs search behavior.
      #
      # @return [Object] operation result.
      def search
        site = Site.find_by(name: params[:query])
        tag = params[:query]
        @entries = site.entries.includes(:site).tagged_with(tag).order(published_at: :desc).limit(25)
      end

      private

      # Performs set default response format behavior.
      #
      # @return [Object] operation result.
      def set_default_response_format
        request.format = :json
      end
    end
  end
end
