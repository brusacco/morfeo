# frozen_string_literal: true
# File: Entries Controller
#
# Defines the entries controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # EntriesController provides application behavior for this part of Morfeo.
    #
    class EntriesController < ApplicationController
      before_action :set_default_response_format

      # Performs show behavior.
      #
      # @return [Object] operation result.
      def show
        @entry = Entry.find(params[:id])
      end

      # Performs popular behavior.
      #
      # @return [Object] operation result.
      def popular
        @entries = Entry.includes(:site, :tags).where(total_count: 1..).a_day_ago.order(total_count: :desc).limit(25)
      end

      # Performs latest behavior.
      #
      # @return [Object] operation result.
      def latest
        @entries = Entry.includes(:site, :tags).order(published_at: :desc).limit(30)
      end

      # Performs search behavior.
      #
      # @return [Object] operation result.
      def search
        tag = params[:query]
        @entries = Entry.includes(:site, :tags).tagged_with(tag).order(published_at: :desc).limit(25)
      end

      # Performs similar behavior.
      #
      # @return [Object] operation result.
      def similar
        @entry = Entry.find_by(url: params[:url])
        @entries = Entry.includes(:site, :tags).tagged_with(@entry.tags, any: true).order(published_at: :desc).limit(25) if @entry.present?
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
